#!/usr/bin/python3
"""Find large regular files with fd and save a size-ranked CSV."""

import argparse
import csv
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

# --- Command line -----------------------------------------------------------


def parse_size(value: str) -> int:
  match = re.fullmatch(r"([0-9]+)\s*(B|[KMGT](?:i?B)?)?", value.strip(), re.I)
  if not match:
    raise argparse.ArgumentTypeError("use a whole size such as 500MiB or 1GB")
  unit = (match[2] or "B").upper()
  power = "BKMGT".index(unit[0])
  base = 1000 if len(unit) == 2 and unit.endswith("B") else 1024
  size = int(match[1]) * base**power
  if not 1 <= size <= 2**63 - 1:
    raise argparse.ArgumentTypeError("size must be between 1 and 2^63-1 bytes")
  return size


def format_size(count: int) -> str:
  if count < 1024:
    return f"{count} B"
  value = count / 1024
  for unit in ("KiB", "MiB", "GiB", "TiB", "PiB"):
    if value < 1024:
      return f"{value:,.1f} {unit}"
    value /= 1024
  return f"{value:,.1f} EiB"


def nonnegative(value: str) -> int:
  number = int(value)
  if number < 0:
    raise argparse.ArgumentTypeError("use zero or a positive whole number")
  return number


def arguments() -> argparse.Namespace:
  parser = argparse.ArgumentParser(
    description=__doc__,
    formatter_class=argparse.RawDescriptionHelpFormatter,
    epilog="""Examples
  large-files.py
  large-files.py ~/repos --min-size 250MiB --prune-depth 1
  large-files.py --min-size 1GiB --quiet
  large-files.py ~/Videos --top 0 --output-dir ~/Documents/video-reports

The cutoff uses apparent file size. Hidden and ignored files are included.
Each hard-link pathname gets its own row. Symlinks inside the tree are skipped.
The CSV includes every match, largest first, even when the table is limited.

The default fd scan walks the tree once, reading only file metadata. A positive
pruning depth first measures recursive folder sizes with GNU du. Depth 1
screens the root's children, depth 2 its grandchildren. Only qualifying
folders at that depth need an fd scan. Computing totals adds a metadata pass.

Exit codes are 0 for a completed scan, 1 for a partial CSV, and 2 for a
usage or runtime error. Quiet mode leaves diagnostics on standard error.""",
  )
  parser.add_argument(
    "root",
    nargs="?",
    type=Path,
    default=Path.home(),
    help="directory to scan (default: your home directory)",
  )
  parser.add_argument(
    "-m",
    "--min-size",
    type=parse_size,
    default="100MiB",
    metavar="SIZE",
    help="inclusive minimum, e.g. 100MiB, 1G (= 1GiB), or 1GB (default: 100MiB)",
  )
  parser.add_argument(
    "--prune-depth",
    type=nonnegative,
    default=0,
    metavar="N",
    help="screen folders at depth N using GNU du (default: 0, one fd walk)",
  )
  parser.add_argument(
    "--cross-filesystems",
    action="store_true",
    help="include mounted filesystems beneath the root (default: stay on one)",
  )
  parser.add_argument(
    "-n",
    "--top",
    type=nonnegative,
    default=25,
    metavar="N",
    help="show the first N rows in the terminal, 0 for all (default: 25)",
  )
  parser.add_argument(
    "-q",
    "--quiet",
    "--no-terminal",
    action="store_true",
    help="suppress the terminal report and still save the CSV",
  )
  parser.add_argument(
    "--output-dir",
    type=Path,
    default=Path.home() / "Documents/storage-reports",
    help="CSV destination (default: ~/Documents/storage-reports)",
  )
  return parser.parse_args()


# --- Discovery --------------------------------------------------------------


@dataclass(slots=True)
class FileEntry:
  path: Path
  size: int
  allocated: int
  links: int


def command_records(command: list[str | Path], warnings: list[str]):
  """Both tools can emit NUL-delimited records, including embedded newlines."""
  result = subprocess.run(command, capture_output=True, check=False)
  diagnostics = os.fsdecode(result.stderr).splitlines()
  warnings.extend(diagnostics)
  if result.returncode and not diagnostics:
    warnings.append(f"{command[0]} exited with status {result.returncode}")
  return filter(None, result.stdout.split(b"\0"))


def scan(root: Path, args: argparse.Namespace, warnings: list[str]):
  minimum = args.min_size
  device = None if args.cross_filesystems else root.stat().st_dev
  fs_flags = [] if args.cross_filesystems else ["--one-file-system"]
  files = []

  def inspect(path: Path) -> bool:
    """Collect a matching file and tell the caller if this is a directory."""
    try:
      info = path.lstat()
    except OSError as exc:
      warnings.append(str(exc))
      return False
    if device is not None and info.st_dev != device:
      return False
    if stat.S_ISREG(info.st_mode) and info.st_size >= minimum:
      files.append(
        FileEntry(path, info.st_size, info.st_blocks * 512, info.st_nlink)
      )
    return stat.S_ISDIR(info.st_mode)

  branches = [root]
  if args.prune_depth:
    # Apparent bytes bound each file's logical size, including sparse files.
    # Count every hard link so a sibling's visit cannot lower this bound.
    du = [
      "du",
      "--all",
      "--bytes",
      "--count-links",
      "--null",
      *fs_flags,
      f"--max-depth={args.prune_depth}",
      f"--threshold={minimum}",
      "--",
      root,
    ]
    branches = []
    for record in command_records(du, warnings):
      path = Path(os.fsdecode(record.split(b"\t", 1)[1]))
      if path == root:
        continue
      if inspect(path) and len(path.relative_to(root).parts) == args.prune_depth:
        branches.append(path)

  if branches:
    fd = shutil.which("fd") or shutil.which("fdfind")
    if fd is None:
      raise FileNotFoundError("install the fd package to scan large files")
    command = [
      fd,
      "--type",
      "file",
      "--hidden",
      "--no-ignore",
      "--size",
      f"+{minimum}b",
      "--absolute-path",
      "--print0",
      "--color",
      "never",
      "--show-errors",
      *fs_flags,
      "--",
      "",
    ]
    # Bounded batches also work for roots with many qualifying directories.
    for offset in range(0, len(branches), 16):
      batch = branches[offset : offset + 16]
      for record in command_records([*command, *batch], warnings):
        inspect(Path(os.fsdecode(record)))

  files.sort(key=lambda entry: (-entry.size, entry.path.as_posix()))
  return files, len(branches)


# --- Reports ----------------------------------------------------------------


def write_csv(
  folder: Path, root: Path, files: list[FileEntry], partial: bool
) -> Path:
  folder.mkdir(mode=0o700, parents=True, exist_ok=True)
  stamp = datetime.now().strftime("%Y-%m-%d_%H%M%S")
  staged = None
  try:
    with tempfile.NamedTemporaryFile(
      dir=folder,
      prefix=f".large-files-{stamp}-",
      suffix=".tmp",
      mode="w",
      encoding="utf-8",
      errors="surrogateescape",
      newline="",
      delete=False,
    ) as temporary:
      staged = Path(temporary.name)
      writer = csv.writer(temporary)
      writer.writerow(
        (
          "size_bytes",
          "size_human",
          "allocated_bytes",
          "hard_links",
          "top_folder",
          "path",
        )
      )
      for entry in files:
        parts = entry.path.relative_to(root).parts
        writer.writerow(
          (
            entry.size,
            format_size(entry.size),
            entry.allocated,
            entry.links,
            parts[0] if len(parts) > 1 else ".",
            str(entry.path),
          )
        )
    suffix = "-partial.csv" if partial else ".csv"
    return staged.replace(staged.with_name(staged.stem[1:] + suffix))
  finally:
    if staged is not None:
      staged.unlink(missing_ok=True)


def printable(value: object) -> str:
  """Keep terminal paths on one line, including names with control bytes."""
  return "".join(c if c.isprintable() else ascii(c)[1:-1] for c in str(value))


def show_report(root, args, files, branches, report):
  from rich.console import Console
  from rich.table import Table
  from rich.text import Text

  console = Console(highlight=False, markup=False)
  console.print(
    f"Files of at least {format_size(args.min_size)} under {printable(root)}"
  )
  if args.prune_depth:
    console.print(
      f"Folders selected at depth {args.prune_depth} for fd: {branches:,}"
    )
  shown = files[: args.top] if args.top else files
  if shown:
    table = Table(header_style="bold cyan")
    table.add_column("File size", justify="right", no_wrap=True)
    table.add_column("On disk", justify="right", no_wrap=True)
    table.add_column("Path under scan root", overflow="fold")
    for entry in shown:
      table.add_row(
        format_size(entry.size),
        format_size(entry.allocated),
        Text(printable(entry.path.relative_to(root))),
      )
    console.print(table)
  console.print(f"Showing {len(shown):,} of {len(files):,} matching paths.")
  console.print(Text(f"CSV saved to {printable(report)}", style="green"))


def main() -> int:
  args = arguments()
  try:
    root = args.root.expanduser().resolve(strict=True)
    if not root.is_dir():
      raise NotADirectoryError(f"scan root must be a directory: {root}")
    warnings = []
    files, branches = scan(root, args, warnings)
    folder = args.output_dir.expanduser().absolute()
    report = write_csv(folder, root, files, bool(warnings))
  except (OSError, RuntimeError) as exc:
    print(f"large-files: {printable(exc)}", file=sys.stderr)
    return 2
  if not args.quiet:
    try:
      show_report(root, args, files, branches, report)
    except ModuleNotFoundError as exc:
      if exc.name != "rich":
        raise
      print("Install python-rich to see the table.", file=sys.stderr)
      print(f"CSV saved to {printable(report)}")
  if warnings:
    print(
      f"Partial scan ({len(warnings):,} diagnostics). CSV: {printable(report)}",
      file=sys.stderr,
    )
    for warning in warnings[:5]:
      print(printable(warning), file=sys.stderr)
    return 1
  return 0


if __name__ == "__main__":
  raise SystemExit(main())

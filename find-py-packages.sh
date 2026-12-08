#!/usr/bin/env python3
"""Search PyPI package names and rank a bounded set of matches.

Requirements
------------
  python -m pip install requests rapidfuzz rich
  python -m pip install packaging  # for --python
  python -m pip install reportlab  # only for --pdf

Examples
--------
  search-py-packages neuro image --sort downloads --period month
  search-py-packages "water maze" --match any --sort relevance
  search-py-packages neuroscience --sort newest --since 2026-01-01 \
    --date-field created
  search-py-packages tracking --python current --between 2026-06-01 2026-11-30
  search-py-packages microscopy --python 3.12.8 --sort updated --csv found.csv

Searches match package *names*. Results are ranked only among the selected
--candidates name matches, not every package on PyPI. Downloads come from
PyPI Stats; its recent API offers day, week, and month, but no lifetime total.
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import pathlib
import platform
import re
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, replace
from datetime import date, datetime, timezone
from itertools import chain
from typing import TYPE_CHECKING
from urllib.parse import quote

import requests
from rapidfuzz import fuzz, process
from rich.console import Console
from rich.table import Table
from rich.text import Text

if TYPE_CHECKING:
  from packaging.tags import Tag
  from packaging.version import Version


# ---------------------------------------------------------------------------
# Data sources and local cache
# ---------------------------------------------------------------------------
SIMPLE_URL = "https://pypi.org/simple/"
JSON_URL = "https://pypi.org/pypi/{name}/json"
STATS_URL = "https://pypistats.org/api/packages/{name}/recent"
CONDA_URL = ("https://conda.anaconda.org/conda-forge/{subdir}"
             "/current_repodata.json")
USER_AGENT = "search-py-pkgs/2.0 (interactive package search)"
CACHE_DIR = pathlib.Path.home() / ".cache" / "pypi_rank"
DAY = 24 * 60 * 60
CONSOLE = Console()


@dataclass(frozen=True)
class Package:
  name: str
  summary: str
  created: datetime | None
  updated: datetime | None
  downloads: int | None
  relevance: float
  conda: str = ""
  compatible_release: str = ""


@dataclass(frozen=True)
class PythonTarget:
  version: Version
  wheel_tags: frozenset[Tag]


def canonical(name: str) -> str:
  """Use the same separator equivalence as PyPI project names."""
  return re.sub(r"[-_.]+", "-", name).lower()


def cache_file(section: str, name: str) -> pathlib.Path:
  return CACHE_DIR / section / f"{canonical(name)}.json"


def read_cache(path: pathlib.Path, max_age: int = DAY):
  try:
    if time.time() - path.stat().st_mtime < max_age:
      return json.loads(path.read_text(encoding="utf-8"))
  except (OSError, ValueError):
    pass
  return None


def write_cache(path: pathlib.Path, data) -> None:
  """Write atomically; a read-only home simply disables caching."""
  temporary = None
  try:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
      mode="w", encoding="utf-8", dir=path.parent,
      prefix=".tmp-", delete=False
    ) as handle:
      temporary = pathlib.Path(handle.name)
      json.dump(data, handle, ensure_ascii=False)
    os.replace(temporary, path)
  except OSError:
    pass
  finally:
    if temporary is not None:
      try:
        temporary.unlink(missing_ok=True)
      except OSError:
        pass


def fetch_json(url: str, timeout: int = 30) -> dict:
  response = requests.get(
    url, headers={"User-Agent": USER_AGENT, "Accept": "application/json"},
    timeout=(8, timeout)
  )
  response.raise_for_status()
  return response.json()


# ---------------------------------------------------------------------------
# Search by project name
# ---------------------------------------------------------------------------
def fetch_pypi_index() -> list[str]:
  cached = read_cache(cache_file("index", "projects"))
  if isinstance(cached, list):
    return cached

  response = requests.get(
    SIMPLE_URL,
    headers={"User-Agent": USER_AGENT,
             "Accept": "application/vnd.pypi.simple.v1+json"},
    timeout=(8, 90)
  )
  response.raise_for_status()
  names = [entry["name"] for entry in response.json()["projects"]]
  write_cache(cache_file("index", "projects"), names)
  return names


def find_candidates(
  keywords: list[str], names: list[str], match: str, maximum: int
) -> tuple[list[tuple[str, float]], int, bool]:
  """Rank name matches before spending requests on project metadata."""
  terms = [canonical(word) for arg in keywords for word in arg.split()]
  query = "-".join(terms)
  matches = []
  for name in names:
    normalized = canonical(name)
    hits = sum(term in normalized for term in terms)
    if (hits == len(terms) if match == "all" else hits > 0):
      score = fuzz.WRatio(query, normalized)
      matches.append((name, score, hits))

  # Retain useful typo correction for a single keyword from the old script.
  fuzzy_fallback = False
  if not matches and len(terms) == 1:
    fuzzy_fallback = True
    suggestions = process.extract(
      query, names, scorer=fuzz.WRatio, processor=canonical,
      score_cutoff=70, limit=maximum
    )
    matches = [(name, score, 0) for name, score, _ in suggestions]

  matches.sort(key=lambda row: (-row[2], -row[1], len(row[0]),
                                row[0].lower()))
  return ([(name, score) for name, score, _ in matches[:maximum]],
          len(matches), fuzzy_fallback)


# ---------------------------------------------------------------------------
# Project dates, Python compatibility and download statistics
# ---------------------------------------------------------------------------
def parse_utc(value: str) -> datetime:
  parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
  return parsed.replace(tzinfo=timezone.utc) if parsed.tzinfo is None \
    else parsed.astimezone(timezone.utc)


def read_project(
  name: str, include_releases: bool
) -> tuple[str, datetime | None, datetime | None, dict] | None:
  path = cache_file("projects", name)
  cached = read_cache(path)
  if isinstance(cached, dict):
    release_files = cached.get("release_files")
    # Older cache entries still have the dates needed for unfiltered searches.
    if not include_releases or isinstance(release_files, dict):
      try:
        return (cached["summary"],
                parse_utc(cached["created"]) if cached["created"] else None,
                parse_utc(cached["updated"]) if cached["updated"] else None,
                release_files or {})
      except (KeyError, TypeError, ValueError):
        pass

  try:
    data = fetch_json(JSON_URL.format(name=quote(name, safe="")))
    releases = data["releases"]
    dates = [parse_utc(file["upload_time_iso_8601"])
             for files in releases.values() for file in files
             if file.get("upload_time_iso_8601")]
    created = min(dates) if dates else None
    updated = max(dates) if dates else None
    summary = (data.get("info", {}).get("summary") or "").strip()
    summary = " ".join(summary.split())
    release_files = {
      version: [
        {
          "filename": file["filename"],
          "packagetype": file["packagetype"],
          "requires_python": file.get("requires_python"),
        }
        for file in files
        if not file.get("yanked") and file.get("filename")
        and file.get("packagetype") in ("sdist", "bdist_wheel")
      ]
      for version, files in releases.items() if files
    }
  except (requests.RequestException, ValueError, KeyError, TypeError):
    return None

  write_cache(path, {
    "summary": summary,
    "created": created.isoformat() if created else None,
    "updated": updated.isoformat() if updated else None,
    "release_files": release_files,
  })
  return summary, created, updated, release_files


def file_supports_python(file: dict, target: PythonTarget) -> bool:
  from packaging.specifiers import InvalidSpecifier, SpecifierSet
  from packaging.utils import InvalidWheelFilename, parse_wheel_filename

  try:
    # A missing Requires-Python field declares no version restriction.
    requirement = SpecifierSet(file.get("requires_python") or "")
    if not requirement.contains(target.version, prereleases=True):
      return False
    if file["packagetype"] == "sdist":
      return True
    _, _, _, wheel_tags = parse_wheel_filename(file["filename"])
    return not target.wheel_tags.isdisjoint(wheel_tags)
  except (InvalidSpecifier, InvalidWheelFilename):
    return False


def newest_compatible_release(
  release_files: dict, target: PythonTarget
) -> str:
  """Find the highest stable version with a compatible distribution."""
  from packaging.version import InvalidVersion, Version

  stable_releases = []
  for release, files in release_files.items():
    if not files:
      continue
    try:
      version = Version(release)
    except InvalidVersion:
      continue
    if not version.is_prerelease:
      stable_releases.append((version, release))

  for _, release in sorted(stable_releases, reverse=True):
    if any(file_supports_python(file, target)
           for file in release_files[release]):
      return release
  return ""


def read_downloads(name: str, period: str) -> int | None:
  path = cache_file("stats", name)
  data = read_cache(path)
  if not isinstance(data, dict):
    try:
      data = fetch_json(STATS_URL.format(name=quote(name, safe="")))
    except (requests.RequestException, ValueError):
      return None
    if isinstance(data, dict) and isinstance(data.get("data"), dict):
      write_cache(path, data)

  if not isinstance(data, dict) or not isinstance(data.get("data"), dict):
    return None
  value = data.get("data", {}).get(f"last_{period}")
  return value if isinstance(value, int) and value >= 0 else None


def package_info(
  candidate: tuple[str, float], target: PythonTarget | None
) -> Package | None:
  name, relevance = candidate
  metadata = read_project(name, include_releases=target is not None)
  if metadata is None:
    return None
  summary, created, updated, release_files = metadata
  compatible = newest_compatible_release(release_files, target) if target else ""
  return Package(name, summary, created, updated, None, relevance,
                 compatible_release=compatible)


# ---------------------------------------------------------------------------
# Optional exact conda-forge mapping
# ---------------------------------------------------------------------------
def load_conda_names() -> dict[str, str]:
  cached = read_cache(cache_file("conda", "names"))
  if isinstance(cached, dict):
    return cached

  mapping = {}
  for subdir in ("noarch", "linux-64"):
    try:
      data = fetch_json(CONDA_URL.format(subdir=subdir), timeout=90)
    except (requests.RequestException, ValueError):
      continue
    for field in ("packages", "packages.conda"):
      for package in data.get(field, {}).values():
        name = package.get("name")
        if name:
          mapping[canonical(name)] = name
  if mapping:
    write_cache(cache_file("conda", "names"), mapping)
  return mapping


# ---------------------------------------------------------------------------
# Sorting and output
# ---------------------------------------------------------------------------
def sort_packages(rows: list[Package], criterion: str) -> list[Package]:
  if criterion == "name":
    return sorted(rows, key=lambda p: p.name.lower())
  if criterion == "downloads":
    return sorted(rows, key=lambda p: (
      p.downloads if p.downloads is not None else -1, p.relevance
    ), reverse=True)
  if criterion in ("newest", "updated", "latest"):
    field = "created" if criterion == "newest" else "updated"
    return sorted(rows, key=lambda p: (
      getattr(p, field) or datetime.min.replace(tzinfo=timezone.utc),
      p.relevance
    ), reverse=True)
  return sorted(rows, key=lambda p: p.relevance, reverse=True)


def date_text(value: datetime | None) -> str:
  return value.strftime("%Y-%m-%d") if value else "—"


def count_text(value: int | None) -> str:
  return f"{value:,}" if value is not None else "—"


def write_csv(path: str, rows: list[Package], period: str,
              with_python: bool) -> None:
  with open(path, "w", newline="", encoding="utf-8") as handle:
    writer = csv.writer(handle)
    columns = ["rank", "package", "conda_name"]
    if with_python:
      columns.append("compatible_release")
    columns += ["first_file_upload_utc", "last_file_upload_utc",
                f"downloads_last_{period}", "name_relevance", "summary"]
    writer.writerow(columns)
    for rank, pkg in enumerate(rows, 1):
      values = [rank, pkg.name, pkg.conda]
      if with_python:
        values.append(pkg.compatible_release)
      values += [date_text(pkg.created), date_text(pkg.updated),
                 pkg.downloads if pkg.downloads is not None else "",
                 round(pkg.relevance, 2), pkg.summary]
      writer.writerow(values)


def write_pdf(path: str, query: str, criterion: str, period: str,
              rows: list[Package], with_conda: bool,
              with_python: bool) -> None:
  try:
    from reportlab.lib.pagesizes import letter, landscape
    from reportlab.pdfbase.pdfmetrics import stringWidth
    from reportlab.pdfgen.canvas import Canvas
  except ModuleNotFoundError as error:
    raise RuntimeError("Install reportlab for --pdf") from error

  page_width, page_height = landscape(letter)
  margin = 30
  columns = [("#", 24), ("Package", 118)]
  if with_conda:
    columns.append(("conda-forge", 105))
  if with_python:
    columns.append(("Compatible release", 90))
  columns += [("First upload", 73), ("Last upload", 73),
              (f"DL/{period}", 78)]
  used = sum(width for _, width in columns)
  columns.append(("Summary", page_width - 2 * margin - used))
  canvas = Canvas(path, pagesize=(page_width, page_height))
  page = 0

  def clip(value: str, width: float) -> str:
    value = " ".join(value.split())
    while value and stringWidth(value, "Helvetica", 8) > width - 5:
      value = value[:-1]
    return value

  def header() -> float:
    nonlocal page
    page += 1
    canvas.setFont("Helvetica-Bold", 11)
    title = clip(f"PyPI: {query} | {criterion} | page {page}",
                 page_width - 2 * margin)
    canvas.drawString(margin, page_height - margin, title)
    canvas.setFont("Helvetica-Bold", 8)
    x = margin
    for label, width in columns:
      canvas.drawString(x, page_height - margin - 20, label)
      x += width
    canvas.line(margin, page_height - margin - 23,
                page_width - margin, page_height - margin - 23)
    return page_height - margin - 36

  y = header()
  for rank, pkg in enumerate(rows, 1):
    if y < margin:
      canvas.showPage()
      y = header()
    values = [str(rank), pkg.name]
    if with_conda:
      values.append(pkg.conda or "-")
    if with_python:
      values.append(pkg.compatible_release)
    values += [date_text(pkg.created), date_text(pkg.updated),
               count_text(pkg.downloads), pkg.summary]
    canvas.setFont("Helvetica", 8)
    x = margin
    for value, (_, width) in zip(values, columns):
      canvas.drawString(x, y, clip(value, width))
      x += width
    y -= 13
  canvas.save()


def parse_selection(selection: str, maximum: int) -> list[int]:
  """Accept comma/space separated indices and ranges such as '1, 3-5'."""
  selected = set()
  for token in re.split(r"[\s,]+", selection.strip()):
    if not token:
      continue
    match = re.fullmatch(r"(\d+)(?:-(\d+))?", token)
    if not match:
      raise ValueError(f"Invalid selection: {token}")
    first = int(match.group(1))
    last = int(match.group(2)) if match.group(2) else first
    if first < 1 or last > maximum or first > last:
      raise ValueError(f"Selection must be between 1 and {maximum}")
    selected.update(range(first, last + 1))
  return sorted(selected)


# ---------------------------------------------------------------------------
# Command-line interface
# ---------------------------------------------------------------------------
def positive(value: str) -> int:
  try:
    number = int(value)
  except ValueError as error:
    raise argparse.ArgumentTypeError("must be an integer") from error
  if number < 1:
    raise argparse.ArgumentTypeError("must be at least 1")
  return number


def iso_date(value: str) -> date:
  try:
    return date.fromisoformat(value)
  except ValueError as error:
    raise argparse.ArgumentTypeError("use YYYY-MM-DD") from error


def parse_python_target(value: str) -> PythonTarget:
  try:
    from packaging.tags import compatible_tags, cpython_tags, platform_tags
    from packaging.tags import sys_tags
    from packaging.version import Version
  except ModuleNotFoundError as error:
    raise argparse.ArgumentTypeError(
      "run python -m pip install packaging to use this option"
    ) from error

  if value == "current":
    version = Version(platform.python_version().rstrip("+"))
    return PythonTarget(version, frozenset(sys_tags()))

  if not re.fullmatch(r"[0-9]+\.[0-9]+(?:\.[0-9]+)?", value):
    raise argparse.ArgumentTypeError(
      "use current, MAJOR.MINOR or MAJOR.MINOR.PATCH"
    )
  version = Version(f"{value}.0" if value.count(".") == 1 else value)
  python_version = (version.major, version.minor)
  interpreter = f"cp{version.major}{version.minor}"
  # Explicit targets model a standard CPython build on this platform.
  platforms = tuple(platform_tags())
  abis = [interpreter] if python_version >= (3, 8) else None
  tags = chain(
    cpython_tags(python_version, abis=abis, platforms=platforms),
    compatible_tags(python_version, interpreter, platforms),
  )
  return PythonTarget(version, frozenset(tags))


def in_date_range(upload: datetime | None, since: date | None,
                  until: date | None) -> bool:
  if upload is None:
    return False
  day = upload.date()
  return (since is None or day >= since) and (until is None or day <= until)


def main() -> int:
  program = pathlib.Path(sys.argv[0]).name
  parser = argparse.ArgumentParser(
    description="Search PyPI package names and rank matched projects.",
    formatter_class=argparse.RawDescriptionHelpFormatter,
    epilog=(
      "Examples:\n"
      f"  {program} neuro image --sort downloads --period month\n"
      f"  {program} \"water maze\" --match any --sort relevance\n"
      f"  {program} neuro --sort newest --since 2026-09-01 "
      "--date-field created\n"
      f"  {program} neuro --between 2026-08-01 2026-11-30 "
      "--python current\n"
      f"  {program} imaging --python 3.12.8 --sort downloads\n"
      f"  {program} atlas --sort downloads --period day\n"
      f"  {program} maze --sort downloads --period week\n"
      f"  {program} imaging --sort name --limit 30 "
      "--candidates 150\n"
      f"  {program} tracking --with-conda --csv results.csv\n"
      f"  {program} neuron --pdf results.pdf\n"
      f"  {program} microscopy --install\n\n"
      "Date options:\n"
      "  --between START END sets both bounds. --since and --until can be\n"
      "  used individually or together. Dates are inclusive UTC calendar\n"
      "  days. Filters use the project's last file upload by default, or its\n"
      "  first upload with --date-field created.\n"
      "  --period day/week/month selects recent download totals; it does\n"
      "  not select an arbitrary calendar interval.\n\n"
      "Python compatibility:\n"
      "  --python current uses the interpreter running this script.\n"
      "  --python 3.12 means CPython 3.12.0 on this platform. Specify all\n"
      "  three components to check a different patch release.\n"
      "  The filter checks Requires-Python and wheel tags, and displays the\n"
      "  newest stable release with a matching non-yanked file. Missing\n"
      "  Requires-Python metadata implies no declared version constraint.\n"
      "  Dependency resolution and source builds are handled by pip.\n\n"
      "Notes:\n"
      "  Search matches package names. Ranking inspects up to --candidates\n"
      "  matches, not all PyPI. Downloads exclude known mirrors. Lifetime\n"
      "  totals are unavailable. Data is cached for 24 hours."
    )
  )
  parser.add_argument("query", nargs="+", help="one or more name keywords")
  parser.add_argument("--match", choices=("all", "any"), default="all",
                      help="require all keywords (default) or any keyword")
  parser.add_argument("--sort", choices=("relevance", "downloads", "newest",
                                         "updated", "name", "latest"),
                      default="updated",
                      help="rank by name match, downloads, first upload, "
                           "last upload, or alphabetical name; latest is "
                           "an alias for updated")
  parser.add_argument("--period", choices=("day", "week", "month"),
                      default="month", help="download period (default: month)")
  parser.add_argument("--since", type=iso_date, metavar="YYYY-MM-DD",
                      help="include uploads on or after this UTC date")
  parser.add_argument("--until", type=iso_date, metavar="YYYY-MM-DD",
                      help="include uploads on or before this UTC date")
  parser.add_argument("--between", type=iso_date, nargs=2,
                      metavar=("START", "END"),
                      help="inclusive UTC date range (YYYY-MM-DD)")
  parser.add_argument("--date-field", choices=("created", "updated"),
                      default="updated",
                      help="filter by first or last upload (default: updated)")
  parser.add_argument("--python", type=parse_python_target,
                      dest="python_target", metavar="current|X.Y[.Z]",
                      help="filter for the running Python or a CPython version")
  parser.add_argument("--limit", type=positive, default=20,
                      help="number of results to show (default: 20)")
  parser.add_argument("--candidates", type=positive, default=80,
                      help="maximum name matches to inspect (default: 80)")
  parser.add_argument("--threads", type=positive, default=4,
                      help="parallel metadata fetches (default: 4)")
  parser.add_argument("--with-conda", action="store_true",
                      help="show exact name matches in conda-forge")
  parser.add_argument("--csv", metavar="FILE", help="save results as CSV")
  parser.add_argument("--pdf", metavar="FILE",
                      help="save a multipage PDF (requires reportlab)")
  parser.add_argument("--install", action="store_true",
                      help="install selected packages with this Python's pip")
  args = parser.parse_intermixed_args()
  if args.threads > 16 or args.candidates > 500:
    parser.error("--threads must be <= 16 and --candidates <= 500")
  if not any(part.strip() for part in args.query):
    parser.error("supply at least one nonempty keyword")
  if args.between and (args.since or args.until):
    parser.error("use --between or --since/--until")
  since, until = args.between or (args.since, args.until)
  if since and until and since > until:
    parser.error("the start date must be on or before the end date")

  query = " ".join(args.query)
  with_python = args.python_target is not None
  try:
    with CONSOLE.status("Loading PyPI project names..."):
      names = fetch_pypi_index()
  except (requests.RequestException, ValueError, KeyError) as error:
    CONSOLE.print(f"[red]Could not load PyPI index:[/red] {error}")
    return 1

  candidates, total, fuzzy = find_candidates(
    args.query, names, args.match, args.candidates
  )
  if not candidates:
    CONSOLE.print("[yellow]No matching project names. Try --match any "
                  "or different keywords.[/yellow]")
    return 1
  if fuzzy:
    CONSOLE.print("[yellow]No exact name match; showing fuzzy "
                  "suggestions.[/yellow]")
  CONSOLE.print(f"Inspecting {len(candidates)} of {total:,} matched "
                "project names (ranked by name relevance).")

  if with_python:
    CONSOLE.print(f"Target Python {args.python_target.version}")
  if since or until:
    field = "Last upload" if args.date_field == "updated" else "First upload"
    if since and until:
      bounds = f"{since} to {until}"
    elif since:
      bounds = f"from {since}"
    else:
      bounds = f"through {until}"
    CONSOLE.print(f"{field} UTC {bounds} (inclusive)")

  with CONSOLE.status("Fetching project metadata..."):
    with ThreadPoolExecutor(max_workers=args.threads) as pool:
      fetched = list(pool.map(
        lambda candidate: package_info(candidate, args.python_target),
        candidates
      ))
  rows = [pkg for pkg in fetched if pkg is not None]
  if not rows:
    CONSOLE.print("[red]No project metadata could be retrieved.[/red]")
    return 1
  if len(rows) < len(candidates):
    CONSOLE.print(f"[yellow]Metadata unavailable for "
                  f"{len(candidates) - len(rows)} projects.[/yellow]")

  if with_python:
    rows = [pkg for pkg in rows if pkg.compatible_release]
  if since or until:
    rows = [pkg for pkg in rows
            if in_date_range(getattr(pkg, args.date_field), since, until)]
  if not rows:
    CONSOLE.print("[yellow]No inspected projects meet the filters.[/yellow]")
    return 1

  with CONSOLE.status("Fetching recent downloads..."):
    with ThreadPoolExecutor(max_workers=args.threads) as pool:
      downloads = pool.map(lambda pkg: read_downloads(pkg.name, args.period),
                           rows)
      rows = [replace(pkg, downloads=count) for pkg, count
              in zip(rows, downloads)]
  missing = sum(pkg.downloads is None for pkg in rows)
  if missing:
    CONSOLE.print(f"[yellow]Downloads unavailable for {missing} "
                  "projects, shown as —.[/yellow]")
  rows = sort_packages(rows, args.sort)[:args.limit]

  if args.with_conda:
    with CONSOLE.status("Loading conda-forge names..."):
      conda_names = load_conda_names()
    if not conda_names:
      CONSOLE.print("[yellow]Could not load conda-forge names.[/yellow]")
    rows = [replace(pkg, conda=conda_names.get(canonical(pkg.name), ""))
            for pkg in rows]

  table = Table(title=Text(f"PyPI: {query} | sort: {args.sort}"))
  table.add_column("#", justify="right")
  table.add_column("Package")
  if args.with_conda:
    table.add_column("conda-forge", style="cyan")
  if with_python:
    table.add_column("Compatible release")
  table.add_column("First upload UTC")
  table.add_column("Last upload UTC")
  table.add_column(f"DL / {args.period}", justify="right", no_wrap=True)
  table.add_column("Summary")
  for index, pkg in enumerate(rows, 1):
    cells = [str(index), Text(pkg.name, style="bold")]
    if args.with_conda:
      cells.append(pkg.conda or "—")
    if with_python:
      cells.append(pkg.compatible_release)
    cells += [date_text(pkg.created), date_text(pkg.updated),
              count_text(pkg.downloads), Text(pkg.summary)]
    table.add_row(*cells)
  CONSOLE.print(table)

  try:
    if args.csv:
      write_csv(args.csv, rows, args.period, with_python)
      CONSOLE.print(f"CSV saved: {args.csv}")
    if args.pdf:
      write_pdf(args.pdf, query, args.sort, args.period, rows,
                args.with_conda, with_python)
      CONSOLE.print(f"PDF saved: {args.pdf}")
  except (OSError, RuntimeError) as error:
    CONSOLE.print(f"[red]Export failed:[/red] {error}")
    return 1

  if args.install:
    try:
      chosen = parse_selection(
        input(f"Package numbers to install with Python "
              f"{platform.python_version()} (e.g. 1, 3-5): "), len(rows)
      )
      if chosen:
        packages = [rows[index - 1].name for index in chosen]
        subprocess.run([sys.executable, "-m", "pip", "install", *packages],
                       check=True)
      else:
        CONSOLE.print("No packages selected.")
    except (ValueError, EOFError, KeyboardInterrupt,
            subprocess.CalledProcessError) as error:
      CONSOLE.print(f"[red]Installation aborted:[/red] {error}")
      return 1
  return 0


if __name__ == "__main__":
  sys.exit(main())

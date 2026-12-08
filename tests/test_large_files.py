"""CLI regressions for the size cutoff, directory screening and CSV reports."""

import csv
import os
import subprocess
import sys
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "large-files.py"
KIB = 1024


def run_scan(tmp_path, *arguments):
    home = tmp_path / "home"
    home.mkdir(exist_ok=True)
    reports = tmp_path / "reports"
    result = subprocess.run(
        [sys.executable, "-B", SCRIPT, "--output-dir", reports, *arguments],
        cwd=tmp_path,
        env=dict(
            os.environ,
            HOME=str(home),
            TMPDIR=str(tmp_path),
            COLUMNS="240",
            NO_COLOR="1",
        ),
        capture_output=True,
        text=True,
        timeout=20,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    (report,) = reports.glob("*.csv")
    with report.open(encoding="utf-8", newline="") as stream:
        reader = csv.DictReader(stream)
        required = {"path", "size_bytes", "allocated_bytes"}
        assert required.issubset(reader.fieldnames or ())
        return result.stdout, list(reader)


@pytest.mark.parametrize("depth", ["0", "1", "2"])
def test_all_qualifying_paths_survive_screening(tmp_path, depth):
    root = tmp_path / "scan root"
    cutoff = 64 * KIB
    root.mkdir()
    (root / ".fdignore").write_text("*.bin\n")
    exact = root / "exact.bin"
    exact.write_bytes(b"a" * cutoff)
    (root / "one-byte-short.bin").write_bytes(b"b" * (cutoff - 1))

    unusual = root / ".hidden" / 'comma,"quote"\nand newline.bin'
    unusual.parent.mkdir()
    unusual.write_bytes(b"c" * (cutoff + 1))
    newline_name = unusual.parent / "\n"
    newline_name.write_bytes(b"n" * cutoff)

    # Each link is the only file in its branch. A disk-usage subtotal that
    # counts this inode just once can incorrectly prune the other branch.
    first = root / "first" / "shared.bin"
    second = root / "second" / "another-name.bin"
    first.parent.mkdir()
    second.parent.mkdir()
    first.write_bytes(b"d" * (cutoff + 2))
    os.link(first, second)

    sparse = root / "sparse-only" / "deeper" / "still-deeper" / "image.bin"
    sparse.parent.mkdir(parents=True)
    with sparse.open("wb") as stream:
        stream.truncate(4 * cutoff)

    outside = tmp_path / "outside"
    outside.mkdir()
    (outside / "unrelated.bin").write_bytes(b"x" * cutoff)
    (root / "directory-link").symlink_to(outside, target_is_directory=True)
    (root / "file-link").symlink_to(exact)
    small = root / "small"
    small.mkdir()
    (small / "notes").write_bytes(b"short")
    combined = root / "many-small"
    combined.mkdir()
    for name in ("notes-a", "notes-b"):
        (combined / name).write_bytes(b"a" * (cutoff // 2 + 1))

    stdout, rows = run_scan(
        tmp_path, root, "--min-size", "64KiB", "--prune-depth", depth, "--quiet"
    )
    assert stdout == ""
    expected = {exact, unusual, newline_name, first, second, sparse}
    assert len(rows) == len(expected)
    assert {Path(row["path"]) for row in rows} == expected
    sizes = [int(row["size_bytes"]) for row in rows]
    assert sizes == sorted(sizes, reverse=True)
    for row in rows:
        info = Path(row["path"]).stat()
        assert int(row["size_bytes"]) == info.st_size
        assert int(row["allocated_bytes"]) == info.st_blocks * 512


def test_empty_scan_still_writes_csv(tmp_path):
    root = tmp_path / "empty"
    root.mkdir()
    stdout, rows = run_scan(tmp_path, root, "--min-size", "1GiB", "--quiet")
    assert stdout == ""
    assert rows == []


@pytest.mark.parametrize(("top", "show_smaller"), [("1", False), ("0", True)])
def test_terminal_limit_and_default_home(tmp_path, top, show_smaller):
    home = tmp_path / "home"
    home.mkdir()
    large = home / "largest.iso"
    small = home / "runner-up.iso"
    large.write_bytes(b"1" * (3 * KIB))
    small.write_bytes(b"2" * (2 * KIB))
    (tmp_path / "outside-home.iso").write_bytes(b"3" * (4 * KIB))

    stdout, rows = run_scan(tmp_path, "--min-size", "1KiB", "--top", top)
    assert large.name in stdout
    assert (small.name in stdout) == show_smaller
    assert [row["path"] for row in rows] == [str(large), str(small)]

#!/usr/bin/env python3
"""Verify the archive matches the named trees before pruning their originals."""

import errno
import json
import os
import stat
import sys
from collections import Counter
from pathlib import Path


def file_state(info):
    return [
        info.st_dev,
        info.st_ino,
        info.st_mode,
        info.st_uid,
        info.st_gid,
        info.st_size,
        info.st_mtime_ns,
        info.st_ctime_ns,
        info.st_nlink,
    ]


def scan(roots):
    entries = {}
    archive_names = set()
    for root in roots:
        if root.resolve(strict=True) != root:
            raise ValueError(f"Source has a symbolic-link component: {str(root)!r}")
        device = root.lstat().st_dev
        pending = [root]
        while pending:
            path = pending.pop()
            archive_name = path.relative_to(root.parent).as_posix()
            archive_name.encode("utf-8")
            if "\n" in archive_name or "\r" in archive_name:
                raise ValueError(f"Source name has a line break: {str(path)!r}")
            if archive_name in archive_names or str(path) in entries:
                raise ValueError(f"Sources overlap or share an archive name: {str(path)!r}")
            info = path.lstat()
            if info.st_dev != device or (stat.S_ISDIR(info.st_mode) and path.is_mount()):
                raise ValueError(f"Source includes a mount point: {str(path)!r}")
            if stat.S_ISDIR(info.st_mode):
                pending.extend(path.iterdir())
            elif not (stat.S_ISREG(info.st_mode) or stat.S_ISLNK(info.st_mode)):
                raise ValueError(f"Source contains a special file: {str(path)!r}")
            archive_names.add(archive_name)
            entries[str(path)] = [archive_name, file_state(info)]
    return entries


def snapshot(state_path, output_parent, passfile, source_paths):
    roots = [Path(source) for source in source_paths]
    destination = Path(output_parent).resolve(strict=True)
    passphrase = Path(passfile).resolve() if passfile else None
    for root in roots:
        if root in (Path("/"), Path.home().resolve()):
            raise ValueError(f"Choose a narrower source directory than {str(root)!r}")
        if destination.is_relative_to(root) or (
            passphrase is not None and passphrase.is_relative_to(root)
        ):
            raise ValueError("Keep the output and passphrase file outside the sources.")
    entries = scan(roots)
    with state_path.open("x", encoding="utf-8") as manifest:
        json.dump(
            {"roots": [str(root) for root in roots], "entries": entries},
            manifest,
        )


def verify_listing(snapshot_data):
    prefix = b"Path = "
    listed = Counter(
        line[len(prefix) :].removesuffix(b"\n").decode("utf-8")
        for line in sys.stdin.buffer
        if line.startswith(prefix)
    )
    expected = Counter(name for name, _ in snapshot_data["entries"].values())
    if expected != listed:
        raise ValueError("Archive paths differ from the source snapshot.")


def prune(snapshot_data):
    roots = [Path(root) for root in snapshot_data["roots"]]
    entries = snapshot_data["entries"]
    if scan(roots) != entries:
        raise ValueError("Source contents or metadata changed. All sources kept.")
    files = [(Path(path), saved) for path, (_, saved) in entries.items() if stat.S_ISREG(saved[2])]
    directories = [Path(path) for path, (_, saved) in entries.items() if stat.S_ISDIR(saved[2])]
    for path in [*(path for path, _ in files), *directories]:
        parent = path.parent.stat()
        owner = entries[str(path)][1][3]
        if not os.access(path.parent, os.W_OK | os.X_OK) or (
            parent.st_mode & stat.S_ISVTX and os.geteuid() not in (0, parent.st_uid, owner)
        ):
            raise PermissionError(f"Cannot prune from directory {str(path.parent)!r}")

    inodes = {}
    for path, saved in files:
        identity = tuple(saved[:2])
        expected = inodes.get(identity, saved)
        if path.parent.resolve(strict=True) != path.parent:
            raise ValueError(f"Source parent changed: {str(path)!r}")
        dir_fd = os.open(path.parent, os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            fd = os.open(path.name, os.O_PATH | os.O_NOFOLLOW, dir_fd=dir_fd)
            try:
                if (
                    file_state(os.fstat(fd)) != expected
                    or file_state(os.stat(path.name, dir_fd=dir_fd, follow_symlinks=False))
                    != expected
                ):
                    raise ValueError(f"Source changed while pruning: {str(path)!r}")
                os.unlink(path.name, dir_fd=dir_fd)
                updated = file_state(os.fstat(fd))
                # Removing a hard link changes ctime and the shared link count.
                if updated[:7] != expected[:7] or updated[-1] != expected[-1] - 1:
                    raise ValueError(f"Source changed while pruning: {str(path)!r}")
                if updated[-1]:
                    inodes[identity] = updated
            finally:
                os.close(fd)
        finally:
            os.close(dir_fd)

    removed = 0
    for directory in sorted(directories, key=lambda path: len(path.parts), reverse=True):
        saved = entries[str(directory)][1]
        info = directory.lstat()
        if directory.resolve(strict=True) != directory or file_state(info)[:3] != saved[:3]:
            raise ValueError(f"Source directory changed: {str(directory)!r}")
        try:
            directory.rmdir()
        except OSError as error:
            if error.errno not in (errno.ENOTEMPTY, errno.EEXIST):
                raise
        else:
            removed += 1
    print(f"Pruned {len(files)} verified source files and {removed} empty directories.")


def main():
    operation, state_file, *args = sys.argv[1:]
    state_path = Path(state_file)
    if operation == "snapshot":
        snapshot(state_path, args[0], args[1], args[2:])
        return
    with state_path.open(encoding="utf-8") as manifest:
        snapshot_data = json.load(manifest)
    if operation == "verify":
        verify_listing(snapshot_data)
    elif operation == "prune":
        prune(snapshot_data)
    else:
        raise ValueError(f"Unknown operation: {operation!r}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(f"7z-encrypt: {error}")

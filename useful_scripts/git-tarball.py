#!/usr/bin/env python3
"""Download the latest source release of a public Git repository as .tar.gz."""

import argparse
import gzip
import json
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import zlib
from http.client import HTTPException
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import quote, unquote, urlsplit
from urllib.request import Request, urlopen

# --- Repository URLs and release metadata ----------------------------------

HOSTS = {
  "github.com": "github",
  "gitlab.com": "gitlab",
  "codeberg.org": "gitea",
  "gitea.com": "gitea",
  "bitbucket.org": "bitbucket",
  "git.sr.ht": "sourcehut",
}


def parse_repository(value: str) -> tuple[str, str]:
  """Return the web origin and project path, preserving nested GitLab groups."""
  if "://" not in value:
    value = re.sub(r"^([\w.-]+@[\w.-]+):", r"ssh://\1/", value)
  parts = urlsplit(value)
  host = parts.hostname
  project = unquote(parts.path).strip("/").removesuffix(".git")
  if (
    parts.scheme not in {"https", "http", "git", "ssh"}
    or not host
    or any(char.isspace() for char in host)
    or (parts.scheme in {"http", "https"} and parts.username is not None)
    or parts.password is not None
    or parts.query
    or parts.fragment
    or any(part in {"", ".", ".."} for part in project.split("/"))
  ):
    raise ValueError("expected a public repository clone URL")

  # Git and SSH ports belong to the clone service, not the web API.
  if host in {"www.github.com", "ssh.github.com"}:
    host = "github.com"
  if host in HOSTS and "/" not in project:
    raise ValueError("the clone URL must include an owner and repository")
  if ":" in host:
    host = f"[{host}]"
  if parts.scheme == "https" and parts.port not in {None, 443}:
    host = f"{host}:{parts.port}"
  return f"https://{host}", project


def latest_release(
  origin: str,
  project: str,
  service: str | None,
) -> tuple[str, str]:
  """Ask the host which release is latest, even for non-numeric tags."""
  repo = quote(project)
  project_id = quote(project, safe="")
  github = f"{origin}/api/v3"
  if origin == "https://github.com":
    github = "https://api.github.com"
  endpoints = {
    "gitlab": f"{origin}/api/v4/projects/{project_id}/releases/permalink/latest",
    "gitea": f"{origin}/api/v1/repos/{repo}/releases/latest",
    "github": f"{github}/repos/{repo}/releases/latest",
  }
  # Try the standard API paths on self-hosted servers with custom DNS names.
  providers = [service] if service else endpoints.keys()
  for provider in providers:
    request = Request(
      endpoints[provider],
      headers={"Accept": "application/json", "User-Agent": "git-tarball"},
    )
    try:
      with urlopen(request, timeout=20) as response:
        release = json.load(response)
    except HTTPError as error:
      if error.code not in {404, 405}:
        raise
      continue
    except json.JSONDecodeError:
      if service:
        raise ValueError("the release API returned invalid JSON") from None
      continue

    if not isinstance(release, dict):
      continue
    tag = release.get("tag_name")
    if not isinstance(tag, str) or not tag:
      continue
    flags = ("draft", "prerelease", "upcoming_release")
    if any(release.get(key) for key in flags):
      raise ValueError("the host returned a draft, prerelease or future release")

    if provider == "gitlab":
      # Only sources are generated from the repository. Links may be binaries.
      assets = release.get("assets")
      sources = assets.get("sources") if isinstance(assets, dict) else None
      if isinstance(sources, list):
        for source in sources:
          if (
            isinstance(source, dict)
            and source.get("format") == "tar.gz"
            and source.get("url")
          ):
            return tag, source["url"]
    if provider == "gitea" and release.get("tarball_url"):
      return tag, release["tarball_url"]
    return tag, archive_url(provider, origin, project, tag)

  hint = "Try --tags for numeric version tags."
  if not service:
    hint = "Try --host for a known service or supply --archive-template."
  raise ValueError(f"No public release found for {project}. {hint}")


# --- Projects that publish versions as Git tags ------------------------------


def latest_version(remote: str) -> str:
  result = subprocess.run(
    ["git", "ls-remote", "--tags", "--refs", "--", remote],
    stdout=subprocess.PIPE,
    text=True,
    errors="replace",
    timeout=45,
    check=True,
  )
  versions = {}
  for line in result.stdout.splitlines():
    tag = line.partition("\trefs/tags/")[2]
    match = re.fullmatch(r"[vV]?(\d+(?:\.\d+)*)", tag, re.ASCII)
    if match:
      versions[tag] = tuple(int(part) for part in match[1].split("."))
  if not versions:
    raise ValueError("no numeric version tags found, e.g. v1.2.3 or 2.0")
  return max(versions, key=versions.get)


def archive_url(
  service: str,
  origin: str,
  project: str,
  tag: str,
) -> str:
  ref = quote(tag, safe="")
  if service == "gitlab":
    api = f"{origin}/api/v4/projects/{quote(project, safe='')}"
    return f"{api}/repository/archive.tar.gz?sha={ref}"
  routes = {
    "github": "archive/refs/tags",
    "gitea": "archive",
    "bitbucket": "get",
    "sourcehut": "archive",
  }
  return f"{origin}/{quote(project)}/{routes[service]}/{ref}.tar.gz"


def resolve(
  origin: str,
  project: str,
  args: argparse.Namespace,
) -> tuple[str, str]:
  service = args.host or HOSTS.get(urlsplit(origin).hostname)
  if service == "forgejo":
    service = "gitea"
  if args.archive_template:
    if "{tag}" not in args.archive_template:
      raise ValueError("--archive-template needs a {tag} placeholder")
    tag = latest_version(args.url)
    return tag, args.archive_template.replace("{tag}", tag)
  if not args.tags and service not in {"bitbucket", "sourcehut"}:
    return latest_release(origin, project, service)

  if not service:
    raise ValueError("specify --host or --archive-template for this Git server")
  tag = latest_version(args.url)
  return tag, archive_url(service, origin, project, tag)


# --- Download and publish ----------------------------------------------------


def download(url: str, target: Path) -> None:
  if target.exists():
    raise FileExistsError(f"{target} already exists")
  if shutil.which("wget"):
    command = ["wget", "--timeout=30", "--tries=3", "-O"]
  elif shutil.which("curl"):
    command = ["curl", "-fL", "--connect-timeout", "30", "-o"]
  else:
    raise ValueError("install wget or curl to download the archive")

  target.parent.mkdir(parents=True, exist_ok=True)
  with tempfile.TemporaryDirectory(dir=target.parent) as stage:
    archive = Path(stage) / "download.tar.gz"
    subprocess.run(
      [*command, str(archive), "--", url],
      check=True,
    )
    # Reject HTML error pages and truncated gzip streams without extracting.
    with gzip.open(archive, "rb") as stream:
      with tarfile.open(fileobj=stream, mode="r:") as contents:
        if contents.next() is None:
          raise ValueError("empty source archive")
      while stream.read(1024 * 1024):
        pass
    # Publish only a complete file, even if another run finished first.
    target.hardlink_to(archive)


# --- Command line ------------------------------------------------------------


def main() -> int:
  parser = argparse.ArgumentParser(
    description=__doc__,
    formatter_class=argparse.RawDescriptionHelpFormatter,
    epilog="""Examples
  git-tarball.py --url https://github.com/cli/cli.git
  git-tarball.py --url git@gitlab.com:group/project.git --print-url
  git-tarball.py --url https://codeberg.org/owner/repo --output-dir ~/Downloads
  git-tarball.py --url https://github.com/owner/repo --tags
  git-tarball.py --url https://git.example.org/project.git \\
    --archive-template 'https://git.example.org/project/snapshot/{tag}.tar.gz'

Uses the host's latest published release. Bitbucket Cloud and SourceHut use
numeric tags. Tag lookup requires Git. Downloads use wget or curl and keep
existing files. The archive contains the source tree at the chosen tag.""",
  )
  parser.add_argument(
    "--url",
    required=True,
    metavar="URL",
    help="repository URL (HTTPS or SSH clone URL, with or without .git)",
  )
  parser.add_argument(
    "--print-url",
    action="store_true",
    help="print the resolved source URL and skip the download",
  )
  parser.add_argument(
    "-d",
    "--output-dir",
    type=Path,
    default=Path("."),
    help="save REPO-TAG.tar.gz here (default: current directory)",
  )
  parser.add_argument(
    "--tags",
    action="store_true",
    help="use the highest numeric tag, such as 2.10 or v2.10.1",
  )
  parser.add_argument(
    "--host",
    choices=sorted({*HOSTS.values(), "forgejo"}),
    help="choose the hosting software for a self-hosted server",
  )
  parser.add_argument(
    "--archive-template",
    help="custom HTTPS archive URL containing {tag} (implies --tags)",
  )
  args = parser.parse_args()
  try:
    origin, project = parse_repository(args.url)
  except ValueError as error:
    parser.error(str(error))
  try:
    tag, url = resolve(origin, project, args)
    if not isinstance(url, str):
      raise ValueError("invalid archive URL in release metadata")
    archive = urlsplit(url)
    if (
      archive.scheme != "https"
      or not archive.hostname
      or archive.username is not None
      or any(char.isspace() for char in url)
    ):
      raise ValueError("expected an HTTPS archive URL")
    if args.print_url:
      print(url)
      return 0
    name = quote(project.split("/")[-1], safe="")
    target = args.output_dir / f"{name}-{quote(tag, safe='')}.tar.gz"
    print(f"Downloading {url}", file=sys.stderr)
    download(url, target)
    print(target)
  except subprocess.CalledProcessError as error:
    message = f"{error.cmd[0]} exited with status {error.returncode}"
    print(f"error: {message}", file=sys.stderr)
    return 1
  except (
    OSError,
    EOFError,
    ValueError,
    HTTPException,
    tarfile.TarError,
    zlib.error,
    subprocess.TimeoutExpired,
  ) as error:
    print(f"error: {error}", file=sys.stderr)
    return 1
  return 0


if __name__ == "__main__":
  sys.exit(main())

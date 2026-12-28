"""Exercise the CLI with offline API fixtures and local Git references."""

import io
import json
import runpy
import subprocess
import sys
import tarfile
from pathlib import Path
from urllib.error import HTTPError

import pytest

SCRIPT = Path(__file__).resolve().parents[1] / "git-tarball.py"


@pytest.fixture
def cli(monkeypatch, tmp_path, capsys):
  monkeypatch.chdir(tmp_path)
  responses = {}

  def lookup(request, timeout):
    response = responses[request.full_url]
    if isinstance(response, int):
      raise HTTPError(request.full_url, response, "failed", {}, None)
    if isinstance(response, bytes):
      return io.BytesIO(response)
    return io.BytesIO(json.dumps(response).encode())

  monkeypatch.setattr("urllib.request.urlopen", lookup)

  def run(remote, *options, status=0):
    monkeypatch.setattr(sys, "argv", [str(SCRIPT), "--url", remote, *options])
    with pytest.raises(SystemExit) as result:
      runpy.run_path(str(SCRIPT), run_name="__main__")
    output = capsys.readouterr()
    assert result.value.code == status, output.err
    return output.out.strip() if status == 0 else output.err

  return responses, run


@pytest.mark.parametrize(
  "remote",
  [
    "https://github.com/r-lib/pkgbuild.git",
    "https://github.com/r-lib/pkgbuild/",
    "git@github.com:r-lib/pkgbuild.git",
    "ssh://git@github.com/r-lib/pkgbuild.git",
  ],
)
def test_github_clone_urls(cli, remote, tmp_path):
  responses, run = cli
  responses["https://api.github.com/repos/r-lib/pkgbuild/releases/latest"] = {
    "tag_name": "v1.4.8",
    "name": "pkgbuild 1.4.8",
  }
  assert run(remote, "--print-url") == (
    "https://github.com/r-lib/pkgbuild/archive/refs/tags/v1.4.8.tar.gz"
  )
  assert not list(tmp_path.iterdir())


def test_self_hosted_gitlab_preserves_subgroups_and_selects_source(cli):
  responses, run = cli
  api = "https://git.example.org/api/v4/projects/team%2Fgroup%2Fthing"
  archive = (
    "https://git.example.org/team/group/thing/-/archive/v3/thing-v3.tar.gz"
  )
  responses[f"{api}/releases/permalink/latest"] = {
    "tag_name": "v3",
    "assets": {
      "links": [{"url": "https://example.org/program-linux.tar.gz"}],
      "sources": [
        {"format": "zip", "url": "https://example.org/thing.zip"},
        {"format": "tar.gz", "url": archive},
      ],
    },
  }
  assert run("git@git.example.org:team/group/thing.git", "--print-url") == archive


def test_detect_forgejo_and_use_host_tarball(cli):
  responses, run = cli
  host = "https://git.example.org"
  archive = f"{host}/team/tool/archive/release-27.tar.gz"
  responses[f"{host}/api/v4/projects/team%2Ftool/releases/permalink/latest"] = 404
  responses[f"{host}/api/v1/repos/team/tool/releases/latest"] = {
    "tag_name": "release-27",
    "tarball_url": archive,
  }
  assert run(f"{host}/team/tool.git", "--print-url") == archive


@pytest.mark.parametrize(
  "remote",
  [
    "https://github.com/",
    "https://github.com/owner",
    "https://github.com/owner/../target",
    "https://github.com/owner/repo?ref=dev",
    "file:///tmp/project",
    "unrecognised",
  ],
)
def test_invalid_clone_url_fails_before_network_lookup(cli, remote):
  _, run = cli
  assert "clone URL" in run(remote, status=2)


def test_codeberg_without_tarball_field(cli):
  responses, run = cli
  host = "https://codeberg.org"
  responses[f"{host}/api/v1/repos/group/project/releases/latest"] = {
    "tag_name": "2025.10",
  }
  assert run(f"{host}/group/project", "--print-url") == (
    f"{host}/group/project/archive/2025.10.tar.gz"
  )


def test_ignore_unsafe_download_link(cli):
  responses, run = cli
  responses["https://gitea.com/api/v1/repos/org/tool/releases/latest"] = {
    "tag_name": "v1",
    "tarball_url": "file:///tmp/example.tar.gz",
  }
  assert "HTTPS archive URL" in run("https://gitea.com/org/tool", status=1)


@pytest.mark.parametrize(
  ("response", "message"),
  [
    (404, "no public release"),
    (403, "403"),
    (b"<html>sign in</html>", "invalid JSON"),
    ({"tag_name": "dev", "draft": True}, "draft"),
    ({"tag_name": "v3.0-beta", "prerelease": True}, "prerelease"),
  ],
)
def test_missing_or_unpublished_release_stops_before_download(
  cli,
  response,
  message,
  tmp_path,
):
  responses, run = cli
  responses["https://api.github.com/repos/org/example/releases/latest"] = response
  error = run("https://github.com/org/example", status=1)
  assert message.lower() in error.lower()
  assert not list(tmp_path.iterdir())


def test_remote_tags_with_real_git(cli, tmp_path, monkeypatch):
  _, run = cli
  repo = tmp_path / "remote.git"
  subprocess.run(["git", "init", "--bare", "-q", repo], check=True)
  git = ["git", "-C", repo]
  blob = subprocess.check_output(
    [*git, "hash-object", "-w", "--stdin"],
    input=b"test source",
  ).strip()
  for tag in ("v2.9", "2.10", "v2.11-rc1", "nightly"):
    subprocess.run([*git, "tag", tag, blob], check=True)

  # Apply a temporary URL mapping only to Git in this test process.
  monkeypatch.setenv("GIT_CONFIG_COUNT", "1")
  monkeypatch.setenv("GIT_CONFIG_KEY_0", f"url.{repo}.insteadOf")
  for host, route in [
    ("github.com", "archive/refs/tags"),
    ("bitbucket.org", "get"),
    ("git.sr.ht", "archive"),
  ]:
    remote = f"https://{host}/org/repo.git"
    monkeypatch.setenv("GIT_CONFIG_VALUE_0", remote)
    options = ["--tags"] if host == "github.com" else []
    assert run(remote, "--print-url", *options) == (
      f"https://{host}/org/repo/{route}/2.10.tar.gz"
    )
  remote = "https://git.example.org/team/group/tool.git"
  monkeypatch.setenv("GIT_CONFIG_VALUE_0", remote)
  assert run(remote, "--print-url", "--host", "gitlab", "--tags") == (
    "https://git.example.org/api/v4/projects/team%2Fgroup%2Ftool/"
    "repository/archive.tar.gz?sha=2.10"
  )
  remote = "https://git.example.org/foo.git"
  monkeypatch.setenv("GIT_CONFIG_VALUE_0", remote)
  url = run(
    remote,
    "--print-url",
    "--archive-template",
    "https://dist.example.org/foo-{tag}.tar.gz",
  )
  assert url == "https://dist.example.org/foo-2.10.tar.gz"


@pytest.mark.parametrize(("tool", "flag"), [("wget", "-O"), ("curl", "-o")])
def test_download_and_repeat(cli, tmp_path, monkeypatch, tool, flag):
  responses, run = cli
  responses["https://api.github.com/repos/example/lib/releases/latest"] = {
    "tag_name": "stable/1.0+build",
  }
  fixture = tmp_path / "source.tar.gz"
  with tarfile.open(fixture, "w:gz") as archive:
    archive.addfile(tarfile.TarInfo("lib/README"))

  # Record the URL passed to the actual subprocess, using a local source file.
  executable = tmp_path / tool
  executable.write_text(
    f"#!{sys.executable}\n"
    "import shutil, sys\n"
    "from pathlib import Path\n"
    "Path('requested').write_text(sys.argv[-1])\n"
    f"shutil.copyfile('source.tar.gz', sys.argv[sys.argv.index('{flag}')+1])\n"
  )
  executable.chmod(0o700)
  monkeypatch.setenv("PATH", str(tmp_path))

  remote = "https://github.com/example/lib.git"
  result = run(remote, "-d", "source files")
  target = Path("source files/lib-stable%2F1.0%2Bbuild.tar.gz")
  assert result == str(target)
  assert target.read_bytes() == fixture.read_bytes()
  assert Path("requested").read_text() == (
    "https://github.com/example/lib/archive/refs/tags/stable%2F1.0%2Bbuild.tar.gz"
  )
  assert "already exists" in run(remote, "-d", "source files", status=1)
  assert target.read_bytes() == fixture.read_bytes()

  target.unlink()
  fixture.write_bytes(fixture.read_bytes()[:-6])
  run(remote, "-d", "source files", status=1)
  assert not list(target.parent.iterdir())

  executable.write_text("#!/bin/sh\nexit 8\n")
  assert "status 8" in run(remote, "-d", "source files", status=1)
  assert not list(target.parent.iterdir())

# UserScripts

## Download the latest source release

[`git-tarball.py`](git-tarball.py) accepts a public repository's HTTPS or SSH
clone URL. It asks GitHub, GitLab, Gitea or Forgejo (including Codeberg) for the
latest published release and downloads its tagged source tree with `wget` or
`curl`. It also tries those release APIs on self-hosted servers. Release lookup
uses Python 3.10 or later and its standard library.

```bash
# Save REPO-TAG.tar.gz in the current directory.
./git-tarball.py --url https://github.com/cli/cli.git

# Check just the source URL, then download to another directory.
./git-tarball.py --url https://gitlab.com/gitlab-org/cli --print-url
./git-tarball.py --url git@github.com:neovim/neovim.git -d ~/Downloads

# Select the highest numeric tag for a project that publishes only tags.
./git-tarball.py --url https://github.com/git/git.git --tags

# Specify the archive layout for a self-hosted or custom server.
./git-tarball.py --url https://git.example.org/team/tool.git --host gitlab
./git-tarball.py --url https://git.example.org/tool.git \
  --archive-template 'https://git.example.org/tool/snapshot/tool-{tag}.tar.gz'
```

By default, the host decides which release is latest. A missing public release
stops the download. With `--tags`, Git lists remote tags without cloning and
selects the highest dotted numeric version, so `v2.10` wins over `v2.9` and
`v3.0-rc1` is excluded. Bitbucket Cloud, SourceHut and `--archive-template`
use this tag rule automatically. The template supplies the archive location
for servers with their own URL conventions.

The script checks the gzip stream and tar header before saving the file.
If the destination exists, the command exits with an error and keeps the file.
Use `./git-tarball.py --help` for all options.

## Find large files

[`large-files.py`](large-files.py) scans your home directory for files of at
least **100 MiB**, including hidden files and Git-ignored build products.
The Rich table shows the largest 25 paths. Each run saves every match, largest
first, in a dated CSV under `~/Documents/storage-reports/`.

```bash
# Scan your home directory with the defaults.
./large-files.py

# Screen each immediate repository before looking for files of at least 250 MiB.
./large-files.py ~/repos --prune-depth 1 --min-size 250MiB

# Save the CSV quietly, or print every match for a smaller search.
./large-files.py --quiet
./large-files.py ~/Videos --min-size 1GiB --top 0

# Choose another report folder or see all options.
./large-files.py ~/Downloads --output-dir ~/Documents/download-reports
./large-files.py --help
```

By default, `fd` walks the tree once and filters by file size. With
`--prune-depth 1`, GNU `du` first measures each immediate folder in apparent
bytes. Only folders large enough to hold a match receive a second scan.
Depth 2 applies the same rule to grandchildren. Qualifying files above the
chosen depth are included. Both modes stay on the starting filesystem unless
you pass `--cross-filesystems`.

The CSV gives the full path, top-level folder, apparent size, allocated bytes,
and hard-link count. Sparse files can occupy less disk space than their
apparent size. Each hard-link path has a row. With reported access errors,
the filename ends in `-partial.csv` and the command exits with status 1.
The Arch packages are `fd`, `python-rich`, and `coreutils`.

## Repository layout

- `useful_scripts/` contains the flat collection intended for installation with
  `./save-scripts.sh useful_scripts/*`. The installer removes each file's final
  extension and copies it to `/usr/local/bin`; keep those resulting command
  names unique. Differing files already at the destination trigger a review
  prompt.
- `docs/` contains guides, and `tests/` contains automated tests.
- `py-scripts/`, `sh-scripts/`, and `powershell_scripts/` group scripts by
  language. Other focused collections include `building_scripts/`,
  `disk-manipulation/`, `file_transfer_scripts/`, `git_scripts/`,
  `hypr_scripts/`, `install_scripts/`, and `lvm_scripts/`.
- Standalone utilities remain at the repository root to avoid changing their
  existing invocation paths. Older variants and personal reference files are
  retained unless they are clearly generated or redundant.

## Arch maintenance

[`arch-maintenance.sh`](arch-maintenance.sh) runs `gen-mirror`, both `yay`
passes, `mkinitcpio -P` for all presets, and `grub-mkconfig`. Run it as your
regular user from a terminal. Each command's output stays visible, and the
script prints the exit status after each step. A nonzero status stops the
sequence. Use `--retry-failed` to retry the same step at the terminal.

```bash
./arch-maintenance.sh --dry-run --reboot  # Preview the commands
./arch-maintenance.sh                    # Run maintenance and stay running
./arch-maintenance.sh --retry-failed     # Offer to retry if a step fails
./arch-maintenance.sh --reboot           # Ask in a Wayland notification
./arch-maintenance.sh --force            # Restart automatically after success
```

Both restart options require all five steps to succeed. With `--reboot`,
choose **Restart now** within two minutes. Dismissing or ignoring the
notification keeps the machine running. The prompt requires `notify-send`
and a desktop notification daemon that supports actions.

## Find and encrypt files: `find-encrypt.sh`

[`find-encrypt.sh`](find-encrypt.sh) finds files across multiple paths, filters
by extensions or filename globs, and optionally uses fzf for selection. It
creates a verified encrypted 7z archive, with optional preserved paths and
explicit source deletion/pruning. See the [complete guide](docs/find-encrypt.md)
or `./find-encrypt.sh --help` for options and examples.

```bash
# Preview multiple file types from multiple roots.
./find-encrypt.sh -t ~/Downloads /mnt/images -e iso,img \
  --exclude ~/Downloads/old --keep-paths -o images --dry-run

# Choose the files interactively and enter a hidden passphrase.
./find-encrypt.sh -t ~/Downloads /mnt/images -e iso,img \
  --interactive --keep-paths -o images
```

## YouTube downloads: `yt-best`

[`yt-best.sh`](yt-best.sh) downloads yt-dlp's best available video and audio,
then merges them without re-encoding. The default container is MKV; use `--mp4`
to remux to MP4. See the [complete guide](docs/yt-best.md) or `./yt-best.sh --help`
for all options, cookie behavior, troubleshooting, and examples.

```bash
# Download as MP4; quote the URL so the shell preserves '&' and '?'.
yt-best --mp4 'https://www.youtube.com/watch?v=Y-W-w8yNiKU&t=1921s'

# Check the selected streams without downloading the full video.
yt-best --mp4 --simulate 'https://youtu.be/Y-W-w8yNiKU'

# Use your signed-in Chrome session immediately.
yt-best --browser chrome --mp4 'https://youtu.be/Y-W-w8yNiKU'
```

By default, the wrapper tries anonymously and retries once with Chrome cookies
when YouTube requests sign-in. On Linux/Hyprland it selects the Secret Service
keyring (`chrome+gnomekeyring`), which can decrypt this host's Chrome login
cookies. `--no-cookies` disables browser access and automatic cookie retries.

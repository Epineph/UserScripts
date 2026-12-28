#!/data/data/com.termux/files/usr/bin/bash
# enter-arch -- install and enter Arch Linux ARM from unrooted Termux.
set -euo pipefail

# --- Configuration ---------------------------------------------------------
readonly NAME=archlinux
readonly IMAGE=arfshl/archlinuxarm:latest
readonly OLD_BASE=https://github.com/termux/proot-distro/releases/download
readonly OLD_URL="$OLD_BASE/v4.29.0/archlinux-aarch64-pd-v4.29.0.tar.xz"
readonly OLD_SHA=08d74365213e647c558e561b0a2a7afb6fa3dfe345a1994c62ccac5af1a1cdc6

function help_text() {
  cat <<'HELP'
Usage: enter-arch [COMMAND]

  install          Install Arch Linux ARM if absent, then enter it.
  install-pinned   Use a checksum-verified older Termux rootfs instead.
  login            Enter Arch (default); exit returns to Termux.
  update           Perform a full Arch package upgrade.
  keys             Initialize or repair the Arch ARM signing keyring.
  status           List installed distributions and show free storage.
  help, --help     Show this help.

No Android root, bootloader unlock, or kernel installation is required.
The current image is community-maintained. install-pinned uses a historical
Termux-maintained image, which should be updated immediately after install.
Existing distributions are never removed or overwritten.
HELP
}

function die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

# --- Host checks -----------------------------------------------------------
function check_host() {
  [[ -n ${PREFIX:-} && -x ${PREFIX}/bin/pkg ]] ||
    die 'Run this from native Termux, not inside Arch.'
  [[ $(uname -m) == aarch64 ]] || die 'This script requires ARM64 Termux.'
  [[ $(dpkg --print-architecture) == aarch64 ]] ||
    die 'A 64-bit Termux userspace is required.'
}

function installed() {
  local base="$PREFIX/var/lib/proot-distro"
  [[ -d "$base/containers/$NAME/rootfs" ||
     -d "$base/installed-rootfs/$NAME" ]]
}

function require_pd() {
  command -v proot-distro >/dev/null ||
    die 'Run enter-arch install first.'
}

function require_arch() {
  require_pd
  installed || die 'Arch is not installed. Run enter-arch install.'
}

function init_keys() {
  require_arch
  proot-distro login --isolated "$NAME" -- /bin/bash -c \
    'pacman-key --init && pacman-key --populate archlinuxarm'
}

function login_arch() {
  require_arch
  exec proot-distro login --isolated "$NAME" -- /usr/bin/zsh -il
}

# --- Installation ----------------------------------------------------------
function install_arch() {
  local source=$1 archive tmp install_help
  if installed; then
    printf 'Existing Arch installation found; leaving it unchanged.\n'
    login_arch
  fi

  pkg update
  pkg install -y proot-distro curl coreutils

  # v5 accepts image references and local archives; v4 uses distro aliases.
  install_help=$(proot-distro install --help 2>&1)
  if [[ $install_help == *--name* ]]; then
    if [[ $source == pinned ]]; then
      tmp=$(mktemp -d)
      trap 'rm -rf -- "$tmp"' EXIT
      archive="$tmp/archlinux-aarch64.tar.xz"
      curl --fail --location --retry 3 --output "$archive" "$OLD_URL"
      printf '%s  %s\n' "$OLD_SHA" "$archive" | sha256sum --check -
      proot-distro install --name "$NAME" "$archive"
      rm -rf -- "$tmp"
      trap - EXIT
    else
      printf 'Installing community image: %s\n' "$IMAGE"
      proot-distro install --name "$NAME" "$IMAGE"
    fi
  else
    printf 'Legacy PRoot-Distro detected; using its Arch distribution.\n'
    proot-distro install "$NAME"
  fi

  # Prepare package signing keys without disabling signature verification.
  init_keys

  printf '\nInstallation complete. Run pacman -Syu inside Arch.\n'
  login_arch
}

# --- Command dispatch ------------------------------------------------------
[[ $# -le 1 ]] || die 'Expected one command; see --help.'
case ${1:-login} in
  help|-h|--help) help_text; exit 0 ;;
esac
check_host
case ${1:-login} in
  install)        install_arch current ;;
  install-pinned) install_arch pinned ;;
  login)          login_arch ;;
  keys)           init_keys ;;
  update)
    require_arch
    exec proot-distro login --isolated "$NAME" -- pacman -Syu
    ;;
  status)
    require_pd
    proot-distro list
    df -h "$PREFIX"
    ;;
  *) die "Unknown command: $1 (see --help)" ;;
esac

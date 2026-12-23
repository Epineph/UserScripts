#!/usr/bin/env bash
# Run the local Arch maintenance sequence with an optional restart.
# Requires sudo, gen-mirror, yay, mkinitcpio, grub-mkconfig, and util-linux.
# Desktop confirmation uses notify-send from libnotify.

set -euo pipefail
IFS=$'\n\t'

readonly SCRIPT_NAME="${0##*/}"
readonly REBOOT_WAIT=120
DRY_RUN=0
RETRY_FAILED=0
WANT_REBOOT=0
REBOOT_WITHOUT_PROMPT=0

# -----------------------------------------------------------------------------
# Options and prerequisites
# -----------------------------------------------------------------------------
function show_help() {
  cat <<EOF
Usage
  $SCRIPT_NAME [--dry-run] [--retry-failed] [--reboot | --force]

Run the script as your regular user. It calls sudo where shown below.
Each step's output stays visible. The script reports its exit status and
continues after a successful exit.

  sudo gen-mirror
  yay -Syy
  yay -Syyu --noconfirm --batchinstall --needed
  sudo mkinitcpio -P
  sudo grub-mkconfig -o /boot/grub/grub.cfg

Options
  --dry-run                      Show the commands and restart behavior.
  --retry-failed                 Offer to retry a failed step at a terminal.
  -r, --reboot, --restart        Ask for approval in a Wayland notification.
  -f, --force, --noconfirm        Restart after success without the notification.
  -h, --help                     Show this help.

With no restart option, the machine stays running. The Wayland prompt waits
up to $REBOOT_WAIT seconds for Restart now.
Ctrl+C stops the workflow. Both restart modes require all five steps to succeed.

Examples
  ./$SCRIPT_NAME
  ./$SCRIPT_NAME --dry-run --reboot
  ./$SCRIPT_NAME --retry-failed
  ./$SCRIPT_NAME --reboot
  ./$SCRIPT_NAME --force
EOF
}

function require_commands() {
  local name
  for name in "$@"; do
    if ! command -v "$name" >/dev/null 2>&1; then
      printf 'Required command is unavailable: %s\n' "$name" >&2
      return 127
    fi
  done
}

# -----------------------------------------------------------------------------
# Maintenance steps
# -----------------------------------------------------------------------------
function run_step() {
  local status reply
  while :; do
    printf '+'
    printf ' %q' "$@"
    printf '\n'
    if ((DRY_RUN)); then
      return 0
    fi

    # Keep both output streams and the original command's exit status.
    if "$@"; then
      printf 'Step completed (exit 0).\n'
      return 0
    else
      status=$?
    fi

    printf 'Step failed (exit %d)' "$status" >&2
    printf ' %q' "$@" >&2
    printf '\n' >&2
    if ((status >= 128 || ! RETRY_FAILED)) || [[ ! -t 0 ]]; then
      exit "$status"
    fi

    if ! IFS= read -r -p 'Retry the failed step? [y/N] ' reply; then
      exit "$status"
    fi
    case "$reply" in
      [yY] | [yY][eE][sS]) ;;
      *) exit "$status" ;;
    esac
  done
}

# -----------------------------------------------------------------------------
# Restart after success
# -----------------------------------------------------------------------------
function finish_with_reboot() {
  require_commands systemctl

  if ((! REBOOT_WITHOUT_PROMPT)); then
    if [[ "${XDG_SESSION_TYPE:-}" != wayland && -z "${WAYLAND_DISPLAY:-}" ]]; then
      printf 'The restart prompt requires an active Wayland session.\n' >&2
      return 1
    fi
    require_commands notify-send timeout

    local answer status
    printf 'Waiting up to %d seconds for restart approval.\n' "$REBOOT_WAIT"
    if answer=$(
      timeout --foreground --kill-after=2s "${REBOOT_WAIT}s" \
        notify-send \
        --app-name='Arch maintenance' \
        --expire-time="$((REBOOT_WAIT * 1000))" \
        --transient \
        --action='restart=Restart now' \
        --action='keep-running=Keep running' \
        'Arch maintenance complete' \
        'Save your work before selecting Restart now.'
    ); then
      if [[ "$answer" != restart ]]; then
        printf 'Continuing without a restart.\n'
        return 0
      fi
    else
      status=$?
      if ((status == 124)); then
        printf 'The restart request expired. Continuing without a restart.\n'
        return 0
      fi
      printf 'The restart prompt failed (exit %d).\n' "$status" >&2
      return "$status"
    fi
  fi

  printf 'Requesting a system restart.\n'
  systemctl reboot
}

function main() {
  local arg lock_fd
  for arg in "$@"; do
    case "$arg" in
      -h | --help)
        show_help
        return 0
        ;;
      --dry-run) DRY_RUN=1 ;;
      --retry-failed) RETRY_FAILED=1 ;;
      -r | --reboot | --restart) WANT_REBOOT=1 ;;
      -f | --force | --noconfirm)
        WANT_REBOOT=1
        REBOOT_WITHOUT_PROMPT=1
        ;;
      *)
        printf 'Unknown option %s. See %s --help.\n' "$arg" "$SCRIPT_NAME" >&2
        return 2
        ;;
    esac
  done

  if ((! DRY_RUN)); then
    if ((EUID == 0)); then
      printf 'Run as your regular user so yay can build packages.\n' >&2
      return 2
    fi
    require_commands sudo gen-mirror yay mkinitcpio grub-mkconfig findmnt flock

    # Pacman hooks and mkinitcpio both need the real /boot when it is separate.
    if findmnt --fstab --mountpoint /boot >/dev/null &&
      ! findmnt --mountpoint /boot >/dev/null; then
      printf 'Mount the /boot filesystem before running maintenance.\n' >&2
      return 1
    fi

    # Use the script file as the lock so no lock file needs to be maintained.
    exec {lock_fd}<"${BASH_SOURCE[0]}"
    if ! flock --nonblock "$lock_fd"; then
      printf 'Could not acquire the lock for this maintenance run.\n' >&2
      return 1
    fi
  fi

  run_step sudo gen-mirror
  run_step yay -Syy
  run_step yay \
    -Syyu \
    --noconfirm \
    --batchinstall \
    --needed
  run_step sudo mkinitcpio -P
  run_step sudo grub-mkconfig -o /boot/grub/grub.cfg

  if ((DRY_RUN)); then
    if ((REBOOT_WITHOUT_PROMPT)); then
      printf '+ systemctl reboot\n'
    elif ((WANT_REBOOT)); then
      printf 'Would request Wayland approval before systemctl reboot.\n'
    fi
    return 0
  fi

  printf 'All five maintenance steps completed successfully.\n'
  if ((WANT_REBOOT)); then
    finish_with_reboot
  fi
}

trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
main "$@"

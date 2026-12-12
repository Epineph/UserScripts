#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# Send an indexing command to a running RStudio IPC listener.
# No JSON edits, no session restarts, no root privileges, no network sockets.
# -----------------------------------------------------------------------------
set -euo pipefail
umask 077

function usage() {
  cat <<'HELP'
Usage: rstudio-context-ipc [--toggle|--on|--off|--status] [--pid PID]

  --toggle   Reverse the IDE indexing preference (default).
  --on       Enable project indexing.
  --off      Disable project indexing.
  --status   Read the IDE preference without changing it.
  --pid PID  Select a listener when multiple RStudio sessions are open.
  --help     Show this help.

Start the R listener from inside RStudio first. Requests expire after 8 s.
A reply confirms IDE preference read-back, not the Copilot agent's state.
HELP
}

function notify() {
  local icon="$1" message="$2"
  printf '%s\n' "$message"
  if command -v hyprctl >/dev/null 2>&1; then
    hyprctl notify "$icon" 5500 0 "$message" >/dev/null 2>&1 || true
  fi
}

function fail() {
  notify 3 "RStudio IPC: $*" >&2
  exit 1
}

# -----------------------------------------------------------------------------
# Parse arguments and select a live listener.
# -----------------------------------------------------------------------------
cmd=toggle
pid_filter=
while (($#)); do
  case "$1" in
    --toggle|--on|--off|--status) cmd="${1#--}" ;;
    --pid)
      [[ ${2:-} =~ ^[1-9][0-9]*$ ]] || fail 'Invalid or missing PID.'
      pid_filter="$2"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) fail "Unknown argument: $1" ;;
  esac
  shift
done

[[ -n ${XDG_RUNTIME_DIR:-} ]] || fail 'XDG_RUNTIME_DIR is unavailable.'
root="$XDG_RUNTIME_DIR/rstudio-context-ipc"
[[ -d $root && ! -L $root && -O $root ]] || fail 'Start the R listener first.'
[[ $(stat -c '%a' "$root") == 700 ]] || fail 'IPC directory must be 0700.'

# One outstanding controller request at a time; repeated hotkeys cannot race.
exec 9>"$root/controller.lock"
flock -n 9 || fail 'Another request is already in progress.'
shopt -s nullglob
sessions=()
for dir in "$root"/session-*; do
  [[ -d $dir && ! -L $dir && -O $dir && -f $dir/ready ]] || continue
  name="${dir##*/}"
  [[ $name =~ ^session-([1-9][0-9]*)-[A-Za-z0-9]+$ ]] || continue
  pid="${BASH_REMATCH[1]}"
  [[ -z $pid_filter || $pid == "$pid_filter" ]] || continue
  kill -0 "$pid" 2>/dev/null || continue
  sessions+=("$dir")
done
((${#sessions[@]} > 0)) || fail 'No live listener. Start it in RStudio.'
if ((${#sessions[@]} > 1)); then
  printf 'Available listeners:\n%s\n' "${sessions[@]}" >&2
  fail 'Multiple listeners. Use --pid PID, or stop extra listeners.'
fi
session="${sessions[0]}"

# -----------------------------------------------------------------------------
# Publish an expiring command, then wait for the corresponding acknowledgement.
# -----------------------------------------------------------------------------
request=$(mktemp -d "$session/req-XXXXXXXX") || fail 'Cannot create request.'
# On interruption, withdraw unclaimed commands; never delete an in-flight one.
function withdraw() {
  if mv -T -- "$request/request" "$request/cancelled" 2>/dev/null; then
    rm -rf -- "$request"
  fi
}
trap withdraw EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
expires=$(( $(date +%s) + 8 ))
printf '%s\n%s\n' "$cmd" "$expires" > "$request/request.tmp"
mv -T -- "$request/request.tmp" "$request/request"

# Poll only the individual reply file. No request can be mistaken for another.
for ((i = 0; i < 100; i++)); do
  if [[ -f $request/reply ]]; then
    IFS= read -r reply < "$request/reply" || true
    rm -rf -- "$request"
    case "$reply" in
      'OK ON '*) notify 0 'RStudio context ON (IDE preference confirmed).' ;;
      'OK OFF '*) notify 5 'RStudio context OFF (IDE preference confirmed).' ;;
      'ERR '*) fail "${reply#ERR }" ;;
      *) fail 'Invalid acknowledgement; verify the IDE preference.' ;;
    esac
    printf 'Reply: %s\n' "$reply"
    exit 0
  fi
  if ((i == 15)); then
    notify 1 'RStudio IPC: Waiting for the R session to acknowledge.'
  fi
  sleep 0.1
done

if mv -T -- "$request/request" "$request/cancelled" 2>/dev/null; then
  rm -rf -- "$request"
  fail 'Timed out; unclaimed request withdrawn. No change was requested in R.'
fi
# The listener may have claimed a command just before the deadline.
fail 'No reply; outcome unknown. Check --status before trying again.'

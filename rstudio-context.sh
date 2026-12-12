#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# rstudio-context | Toggle RStudio AI project-wide indexing on Linux.
# Dependencies: bash, jq, flock, GNU coreutils; hyprctl is optional.
# -----------------------------------------------------------------------------
set -euo pipefail
umask 077

function usage() {
  cat <<'HELP'
Usage: rstudio-context [--toggle | --on | --off | --status | --help]

  --toggle   Reverse saved project-context settings (default).
  --on       Enable project indexing and Copilot workspace registration.
  --off      Disable both settings; ordinary inline suggestions remain enabled.
  --status   Report the saved setting without changing preferences.
  --help     Show this help.

Uses XDG_CONFIG_HOME (default: ~/.config) for RStudio preferences.
Set RSTUDIO_CONTEXT_PREFS to override the complete preferences file path.
Changes are global user defaults; project-specific overrides may take priority.
A running R session may need restarting. No processes are killed automatically.
A backup of the preceding configuration is retained as .context.bak.
Notifications use Hyprland's built-in notification system when available.
HELP
}

# -----------------------------------------------------------------------------
# Notifications and error handling
# -----------------------------------------------------------------------------
function notify() {
  local icon="$1" message="$2"
  if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] &&
    command -v hyprctl >/dev/null 2>&1; then
    hyprctl notify "$icon" 5000 0 "$message" >/dev/null 2>&1 || true
  fi
}

function die() {
  printf 'Error: %s\n' "$*" >&2
  notify 3 "RStudio context: $*"
  exit 1
}

# -----------------------------------------------------------------------------
# Argument parsing and configuration path
# -----------------------------------------------------------------------------
action="${1:---toggle}"
[[ $# -le 1 ]] || die 'Expected one argument. See --help.'
case "$action" in
  --help|-h) usage; exit 0 ;;
  --toggle|--on|--off|--status) ;;
  *) die "Unknown argument: $action" ;;
esac

for dep in jq flock; do
  command -v "$dep" >/dev/null 2>&1 || die "Missing dependency: $dep"
done

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/rstudio"
prefs="${RSTUDIO_CONTEXT_PREFS:-$config_dir/rstudio-prefs.json}"
[[ -f "$prefs" ]] || die "Preferences not found: $prefs"
# Resolve a dotfiles symlink without replacing the link itself.
prefs="$(realpath -e -- "$prefs")" || die 'Cannot resolve preferences path.'
dir="$(dirname -- "$prefs")"

# Serialize simultaneous invocations of this utility, not RStudio itself.
exec 9>"${prefs}.context.lock"
flock -w 3 9 || die 'Another toggle is running.'

# -----------------------------------------------------------------------------
# Read and validate saved state. Do not use jq // for boolean defaults:
# false // true evaluates to true in jq.
# -----------------------------------------------------------------------------
original="$(cat -- "$prefs")" || die 'Cannot read preferences.'
printf '%s\n' "$original" | jq -es '
  length == 1 and (.[0] | type == "object") and
  (.[0] | all(
    .assistant_indexing_enabled, .copilot_indexing_enabled,
    .copilot_project_workspace; . == null or type == "boolean"
  ))
' >/dev/null || die 'Invalid JSON or non-boolean indexing preference.'

state="$(printf '%s\n' "$original" | jq -r '
  .assistant_indexing_enabled as $new |
  .copilot_indexing_enabled as $old |
  .copilot_project_workspace as $workspace |
  (if $new != null then $new elif $old != null then $old else false end)
  as $enabled |
  if ($new != null and $old != null and $new != $old) or
     ($enabled and $workspace == false) then "MIXED"
  elif $enabled then "ON" else "OFF" end
')" || die 'Cannot determine saved state.'

# -----------------------------------------------------------------------------
# Select the desired state. Conflicting settings toggle to OFF, conservatively.
# -----------------------------------------------------------------------------
case "$action" in
  --status)
    printf 'Saved project context: %s\n' "$state"
    case "$state" in ON) icon=0 ;; OFF) icon=5 ;; *) icon=0 ;; esac
    notify "$icon" "RStudio project context: $state (saved preference)"
    exit 0
    ;;
  --on)  target=true ;;
  --off) target=false ;;
  --toggle)
    if [[ "$state" == OFF ]]; then target=true; else target=false; fi
    ;;
esac

# -----------------------------------------------------------------------------
# Update only these three settings, preserving unrelated JSON values.
# Write atomically on the same filesystem; retain the preceding file as backup.
# -----------------------------------------------------------------------------
tmp="$(mktemp -- "$dir/.rstudio-context.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
printf '%s\n' "$original" | jq --argjson enabled "$target" '
  .assistant_indexing_enabled = $enabled |
  .copilot_indexing_enabled = $enabled |
  .copilot_project_workspace = $enabled
' > "$tmp" || die 'Unable to construct preferences.'

# Guard against an external edit since reading the file (best effort).
if [[ "$(cat -- "$prefs")" != "$original" ]]; then
  die 'Preferences changed concurrently; retry.'
fi
cp -p -- "$prefs" "${prefs}.context.bak" || die 'Backup failed.'
chmod --reference="$prefs" "$tmp" || die 'Cannot preserve permissions.'
mv -f -- "$tmp" "$prefs" || die 'Unable to install preferences.'

# -----------------------------------------------------------------------------
# Report the saved state, not the live status of the remote Copilot agent.
# -----------------------------------------------------------------------------
if [[ "$target" == true ]]; then
  state=ON; icon=0
else
  state=OFF; icon=5
fi
message="RStudio project context: $state (saved; restart R session if needed)"
printf '%s\n' "$message"
notify "$icon" "$message"

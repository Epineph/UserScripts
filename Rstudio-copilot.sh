#!/usr/bin/env bash

bash <<'BASH'
set -euo pipefail

# -----------------------------------------------------------------------------
# RStudio - GitHub Copilot configuration
# -----------------------------------------------------------------------------

config_dir="${HOME}/.config/rstudio"
config_file="${config_dir}/rstudio-prefs.json"
timestamp="$(date +'%Y-%m-%d_%H-%M-%S')"

mkdir -p "$config_dir"

# -----------------------------------------------------------------------------
# Preserve existing preferences
# -----------------------------------------------------------------------------


if [[ -f "$config_file" ]]; then
  jq -e 'type == "object"' "$config_file" >/dev/null
  cp -a "$config_file" "${config_file}.${timestamp}.bak"
else
  printf '{}\n' > "$config_file"
fi

# -----------------------------------------------------------------------------
# Merge Copilot preferences into existing configuration
# -----------------------------------------------------------------------------

tmp_file="$(mktemp "${config_dir}/.rstudio-prefs.XXXXXX")"
trap 'rm -f "$tmp_file"' EXIT

jq '. + {
  "assistant": "copilot",
  "assistant_completions_trigger": "auto",
  "assistant_completions_delay": 300,
  "assistant_tab_key_behavior": "suggestion",
  "assistant_indexing_enabled": false,
  "assistant_nes_enabled": true,
  "assistant_nes_autoshow": true,

  "copilot_enabled": true,
  "copilot_completions_trigger": "auto",
  "copilot_completions_delay": 300,
  "copilot_tab_key_behavior": "suggestion",
  "copilot_indexing_enabled": false,
  "copilot_project_workspace": false,
  "copilot_nes_enabled": true,
  "copilot_nes_autoshow": true,
  "copilot_show_messages": true
}' "$config_file" > "$tmp_file"

# Validate and install the resulting configuration.
jq -e 'type == "object"' "$tmp_file" >/dev/null
chmod 600 "$tmp_file"
mv -f "$tmp_file" "$config_file"

printf '\nCopilot configuration successfully installed.\n'
printf 'Configuration: %s\n' "$config_file"
BASH

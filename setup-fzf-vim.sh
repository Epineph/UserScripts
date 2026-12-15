#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
editor="${1:-nvim}"
config="${2:-}"

if [[ -z "$config" ]]; then
  case "$editor" in
    vim)  config="${HOME}/.vimrc" ;;
    nvim) config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim/init.vim" ;;
    *) echo "Usage: $0 vim|nvim [config-file]" >&2; exit 2 ;;
  esac
fi

# Quote the path as a Vimscript string, then let fnameescape handle path syntax.
repo_vim=${repo_root//\'/\'\'}
line="execute 'set runtimepath^=' . fnameescape('${repo_vim}')"

mkdir -p -- "$(dirname -- "$config")"
touch -- "$config"
if ! grep -Fqx -- "$line" "$config"; then
  printf '\n%s\n' "$line" >> "$config"
fi

printf 'Added fzf runtime path to %s\n' "$config"

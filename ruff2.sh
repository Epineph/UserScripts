#!/usr/bin/env bash
set -euo pipefail

if (($# == 0)) || [[ $1 == --help || $1 == -h ]]; then
  cat <<'HELP'
Usage
  ruff2 [ruff format options] FILE...

Format selected Python files using two spaces and an 82-column target.
These settings are applied independently of the project's Ruff configuration.
Keep a comma after the last argument to request one argument per line.

Examples
  ruff2 --diff report.py       Preview changes.
  ruff2 --check report.py      Check whether formatting is needed.
  ruff2 report.py              Apply formatting.
  ruff2 --range=10-20 app.py   Format the selection in one file.
HELP
  (($# > 0))
  exit
fi

exec ruff format --isolated \
  --config 'line-length = 82' \
  --config 'indent-width = 2' \
  --config 'format.indent-style = "space"' \
  --config 'format.skip-magic-trailing-comma = false' \
  "$@"

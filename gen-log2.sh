#!/usr/bin/env bash
# gen-log: Run a command and retain its combined stdout/stderr as a log.
# Requires Bash and GNU Coreutils (standard on Arch Linux).
#
# A hidden temporary file is used while the command runs. A completed log is
# published atomically, without overwriting an existing file.

set -u
set -o pipefail

# --- Defaults ----------------------------------------------------------------

readonly VERSION="1.0.0"
readonly DEFAULT_USERNAME="heini"
readonly DEFAULT_RELATIVE_DIR="repos/generate_install_command"

username=${GEN_LOG_USERNAME:-$DEFAULT_USERNAME}
destination=${GEN_LOG_DIRECTORY:-}
destination_type=
mkdir_mode=ask
keep_failed=0
shell_code=
shell_mode=0
tmp=
preserve_tmp=0
saved_path=

# --- Help and diagnostics ----------------------------------------------------

function usage() {
  cat <<'HELP'
Usage:
  gen-log [OPTIONS] [--] COMMAND [ARGUMENTS...]
  gen-log [OPTIONS] -c 'SHELL COMMANDS'

Run a command, display its combined stdout and stderr, and save that output
to a log. The command's nonzero exit status is preserved.

OPTIONS
  -u, --username USER     Default home is /home/USER (default: heini).
  -o, --output PATH       Existing directory or path ending in /: directory.
                          Otherwise: an exact filename.
  -d, --directory DIR     Output directory, even if it does not yet exist.
  -f, --file FILE         Exact output filename; never overwrite it.
  -m, --mkdir             Create missing output directories without asking.
      --no-mkdir          Abort if the output directory does not exist.
                          Default: ask interactively; abort without a TTY.
  -k, --keep-failed       Save unsuccessful runs as output_failed_N.txt.
                          With an explicit filename, use that filename.
  -c, --command STRING    Run a Bash command string with errexit and pipefail.
                          This must be the final wrapper option.
  -h, --help              Show help.
  -V, --version           Show the wrapper version.
  --                      End wrapper options; pass remaining arguments
                          directly to the command.

DEFAULTS
  /home/heini/repos/generate_install_command
  GEN_LOG_USERNAME       Override the default username.
  GEN_LOG_DIRECTORY      Override the default directory (absolute or relative).
  Command-line destination options override the environment directory.
  --username overrides GEN_LOG_USERNAME; it only changes the default path
  when neither an explicit destination nor GEN_LOG_DIRECTORY is supplied.
  The selected user is not impersonated and no privileges are changed.

NUMBERING
  output_1.txt, output_2.txt, ... (successes)
  output_failed_1.txt, output_failed_2.txt, ... (retained failures)
  Each sequence uses its highest existing index plus one; gaps are not reused.
  New log files are private (mode 0600). Existing files are never overwritten.

EXAMPLES
  gen-log ls -lah
  gen-log --mkdir sudo pacman -Syu
  gen-log -d ~/logs --mkdir -- git status
  gen-log -f ~/logs/upgrade.txt --mkdir sudo pacman -Syu
  gen-log -k -c 'sudo pacman -Syu && uname -a'
  gen-log -c 'printf "%s\n" hello | grep hello'
  gen-log -u alice --no-mkdir ip address

EXIT STATUS
  The wrapped command's nonzero status is returned unchanged.
  0    Command succeeded and its log was saved.
  125  Wrapper or logging error (if the command did not fail).
  130  Wrapper interrupted by SIGINT.
  143  Wrapper interrupted by SIGTERM.

NOTES
  Quote shell chains/pipelines with -c; unquoted shell operators belong to
  your invoking shell and are not captured by gen-log.
  Bash's errexit exceptions still apply to conditional/handled failures.
  Output is streamed through a pipe, not a pseudo-terminal; colors,
  progress bars and buffering may differ from a normal terminal.
  A nonzero run's output is discarded by default; no numbered log is made.
  If final publication fails, the temporary log is retained for recovery.
  The output filesystem must support hard links for atomic publication.
  Interrupting the wrapper itself discards the temporary log.
HELP
}

function note() {
  printf 'gen-log: %s\n' "$*" >&2
}

function die() {
  note "$*"
  exit 125
}

function cleanup() {
  if [[ -n "$tmp" && $preserve_tmp -eq 0 ]]; then
    rm -f -- "$tmp" || note "Could not remove temporary file: $tmp"
  fi
}

function need_value() {
  [[ $# -ge 2 && -n "$2" ]] || die "$1 requires a value."
}

function set_destination() {
  [[ -z "$destination_type" ]] ||
    die "Specify only one of --output, --directory or --file."
  destination_type=$1
  destination=$2
}

function exists() {
  # -L additionally detects dangling symbolic links.
  [[ -e "$1" || -L "$1" ]]
}

# --- Argument handling -------------------------------------------------------

while (( $# )); do
  case $1 in
    -h|--help)
      usage
      exit 0
      ;;
    -V|--version)
      printf 'gen-log %s\n' "$VERSION"
      exit 0
      ;;
    -u|--username)
      need_value "$@"
      username=$2
      shift 2
      ;;
    -o|--output|-d|--directory|-f|--file)
      need_value "$@"
      case $1 in
        -o|--output)    set_destination auto "$2" ;;
        -d|--directory) set_destination dir "$2" ;;
        -f|--file)      set_destination file "$2" ;;
      esac
      shift 2
      ;;
    -m|--mkdir)
      mkdir_mode=yes
      shift
      ;;
    --no-mkdir)
      mkdir_mode=no
      shift
      ;;
    -k|--keep-failed)
      keep_failed=1
      shift
      ;;
    -c|--command)
      need_value "$@"
      shell_code=$2
      shell_mode=1
      shift 2
      (( $# == 0 )) || die "--command must be the final wrapper option."
      break
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "Unknown wrapper option: $1 (see --help)."
      ;;
    *)
      # Everything after the command name belongs to the wrapped command.
      break
      ;;
  esac
done

if (( shell_mode == 0 && $# == 0 )); then
  usage >&2
  exit 125
fi

# --- Resolve the destination -------------------------------------------------

# The username selects a default path; it does not change $HOME or run as
# another user. Prevent path traversal through a username.
[[ "$username" =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ ]] ||
  die "Invalid username: $username"

if [[ -z "$destination" ]]; then
  home_dir="/home/$username"
  [[ -d "$home_dir" ]] || die "Home directory not found: $home_dir"
  destination="$home_dir/$DEFAULT_RELATIVE_DIR"
  destination_type=dir
elif [[ -z "$destination_type" ]]; then
  # GEN_LOG_DIRECTORY always denotes a directory, even if missing.
  destination_type=dir
fi

if [[ "$destination_type" == auto ]]; then
  if [[ -d "$destination" || "$destination" == */ ]]; then
    destination_type=dir
  else
    destination_type=file
  fi
fi

filename=
if [[ "$destination_type" == file ]]; then
  [[ "$destination" != */ && ! -d "$destination" ]] ||
    die "Not a file path: $destination (use --directory)."
  filename=$(basename -- "$destination") || die "Invalid filename."
  directory=$(dirname -- "$destination") || die "Invalid file path."
  [[ "$filename" != "." && "$filename" != ".." ]] ||
    die "Invalid filename: $filename"
else
  directory=$destination
fi

# --- Directory creation ------------------------------------------------------

function prepare_directory() {
  local answer=

  [[ -d "$directory" ]] && return 0
  exists "$directory" && die "Not a directory: $directory"

  case "$mkdir_mode" in
    no)
      die "Directory does not exist: $directory (creation disabled)."
      ;;
    ask)
      if [[ ! -t 0 || ! -t 2 ]]; then
        die "Directory does not exist: $directory. Use --mkdir to create it."
      fi
      printf 'Create output directory "%s"? [y/N] ' "$directory" >&2
      read -r answer || die "Directory creation not confirmed."
      [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]] ||
        die "Directory creation declined; command not executed."
      ;;
  esac

  mkdir -p -- "$directory" || die "Cannot create directory: $directory"
}

prepare_directory

# Resolve to an absolute path without changing the wrapped command's CWD.
directory=$(cd -P -- "$directory" && pwd -P) ||
  die "Cannot access output directory."

if [[ -n "$filename" ]] && exists "$directory/$filename"; then
  die "Output file already exists: $directory/$filename"
fi

# --- Number allocation and atomic publication --------------------------------

function next_number() {
  local stem=$1 path index max=0
  local LC_ALL=C

  # Occupied filenames, including dangling links, must not be overwritten.
  for path in "$directory"/"${stem}"_*.txt; do
    exists "$path" || continue
    index=${path##*/}
    index=${index#"${stem}"_}
    index=${index%.txt}
    [[ "$index" =~ ^[0-9]+$ ]] || continue

    # Handle leading zeroes as decimal, never as octal.
    while [[ "${#index}" -gt 1 && "$index" == 0* ]]; do
      index=${index#0}
    done

    if (( ${#index} > 18 )); then
      note "Index too large: $path"
      return 1
    fi
    if (( 10#$index > max )); then
      max=$((10#$index))
    fi
  done

  if (( max >= 999999999999999999 )); then
    note "Numbering range exhausted."
    return 1
  fi
  printf '%s\n' "$((max + 1))"
}

function publish_log() {
  local stem=$1 candidate number link_error

  if [[ -n "$filename" ]]; then
    candidate="$directory/$filename"
    if link_error=$(ln -T -- "$tmp" "$candidate" 2>&1); then
      saved_path=$candidate
      return 0
    fi
    note "$link_error"
    return 1
  fi

  # A hard link is an atomic, no-clobber publication on Linux. If another
  # instance wins a numbering race, rescan and try the next available index.
  while :; do
    number=$(next_number "$stem") || return 1
    candidate="$directory/${stem}_${number}.txt"

    if link_error=$(ln -T -- "$tmp" "$candidate" 2>&1); then
      saved_path=$candidate
      return 0
    fi
    if exists "$candidate"; then
      continue
    fi
    note "$link_error"
    return 1
  done
}

# --- Execute and capture -----------------------------------------------------

# mktemp creates a private file (0600) on the same filesystem as the log.
# No numbered file exists until the command's exit status is known.
tmp=$(mktemp -- "$directory/.gen-log.XXXXXXXX") ||
  die "Cannot create temporary log in: $directory"

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Do not use set -e in the wrapper: failing commands are expected here.
# Capture PIPESTATUS immediately; even an assignment can otherwise erase it.
# GNU tee continues logging if its terminal/pipe consumer closes early.
if (( shell_mode )); then
  bash -e -o pipefail -c "$shell_code" 2>&1 |
    tee --output-error=warn-nopipe -- "$tmp"
  statuses=("${PIPESTATUS[@]}")
else
  "$@" 2>&1 | tee --output-error=warn-nopipe -- "$tmp"
  statuses=("${PIPESTATUS[@]}")
fi

command_status=${statuses[0]}
tee_status=${statuses[1]}

# --- Retention policy and final status ----------------------------------------

if (( command_status != 0 && keep_failed == 0 )); then
  note "Command failed (exit $command_status); log discarded."
  exit "$command_status"
fi

if (( tee_status != 0 )); then
  preserve_tmp=1
  note "Output capture failed (tee exit $tee_status)."
  note "Partial log retained for recovery: $tmp"
  (( command_status == 0 )) && exit 125
  exit "$command_status"
fi

stem=output
if (( command_status != 0 )); then
  stem=output_failed
fi

if ! publish_log "$stem"; then
  preserve_tmp=1
  note "Could not publish log; captured output retained at: $tmp"
  (( command_status == 0 )) && exit 125
  exit "$command_status"
fi

if (( command_status == 0 )); then
  note "Saved: $saved_path"
else
  note "Command failed (exit $command_status); saved: $saved_path"
fi

exit "$command_status"

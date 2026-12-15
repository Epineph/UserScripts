#!/usr/bin/env bash
set +ax
set -euo pipefail

program=7z-encrypt
output=''
compression=''
passphrase_file=''
receiver=''
method=''
remote_path=''
username=''
address=''
stage=''
prune_files=0
remove_empty=0
prune_work=''

# -----------------------------------------------------------------------------
# Command-line interface
# -----------------------------------------------------------------------------

function usage() {
  cat <<'HELP'
Usage
  7z-encrypt [wrapper options] a|u [7z switches] ARCHIVE.7z SOURCE...
  7z-encrypt [wrapper options] --output DEST a|u [7z switches] SOURCE...
  7z-encrypt [--passphrase-file FILE] l|t|e|x [7z arguments]
  7z-encrypt b|h|i [7z arguments]

Creates a fresh 7z archive with encrypted contents and filenames. 7z tests
the archive before publication. Source files are kept by default.

Wrapper options go before the 7z command. The rest use ordinary 7z syntax.
  --output DEST             A .7z path, an existing directory, or a mounted
                            Linux block device. Directories/devices get a
                            timestamped backup-*.7z filename.
  --compression LEVEL       low (1), medium (5), heavy (9), or a number 0-9.
                            0 stores without compression. The default is 5.
                            Native -mx is available for the same scale.
  --passphrase-file FILE    One nonempty line from a private regular file
                            owned by you. The default is a hidden prompt.
  --receiver USER@HOST      Send a verified copy over SSH.
  --receiver-path DIR       Existing directory on the receiver.
  --method ssh, --ssh       Explicit SSH form with the three options below.
  --username USER           SSH login name.
  --ip-address HOST         IP or hostname. --ip-adress is also accepted.
  --remote-path DIR         Same as --receiver-path or --remote-directory.
  --prune-source-files      Requires --remove-empty-directories and SSH.
  --remove-empty-directories
                            Remove emptied source directories as well.
  -h, --help                Show this help.

Switches such as -mx, -mmt, -ms, -snl, -x, -i, @listfile and -- work as in 7z.
With -v, the complete set appears in ARCHIVE.7z.parts/. Open the .001 part.
Read commands use the native 7z prompt or --passphrase-file.
Creation reserves the password, header and format switches. Bare -p, -mhe=on
and -t7z are accepted. Both a and u require a fresh destination. Put the
output and any passphrase file outside the source tree. The wrapper rejects
source deletion (-sdel), extra output (-u), and stream input/output.

SSH keeps the local archive and sends only the encrypted artifact. The
destination uses SSH, sh, tar and GNU coreutils, and verifies SHA-256 before
publishing. The receiver path is an absolute directory. Use a destination name
that is available on both sides. A failed transfer still leaves a local copy.

On Arch Linux, missing 7-Zip prints the pacman command. If the Arch package
repository is reachable, the wrapper offers to install 7zip interactively.

Pruning requires literal source paths, an interactive terminal, Python 3 and
both pruning flags. After the SSH copy verifies, type YES and then the full
remote destination shown. Pruning keeps symbolic links and skips directories
that still contain entries.

Examples
  7z-encrypt a -snl work.7z "$HOME/work"
  7z-encrypt --compression low --output /dev/sdaN a -snl "$HOME/work"
  7z-encrypt --compression heavy a record.7z "$HOME/Documents"
  7z-encrypt --compression 7 a record.7z "$HOME/Documents"
  7z-encrypt a -mx=0 -v3900m media.7z "$HOME/Videos"
  7z-encrypt --passphrase-file "$passfile" t work.7z
  7z-encrypt --receiver user@192.168.1.1 --receiver-path /srv/backups \
    a -snl work.7z "$HOME/work"
  7z-encrypt --method ssh --username user --ip-address 192.168.1.1 \
    --remote-path /srv/backups --passphrase-file "$passfile" \
    --output /mnt/backup/work.7z a -snl "$HOME/work"
HELP
}

function die() {
  printf '%s: %s\n' "$program" "$*" >&2
  exit 1
}

function set_receiver() {
  if [[ -z $receiver$method$remote_path$username$address ]]; then
    return
  fi
  [[ -z $method || $method == ssh ]] || die 'The transfer method is ssh.'
  if [[ -n $receiver ]]; then
    [[ -z $username$address ]] ||
      die 'Use --receiver or --username with --ip-address.'
    [[ $receiver == *@* ]] || die 'Use --receiver USER@HOST.'
    username=${receiver%%@*}
    address=${receiver#*@}
  fi
  [[ $username =~ ^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$ ]] ||
    die 'Provide a valid SSH username.'
  [[ $address =~ ^[a-zA-Z0-9:][a-zA-Z0-9.:%_-]*$ ]] ||
    die 'Provide an IP address or hostname for SSH.'
  [[ $remote_path == /* ]] ||
    die 'Provide an absolute --remote-path on the receiver.'
  receiver="$username@$address"
  command -v ssh >/dev/null || die 'Install OpenSSH for SSH transfer.'
}

function find_archiver() {
  local answer='' url=https://geo.mirror.pkgbuild.com/extra/os/x86_64/extra.db
  local -a install_cmd=(pacman -S --needed 7zip)
  if archiver=$(command -v 7zz || command -v 7z); then
    return
  fi

  printf '%s: 7-Zip is missing. Install the 7zip package.\n' "$program" >&2
  if [[ ! -f /etc/arch-release ]] || ! command -v pacman >/dev/null; then
    die 'Use your operating system package manager to install 7-Zip.'
  fi
  # Archiso omits the repository databases from its live image.
  if [[ -d /run/archiso ]] &&
    [[ $(findmnt -rn -o FSTYPE --mountpoint /) == overlay ]] &&
    ! pacman -Si 7zip >/dev/null 2>&1; then
    install_cmd=(pacman -Sy --needed 7zip)
  fi
  if ((EUID != 0)); then
    install_cmd=(sudo "${install_cmd[@]}")
  fi
  printf '  %s\n' "${install_cmd[*]}" >&2
  [[ -t 0 ]] || die 'Run the command above when you are ready to install.'
  command -v curl >/dev/null ||
    die 'curl is needed to check the Arch mirror. Use the command above.'
  if ! curl --head --location --fail --silent --connect-timeout 4 \
    --max-time 8 -- "$url" >/dev/null; then
    die 'Could not reach an Arch package mirror. Use the command when online.'
  fi
  IFS= read -r -p 'Run the installation command above? [y/N] ' answer ||
    die 'Installation cancelled.'
  case "${answer,,}" in
    y | yes) "${install_cmd[@]}" || die 'Package installation failed.' ;;
    *) die 'Installation declined.' ;;
  esac
  hash -r
  archiver=$(command -v 7zz || command -v 7z) ||
    die '7-Zip is still unavailable on PATH.'
}

# -----------------------------------------------------------------------------
# Passphrase and output paths
# -----------------------------------------------------------------------------

function read_passphrase() {
  local phrase='' confirmation='' permissions
  export -n phrase confirmation

  if [[ -n $passphrase_file ]]; then
    [[ -f $passphrase_file && -O $passphrase_file && -r $passphrase_file &&
      ! -L $passphrase_file ]] ||
      die 'Use a readable, regular passphrase file owned by you.'
    permissions=$(stat -c %a -- "$passphrase_file")
    (((8#$permissions & 077) == 0)) ||
      die 'Set the passphrase file mode to 600 or 400.'
    if IFS= read -r -d '' phrase <"$passphrase_file"; then
      die 'The passphrase file contains a NUL byte.'
    fi
    phrase=${phrase%$'\n'}
  else
    [[ -t 0 ]] || die 'Use a terminal or supply --passphrase-file FILE.'
    IFS= read -rs -p 'Archive passphrase: ' phrase || die 'Passphrase cancelled.'
    printf '\n' >&2
    IFS= read -rs -p 'Repeat passphrase: ' confirmation ||
      die 'Passphrase cancelled.'
    printf '\n' >&2
    [[ $phrase == "$confirmation" ]] || die 'Passphrases differ.'
  fi

  [[ -n $phrase && $phrase != *$'\n'* && $phrase != *$'\r'* ]] ||
    die 'Use a nonempty passphrase on a single line.'
  printf '%s' "$phrase"
}

function resolve_output() {
  local dest=$1 mount_target
  if [[ -b $dest || ($dest == /dev/* && ! -d $dest) ]]; then
    [[ -b $dest ]] || die "Output device is not a block device: $dest"
    mount_target=$(findmnt -rn -o TARGET --source "$dest") ||
      die "Mount the selected partition before running the wrapper: $dest"
    [[ $mount_target == /* && $mount_target != / &&
      $mount_target != *$'\n'* ]] ||
      die 'Provide the exact destination directory for this device.'
    # findmnt --raw prints unsafe bytes using hex escapes.
    printf -v dest '%b' "$mount_target"
  fi
  if [[ -d $dest ]]; then
    dest="${dest%/}/backup-$(date +%F_%H-%M-%S).7z"
  fi
  printf '%s' "$dest"
}

function output_mount_id() {
  findmnt -rn -o ID --source "$1" --mountpoint "$2"
}

# -----------------------------------------------------------------------------
# SSH copy
# -----------------------------------------------------------------------------

function quote_remote() {
  # OpenSSH sends a command string to the receiver's shell.
  printf "'%s'" "${1//\'/\'\\\'\'}"
}

function send_archive() {
  local archive=$1 parent item manifest nonce remote_script remote_command reply
  parent=${archive%/*}
  parent=${parent:-/}
  item=${archive##*/}
  manifest=$(
    cd -- "$parent" || exit 1
    if [[ -d $item ]]; then
      shopt -s dotglob
      sha256sum -- "$item"/*
    else
      sha256sum -- "$item"
    fi
  ) || die "Could not hash the local archive: $archive"
  nonce=$(od -An -N16 -tx1 /dev/urandom | tr -d '[:space:]')

  remote_script=$(
    cat <<'REMOTE'
set -eu
umask 077
cd -- "$1"
item=$2
case "$item" in
  ''|.|..|*/*) exit 2 ;;
esac
if [ -e "$item" ] || [ -L "$item" ]; then
  printf 'Receiver already has %s\n' "$item" >&2
  exit 1
fi
stage=$(mktemp -d .7z-receive.XXXXXXXX)
trap 'rm -rf -- "$stage"' 0
trap 'exit 1' HUP INT TERM
tar -xf - -C "$stage"
(
  cd -- "$stage"
  printf '%s\n' "$3" | sha256sum --check --status
)
mv -nT -- "$stage/$item" "$item"
if [ -e "$stage/$item" ]; then
  printf 'Receiver already has %s\n' "$item" >&2
  exit 1
fi
printf '7z-encrypt-ok %s\n' "$4"
REMOTE
  )
  remote_command="sh -c $(quote_remote "$remote_script") sh"
  remote_command+=" $(quote_remote "$remote_path") $(quote_remote "$item")"
  remote_command+=" $(quote_remote "$manifest") $(quote_remote "$nonce")"

  reply=$(tar -cf - -C "$parent" -- "$item" |
    ssh -T -- "$receiver" "$remote_command") ||
    die 'SSH copy failed.'
  [[ $reply == "7z-encrypt-ok $nonce" ]] ||
    die 'Receiver did not confirm the verified copy.'
  printf 'Verified SSH copy at %s:%s/%s\n' "$receiver" "${remote_path%/}" "$item"
}

# -----------------------------------------------------------------------------
# Create and verify an encrypted archive
# -----------------------------------------------------------------------------

function cleanup() {
  if [[ -n $stage ]]; then
    rm -rf -- "$stage"
  fi
  if [[ -n $prune_work ]]; then
    rm -rf -- "$prune_work"
  fi
}

function confirm_prune() {
  local helper=$1 manifest=$2 archive=$3 answer=''
  local destination="$receiver:${remote_path%/}/${archive##*/}"
  shift 3

  printf 'Pruning will remove verified originals from these paths.\n' >&2
  printf '  %q\n' "$@" >&2
  if ! IFS= read -r -p 'Are you sure? Type YES: ' answer ||
    [[ $answer != YES ]]; then
    printf 'Pruning cancelled. All originals kept.\n'
    return
  fi
  printf 'Verified destination: %s\n' "$destination" >&2
  if ! IFS= read -r -p 'Are you REALLY sure? Type the destination: ' answer ||
    [[ $answer != "$destination" ]]; then
    printf 'Pruning cancelled. All originals kept.\n'
    return
  fi
  python3 "$helper" prune "$manifest"
}

function create_archive() {
  local cmd=$1 archiver=$2 arg option archive='' parent item product entry final
  local archive_index=0 source_selected=0 switches=1 split=0
  local archive_passphrase='' canonical lexical script_path helper manifest
  local mount_id='' transfer_failed=0
  local -a args=() preset=() sources=()
  shift 2
  export -n archive_passphrase

  case "$compression" in
    '') ;;
    low) preset=(-mx=1) ;;
    medium) preset=(-mx=5) ;;
    heavy) preset=(-mx=9) ;;
    [0-9]) preset=("-mx=$compression") ;;
    *) die 'Choose low, medium, heavy, or a compression level from 0 to 9.' ;;
  esac

  if [[ -n $output ]]; then
    archive=$(resolve_output "$output")
    args=("$archive")
  fi
  for arg in "$@"; do
    option=${arg,,}
    if ((switches)) && [[ $arg == -* ]]; then
      if ((prune_files)); then
        # A filtered or transformed selection cannot authorize source removal.
        case "$option" in
          -spd | -r- | -snl) continue ;;
          -- | -p | -mhe=on | -t7z | -sse | -sae) ;;
          -mx* | -mmt* | -ms* | -v* | -bb* | -bd | -bt) ;;
          *) die 'This native option cannot be used with source pruning.' ;;
        esac
      fi
      case "$option" in
        --) switches=0 ;;
        -p | -mhe=on | -t7z | -sse | -sae) continue ;;
        -sdel*) die 'The wrapper keeps every source file. Remove -sdel.' ;;
        -p* | -mhe* | -t* | -u* | -si* | -so* | -sfx* | -sa* | -an* | -seml*)
          die 'A native switch conflicts with protected backup creation.'
          ;;
        -mx*)
          [[ -z $compression ]] || die 'Use --compression or -mx.'
          ;;
        -v*) split=1 ;;
        -i*) source_selected=1 ;;
      esac
    elif [[ -z $archive ]]; then
      archive=$arg
      archive_index=${#args[@]}
    else
      source_selected=1
      if ((prune_files)); then
        if ((switches)) && [[ $arg == @* ]]; then
          die 'Pruning requires literal paths. Put -- before a path with @.'
        fi
        IFS= read -r -d '' canonical < <(realpath -ez -- "$arg") ||
          die 'A pruning source does not exist.'
        IFS= read -r -d '' lexical < <(realpath -esz -- "$arg") ||
          die 'A pruning source does not exist.'
        [[ $canonical == "$lexical" ]] ||
          die 'Pruning requires source paths without symbolic-link components.'
        sources+=("$canonical")
        arg=$canonical
      fi
    fi
    args+=("$arg")
  done
  [[ $archive == *.7[zZ] ]] || die 'Choose an output filename ending in .7z.'
  ((source_selected)) || die 'Supply a source path or a 7z -i selector.'
  [[ $archive == /* ]] || archive="$PWD/$archive"

  final=$archive
  if ((split)); then
    final+=.parts
  fi
  [[ ! -e $final && ! -L $final ]] ||
    die "Destination already exists: $final"
  parent=${archive%/*}
  parent=${parent:-/}
  item=${archive##*/}
  [[ -d $parent ]] || die "Output directory does not exist: $parent"
  if [[ -b $output ]]; then
    mount_id=$(output_mount_id "$output" "$parent") ||
      die 'The output partition is no longer mounted at the selected location.'
    [[ $mount_id =~ ^[0-9]+$ ]] || die 'Output mount is ambiguous.'
  fi
  set_receiver
  if ((prune_files)); then
    [[ -n $receiver && -t 0 ]] ||
      die 'Pruning requires SSH delivery and an interactive terminal.'
    command -v python3 >/dev/null || die 'Install Python 3 for pruning.'
    script_path=$(realpath -e -- "${BASH_SOURCE[0]}")
    helper="${script_path%/*}/libexec/7z-prune-sources.py"
    [[ -f $helper ]] || die 'Keep the wrapper and its libexec helper together.'
    preset+=(-spd -r- -snl)
  fi
  archive_passphrase=$(read_passphrase)
  [[ -z $mount_id || $(output_mount_id "$output" "$parent") == "$mount_id" ]] ||
    die 'The output mount changed while waiting for the passphrase.'
  umask 077
  trap cleanup EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
  if ((prune_files)); then
    prune_work=$(mktemp -d)
    manifest="$prune_work/sources.json"
    python3 "$helper" snapshot "$manifest" "$parent" "$passphrase_file" \
      "${sources[@]}"
  fi
  stage=$(mktemp -d -- "$parent/.7z-stage.XXXXXXXX")

  product="$stage/$item"
  entry=$product
  if ((split)); then
    product+=.parts
    mkdir -- "$product"
    entry="$product/$item"
  fi
  args[archive_index]=$entry
  # Keep the passphrase in a pipe, with one line for each of 7z's prompts.
  printf '%s\n%s\n' "$archive_passphrase" "$archive_passphrase" |
    "$archiver" "$cmd" -t7z -mhe=on -p -sse -sae "${preset[@]}" "${args[@]}" ||
    die '7-Zip did not complete successfully. Check its output.'

  if ((split)); then
    entry+=.001
  fi
  [[ -s $entry ]] || die '7-Zip produced no readable archive.'
  if "$archiver" l -p -- "$entry" </dev/null >/dev/null 2>&1; then
    die '7-Zip listed the archive without a passphrase.'
  fi
  printf '%s\n' "$archive_passphrase" | "$archiver" t -bso0 -- "$entry" ||
    die 'The new archive did not pass the integrity test.'
  if ((prune_files)); then
    printf '%s\n' "$archive_passphrase" |
      "$archiver" l -sccUTF-8 -slt -ba -- "$entry" |
      python3 "$helper" verify "$manifest" ||
      die 'The archive could not be matched to the files selected for pruning.'
  fi
  unset archive_passphrase

  if [[ -n $receiver ]]; then
    # Hash and stream the same files that passed the local integrity test.
    (send_archive "$product") || transfer_failed=1
  fi
  [[ -z $mount_id || $(output_mount_id "$output" "$parent") == "$mount_id" ]] ||
    die 'The output mount changed before local publication.'
  mv -nT -- "$product" "$final"
  [[ ! -e $product ]] || die "Destination already exists: $final"
  printf 'Verified encrypted backup at %s\n' "$final"
  ((! transfer_failed)) ||
    die "SSH verification failed. The verified local archive is at $final"
  if ((prune_files)); then
    confirm_prune "$helper" "$manifest" "$final" "${sources[@]}"
  fi
}

# -----------------------------------------------------------------------------
# Dispatch
# -----------------------------------------------------------------------------

while (($#)); do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --ssh)
      method=ssh
      shift
      ;;
    --prune-source-files)
      prune_files=1
      shift
      ;;
    --remove-empty-directories)
      remove_empty=1
      shift
      ;;
    --output | --compression | --passphrase-file | --receiver | \
      --receiver-path | --method | --username | --ip-address | \
      --ip-adress | --remote-path | --remote-directory)
      (($# >= 2)) && [[ -n $2 && $2 != --* ]] || die "$1 requires a value."
      case "$1" in
        --output) output=$2 ;;
        --compression) compression=$2 ;;
        --passphrase-file) passphrase_file=$2 ;;
        --receiver) receiver=$2 ;;
        --method) method=$2 ;;
        --username) username=$2 ;;
        --ip-address | --ip-adress) address=$2 ;;
        --remote-path | --receiver-path | --remote-directory) remote_path=$2 ;;
      esac
      shift 2
      ;;
    --*) die 'Unknown wrapper option. See 7z-encrypt --help.' ;;
    *) break ;;
  esac
done

(($#)) || {
  usage
  exit 1
}
cmd=${1,,}
shift
((prune_files == remove_empty)) || die 'Use both pruning flags together.'
case "$cmd" in
  a | u | l | t | e | x | b | h | i) ;;
  d | rn) die 'Use a fresh destination with this backup wrapper.' ;;
  *) die 'Unknown 7-Zip command. See 7z-encrypt --help.' ;;
esac
find_archiver
case "$cmd" in
  a | u) create_archive "$cmd" "$archiver" "$@" ;;
  l | t | e | x | b | h | i)
    ((! prune_files)) || die 'Pruning applies only to archive creation.'
    [[ -z $output$compression$receiver$method$remote_path$username$address ]] ||
      die 'Output, compression, and SSH options apply to archive creation.'
    switches=1
    for arg in "$@"; do
      [[ $arg != -- ]] || switches=0
      if ((switches)); then
        case "${arg,,}" in
          -p?*) die 'Use a hidden prompt or --passphrase-file.' ;;
          -p | -si*)
            [[ -z $passphrase_file ]] ||
              die 'Use --passphrase-file without native -p or -si.'
            ;;
        esac
      fi
    done
    if [[ -n $passphrase_file ]]; then
      case "$cmd" in
        l | t | e | x)
          unset archive_passphrase
          archive_passphrase=$(read_passphrase)
          export -n archive_passphrase
          printf '%s\n' "$archive_passphrase" | "$archiver" "$cmd" "$@"
          ;;
        *) die 'This 7-Zip command does not use a passphrase.' ;;
      esac
    else
      exec "$archiver" "$cmd" "$@"
    fi
    ;;
esac

#!/usr/bin/env bash
# Trim, resize and compress a local video to an H.264/AAC MP4.
set -euo pipefail
export LC_ALL=C

function usage() {
  cat <<'HELP'
Usage: ffclip [OPTIONS] INPUT [TARGET_MB [OUTPUT.mp4]]

With no options, recording.mkv becomes recording-50MB.mp4 beside the input.
The default cap is 50 decimal MB. Fit within 1280x720 without enlarging.

  -s, --start TIME       Start of the clip (default 0).
  -e, --end TIME         End on the original timeline (default end of file).
  -b, --target-size SIZE Maximum final MP4 size. Examples: 50MB, 49.5MiB.
                         A bare number means decimal MB (1 MB = 1,000,000 B).
      --fit WxH          Maximum width and height. No padding or upscaling.
  -r, --resize WxH       Exact canvas in pixels, e.g. 1280x720. Fit the image
                         inside and add black bars where needed. Can upscale.
      --height H         Scale to this height with proportional width, no bars.
      --keep-resolution  Retain source dimensions, rounding down to even pixels.
      --crf N            Use constant quality (0-51) instead of a size limit.
                         Lower values give higher quality. Try 23 to start.
      --audio-kbps N     Force AAC encoding at N kbit/s, including AAC inputs.
      --no-audio         Omit audio. Video-only inputs also work automatically.
      --preset NAME      x264 preset, ultrafast to veryslow (default medium).
  -o, --output FILE      Destination .mp4. Existing files are protected.
  -h, --help             Show this help and exit.

TIME accepts seconds, MM:SS or HH:MM:SS, with optional fractional seconds
(up to six digits). Choose one resize option and use even dimensions.
The first video stream (excluding cover art) and first audio stream are used.
Subtitles, data tracks and chapters are omitted.

Whole files retain AAC audio when its bitrate is available. For cuts, other
codecs or missing audio bitrates, audio is encoded to AAC at 128 kbit/s.

A size limit enables two-pass encoding. The finished file is measured before
it is saved. An overshoot triggers up to two retries at lower video bitrates.
Simple footage can finish well below the limit. Extremely small limits can
require less audio, a shorter clip, or both.

Examples:
  ffclip recording.mkv
  ffclip recording.mkv 25 smaller.mp4
  ffclip -s 01:10 -e 02:40 -b 25MB -o excerpt.mp4 recording.mkv
  ffclip -b 50MiB --height 720 recording.mkv
  ffclip --resize 1280x720 --crf 20 -o presentation.mp4 recording.mkv

Requires Bash, FFmpeg with libx264 and AAC, ffprobe, awk and GNU coreutils.
HELP
}

function die() {
  printf 'ffclip: %s\n' "$*" >&2
  exit 1
}

# ---- Parse options ----------------------------------------------------------

start=0
end=''
size=''
geometry=''
dimensions=''
crf=''
audio_kbps=''
keep_audio=1
preset=medium
output=''
inputs=()

function set_geometry() {
  [[ -z $geometry ]] || die 'Choose just one resize option. See --help.'
  geometry=$1
  dimensions=${2-}
}

while (($#)); do
  case $1 in
    -h|--help) usage; exit 0 ;;
    --no-audio) keep_audio=0; shift; continue ;;
    --keep-resolution) set_geometry original; shift; continue ;;
    --) shift; inputs+=("$@"); break ;;
    -s|--start|-e|--end|-b|--target-size|-r|--resize|--fit|--height|--crf|\
    --audio-kbps|--preset|-o|--output)
      [[ -n ${2-} ]] || die "Missing value for $1."
      case $1 in
        -s|--start) start=$2 ;;
        -e|--end) end=$2 ;;
        -b|--target-size) size=$2 ;;
        -r|--resize) set_geometry canvas "$2" ;;
        --fit) set_geometry fit "$2" ;;
        --height) set_geometry height "$2" ;;
        --crf) crf=$2 ;;
        --audio-kbps) audio_kbps=$2 ;;
        --preset) preset=$2 ;;
        -o|--output) output=$2 ;;
      esac
      shift 2 ;;
    -*) die "Unknown option '$1'. See --help or use -- before a filename." ;;
    *) inputs+=("$1"); shift ;;
  esac
done

((${#inputs[@]} >= 1 && ${#inputs[@]} <= 3)) ||
  die 'Usage: ffclip [OPTIONS] INPUT [TARGET_MB [OUTPUT.mp4]]'
if ((${#inputs[@]} >= 2)); then
  [[ -z $size ]] || die 'Size supplied twice (positional and --target-size).'
  size=${inputs[1]}
  [[ $size ]] || die 'The positional size is empty.'
fi
if ((${#inputs[@]} == 3)); then
  [[ -z $output ]] || die 'Output supplied twice (positional and --output).'
  output=${inputs[2]}
  [[ $output ]] || die 'The positional output is empty.'
fi
input=${inputs[0]}
[[ $input == /* ]] || input=$PWD/$input
[[ -f $input && -r $input ]] || die "Cannot read input: $input"
[[ ! ( $size && $crf ) ]] || die 'Choose either --target-size or --crf.'
if [[ $crf ]]; then
  [[ $crf =~ ^[0-9]{1,2}$ ]] && ((10#$crf <= 51)) || die 'CRF must be 0-51.'
else
  size=${size:-50MB}
fi
if [[ $audio_kbps ]]; then
  ((keep_audio)) || die 'Choose either --no-audio or --audio-kbps.'
  [[ $audio_kbps =~ ^[1-9][0-9]{0,3}$ ]] || die 'Invalid AAC bitrate in kbit/s.'
fi
case $preset in
  ultrafast|superfast|veryfast|faster|fast|medium|slow|slower|veryslow) ;;
  *) die "Unknown x264 preset: $preset" ;;
esac
for tool in ffmpeg ffprobe awk stat mktemp mv; do
  command -v "$tool" >/dev/null || die "Missing command: $tool"
done

# ---- Interpret times and the size budget ------------------------------------

function time_us() {
  # Use integer microseconds for comparisons and FFmpeg's seek/trim options.
  # In MM:SS the minutes can exceed 59. In HH:MM:SS they wrap at 60.
  local clock='^([0-9]{1,9}:)?([0-9]{1,9}:)?[0-9]{1,9}([.][0-9]{1,6})?$'
  [[ $1 =~ $clock ]] || die "Invalid time '$1'. See --help."
  awk -v t="$1" 'BEGIN {
    n = split(t, a, ":")
    if ((n > 1 && a[n] + 0 >= 60) || (n == 3 && a[2] + 0 >= 60)) exit 1
    sec = 0
    for (i = 1; i <= n; i++) sec = sec * 60 + a[i]
    if (sec > 9000000000) exit 1
    printf "%.0f\n", sec * 1000000
  }' || die "Time outside supported range: $1"
}

start_us=$(time_us "$start")
end_us=''
if [[ $end ]]; then
  end_us=$(time_us "$end")
  ((end_us > start_us)) || die '--end must be later than --start.'
fi

video=$(ffprobe -v error -of default=nw=1:nk=1 -select_streams V:0 \
  -show_entries stream=index "$input")
[[ $video ]] || die 'No video stream found (cover art is excluded).'
metadata=$(ffprobe -v error -of default=nw=1 -select_streams a:0 \
  -show_entries format=duration:stream=codec_name,bit_rate "$input")
source_time='' audio_codec='' source_bps=''
while IFS='=' read -r key value; do
  case $key in
    duration) source_time=$value ;;
    codec_name) audio_codec=$value ;;
    bit_rate) source_bps=$value ;;
  esac
done <<< "$metadata"
if [[ $source_time =~ ^[0-9]+([.][0-9]{1,6})?$ ]]; then
  source_us=$(time_us "$source_time")
  ((start_us < source_us)) || die "Start is past or at EOF ($source_time s)."
  end_us=${end_us:-$source_us}
  ((end_us <= source_us)) || die "End is past EOF ($source_time s)."
fi

duration_us=''
if [[ $end_us ]]; then
  duration_us=$((end_us - start_us))
fi

# Copy eligible whole-file AAC packets; re-encode on cuts for accurate seeking.
audio_options=(-an)
audio_bps=0
audio_label='no audio'
if ((keep_audio)) && [[ $audio_codec ]]; then
  if [[ $audio_codec == aac && $source_bps =~ ^[1-9][0-9]*$ &&
        ! $audio_kbps && ! $end ]] && ((start_us == 0)); then
    audio_options=(-map 0:a:0 -c:a copy)
    audio_bps=$source_bps
    audio_label='copy AAC'
  else
    audio_kbps=${audio_kbps:-128}
    audio_options=(-map 0:a:0 -c:a aac -b:a "${audio_kbps}k")
    audio_bps=$((audio_kbps * 1000))
    audio_label="encode AAC at $audio_kbps kbit/s"
  fi
fi
limit=0
if [[ $size ]]; then
  [[ $duration_us ]] || die 'Unknown duration. Give --end for size targeting.'
  size_pattern='^([0-9]{1,9}([.][0-9]{1,6})?)(MB|MIB)?$'
  [[ ${size^^} =~ $size_pattern ]] || die 'Use a size like 50MB or 49.5MiB.'
  amount=${BASH_REMATCH[1]}
  fraction=${BASH_REMATCH[2]#.}
  unit=${BASH_REMATCH[3]}
  if [[ -z $unit ]]; then size+=MB; fi
  factor=1000000
  if [[ $unit == MIB ]]; then factor=1048576; fi
  # Convert decimals to whole bytes without floating-point rounding.
  whole=${amount%%.*}
  fraction+=000000
  limit=$((10#$whole * factor + 10#${fraction:0:6} * factor / 1000000))
  ((limit > 0)) || die 'Size must be at least one byte.'
  # bytes * 8 / microseconds * 1000 = kbit/s. Reserve 4% for overhead.
  rate=$(awk -v b="$limit" -v t="$duration_us" -v a="$audio_bps" \
    'BEGIN {printf "%.0f", int(0.96 * b * 8000 / t - a / 1000)}')
fi

# ---- Compose the scale filter and output path -------------------------------

function even_pixels() {
  [[ $1 =~ ^[1-9][0-9]{0,4}$ ]] && (( $1 % 2 == 0 )) ||
    die "Expected a positive even dimension in pixels, got '$1'."
}

if [[ ${geometry:-fit} == fit || $geometry == canvas ]]; then
  box=${dimensions:-1280x720}
  [[ $box =~ ^([0-9]+)[xX]([0-9]+)$ ]] || die 'Use dimensions like 1280x720.'
  width=${BASH_REMATCH[1]}
  box_height=${BASH_REMATCH[2]}
  even_pixels "$width"
  even_pixels "$box_height"
  if [[ $geometry == canvas ]]; then
    # dar includes the source pixel aspect ratio, including anamorphic video.
    scaled_w="max(2,2*round(min($width,$box_height*dar)/2))"
    scaled_h="max(2,2*round(min($box_height,$width/dar)/2))"
    filter="scale=w='$scaled_w':h='$scaled_h':flags=lanczos,setsar=1"
    filter+=",pad=$width:$box_height:(ow-iw)/2:(oh-ih)/2"
  else
    filter="scale=w='min(iw,$width)':h='min(ih,$box_height)'"
    filter+=":force_original_aspect_ratio=decrease:force_divisible_by=2"
    filter+=":flags=lanczos"
  fi
elif [[ $geometry == height ]]; then
  even_pixels "$dimensions"
  filter="scale=w='max(2,2*round($dimensions*dar/2))':h=$dimensions"
  filter+=":flags=lanczos,setsar=1"
else
  # FFmpeg preserves display aspect ratio when rounding odd source dimensions.
  filter="scale=w='max(2,trunc(iw/2)*2)':h='max(2,trunc(ih/2)*2)'"
fi

if [[ -z $output ]]; then
  name=${input##*/}
  stem=${name%.*}
  stem=${stem:-$name}
  suffix=''
  if ((start_us)) || [[ $end ]]; then
    suffix+="-${start//:/-}"
    suffix+="_to_${end//:/-}"
    [[ $end ]] || suffix+=EOF
  fi
  case $geometry in
    canvas) suffix+="-$dimensions" ;;
    fit) suffix+="-fit-$dimensions" ;;
    height) suffix+="-${dimensions}p" ;;
    original) suffix+="-original" ;;
  esac
  if [[ $size ]]; then suffix+="-$size"; else suffix+="-crf$crf"; fi
  output="${input%/*}/${stem}${suffix}.mp4"
fi
[[ ${output,,} == *.mp4 ]] || die 'Output must end in .mp4.'
[[ $output == /* ]] || output=$PWD/$output
[[ ! -e $output && ! -L $output ]] || die "Output already exists: $output"
out_dir=${output%/*}
work=$(mktemp -d -- "${out_dir}/.ffclip.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
candidate=$work/encoded.mp4

# ---- Encode and verify before publishing ------------------------------------

options=(-hide_banner -loglevel warning -stats -nostdin -y)
if ((start_us)); then options+=(-ss "${start_us}us"); fi
options+=(-i "$input")
if [[ $end ]]; then options+=(-t "${duration_us}us"); fi
options+=(-map 0:V:0 -map_chapters -1 -vf "$filter" -fps_mode:v vfr)
options+=(-c:v libx264 -pix_fmt yuv420p -preset "$preset")
finish=("${audio_options[@]}" -movflags +faststart "$candidate")
printf 'Audio: %s\n' "$audio_label" >&2

if ((limit)); then
  for attempt in 1 2 3; do
    ((rate > 0)) || die 'Too little space. Increase the limit or trim the clip.'
    printf 'Attempt %d: video %s kbit/s, limit %s bytes.\n' \
      "$attempt" "$rate" "$limit" >&2
    pass=(-b:v "${rate}k" -passlogfile "$work/pass")
    printf 'Pass 1/2: analysing video\n' >&2
    ffmpeg "${options[@]}" "${pass[@]}" -pass 1 -an -f null -
    printf 'Pass 2/2: writing MP4\n' >&2
    ffmpeg "${options[@]}" "${pass[@]}" -pass 2 "${finish[@]}"
    bytes=$(stat -c %s -- "$candidate")
    if ((bytes <= limit)); then break; fi
    ((attempt < 3)) || die "Still above $size after three attempts."
    # Subtract the measured excess from the video budget; aim 2% below cap.
    rate=$(awk -v r="$rate" -v b="$bytes" -v cap="$limit" -v t="$duration_us" \
      'BEGIN {printf "%.0f", int(r - (b - cap * 0.98) * 8000 / t)}')
  done
else
  ffmpeg "${options[@]}" -crf "$crf" "${finish[@]}"
  bytes=$(stat -c %s -- "$candidate")
fi

frames=$(ffprobe -v error -select_streams V:0 -show_entries stream=nb_frames \
  -of default=nw=1:nk=1 "$candidate")
[[ $frames =~ ^[1-9][0-9]*$ ]] || die 'No video frames in the selected interval.'
# Stage on the destination filesystem. A concurrent run cannot clobber output.
if ! mv -nT -- "$candidate" "$output" || [[ -e $candidate ]]; then
  die "Could not publish output without overwriting: $output"
fi
size_mb=$(awk -v b="$bytes" 'BEGIN {printf "%.3f", b / 1000000}')
printf 'Saved %s (%s MB, %s bytes%s)\n' "$output" "$size_mb" "$bytes" \
  "${size:+, limit $size}"

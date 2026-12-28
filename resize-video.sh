#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf 'Usage: %s INPUT [TARGET_MB [OUTPUT.mp4]]\n' "${0##*/}"
  printf 'Default: 50 MB, up to 720p, output beside the input.\n'
}

fail() {
  printf 'resize-video: %s\n' "$1" >&2
  exit 1
}

if [[ ${1:-} == -h || ${1:-} == --help ]]; then
  usage
  exit 0
fi

if (( $# < 1 || $# > 3 )); then
  usage >&2
  exit 2
fi

input=$1
target_mb=${2:-50}
[[ $target_mb =~ ^[1-9][0-9]*$ ]] || fail 'Use a positive whole number of MB.'
[[ -f $input && -r $input ]] || fail "Cannot read input: $input"
[[ $input == /* ]] || input="$PWD/$input"

name=${input##*/}
stem=${name%.*}
output=${3:-${input%/*}/${stem:-$name}-${target_mb}MB.mp4}
[[ $output == /* ]] || output="$PWD/$output"
[[ ${output,,} == *.mp4 ]] || fail "Output must end in .mp4: $output"
if [[ -e $output || -L $output ]]; then
  fail "Not overwriting: $output"
fi

metadata=$(ffprobe \
  -v error \
  -select_streams a:0 \
  -show_entries format=duration:stream=codec_name,bit_rate \
  -of default=nw=1 \
  -i "$input")
duration=
codec=
bit_rate=
while IFS='=' read -r key value; do
  case $key in
    duration) duration=$value ;;
    codec_name) codec=$value ;;
    bit_rate) bit_rate=$value ;;
  esac
done <<< "$metadata"
[[ $duration =~ ^[0-9]+([.][0-9]+)?$ ]] || fail 'Input duration is unavailable.'

audio_bps=0
audio_options=(-an)
if [[ $codec == aac && $bit_rate =~ ^[1-9][0-9]*$ ]]; then
  audio_bps=$bit_rate
  audio_options=(
    -map 0:a:0
    -c:a copy
  )
elif [[ -n $codec ]]; then
  audio_bps=128000
  audio_options=(
    -map 0:a:0
    -c:a aac
    -b:a "$audio_bps"
  )
fi

# Reserve 4% for container overhead and bitrate variation.
video_kbps=$(LC_ALL=C awk \
  -v mb="$target_mb" \
  -v seconds="$duration" \
  -v audio_bps="$audio_bps" \
  'BEGIN {
    if (seconds > 0) {
      printf "%d\n", mb * 8000 * 0.96 / seconds - audio_bps / 1000
    }
  }')
[[ $video_kbps =~ ^[1-9][0-9]*$ ]] || fail 'Use a larger size target.'

work=$(mktemp -d -- "${output%/*}/.resize-video.XXXXXX")
cleanup() {
  rm -f -- \
    "$work/result.mp4" \
    "$work/x264-0.log" \
    "$work/x264-0.log.mbtree" \
    "$work/x264-0.log.temp" \
    "$work/x264-0.log.mbtree.temp"
  rmdir -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

scale='scale=w=min(iw\,1280):h=min(ih\,720)'
scale+=':force_original_aspect_ratio=decrease:force_divisible_by=2:flags=lanczos'
options=(
  -hide_banner
  -nostdin
  -n
  -loglevel warning
  -stats
  -i "$input"
  -map 0:V:0
  -vf "$scale"
  -pix_fmt yuv420p
  -c:v libx264
  -preset medium
  -b:v "${video_kbps}k"
  -passlogfile "$work/x264"
)

printf 'Pass 1 of 2 (video target: %s kb/s)\n' "$video_kbps"
ffmpeg "${options[@]}" \
  -pass 1 \
  -an \
  -f null \
  -

printf 'Pass 2 of 2 (writing MP4)\n'
ffmpeg "${options[@]}" \
  -pass 2 \
  "${audio_options[@]}" \
  -movflags +faststart \
  "$work/result.mp4"

bytes=$(stat -c '%s' -- "$work/result.mp4")
if ! mv -nT -- "$work/result.mp4" "$output" || [[ -e $work/result.mp4 ]]; then
  fail "Could not publish output without overwriting: $output"
fi

size_mb=$(LC_ALL=C awk -v bytes="$bytes" 'BEGIN { printf "%.2f", bytes / 1e6 }')
printf 'Saved: %s (%s MB; target %s MB)\n' "$output" "$size_mb" "$target_mb"

# ffclip

Turn a local video into an H.264 MP4 that fits an upload limit. Running
`ffclip recording.mkv` converts the whole file, caps the output at **50 MB**,
and fits the picture within **1280 × 720** without enlarging it. It writes
`recording-50MB.mp4` beside the input and refuses to overwrite an existing file.

## Install on Arch Linux

FFmpeg and ffprobe come in the `ffmpeg` package. If they are missing, install
it with `sudo pacman -S --needed ffmpeg`. The script also uses Bash, awk and
GNU coreutils. To run it directly from your download directory, use
`bash ./ffclip.sh --help`.

To keep the source in your scripts repository and install the `ffclip` command,
run the following from the directory containing the downloaded script.

```bash
install -Dm755 ffclip.sh "$HOME/my_repos/UserScripts/ffclip.sh"
install -Dm755 "$HOME/my_repos/UserScripts/ffclip.sh" "$HOME/.local/bin/ffclip"
"$HOME/.local/bin/ffclip" --help
```

The examples assume `~/.local/bin` is on your `PATH`. After editing the copy in
`UserScripts`, repeat the second `install` command to update the installed copy.

## Common commands

```bash
# Whole file, 50 MB limit, maximum dimensions 1280x720.
ffclip recording.mkv

# Whole file, 25 decimal MB, explicit output path.
ffclip recording.mkv 25 upload.mp4

# From 1 min 10 s to 2 min 40 s on the input timeline: a 90-second excerpt.
ffclip --start 01:10 --end 02:40 --target-size 15MB \
  --height 480 --output excerpt.mp4 recording.mkv

# Keep the original resolution and fit the whole file within 49.5 binary MiB.
ffclip --keep-resolution --target-size 49.5MiB recording.mkv

# Fit an exact slide canvas and favour quality over a particular byte count.
ffclip --resize 1280x720 --crf 20 -o slides.mp4 recording.mkv
```

The shortcut is `ffclip [OPTIONS] INPUT [TARGET_MB [OUTPUT.mp4]]`. A bare
number means decimal megabytes. `50MB` permits 50,000,000 bytes and `50MiB`
permits 52,428,800 bytes. Quote paths containing spaces. For a filename starting
with a dash, give a path such as `./-recording.mkv`.

`--start` and `--end` accept seconds, `MM:SS` or `HH:MM:SS`, with up to six
fractional digits. `--end` is an absolute position in the input. Omit it to
continue to the end of the video. The available video frames and audio samples
determine the precision of the cut.

## Choose the picture dimensions

The examples in the last column assume a 640 × 480 square-pixel input.

| Option | Behaviour | Example output |
| --- | --- | --- |
| `--fit 1280x720` (default) | Shrink only as needed. Preserve proportions without padding. | 640 × 480 |
| `--resize 1280x720` | Fill an exact canvas. Scale proportionally and pad with black where needed. | 960 × 720 picture with 160 px on each side |
| `--height 720` | Scale to the given height. Width follows the display aspect ratio. | 960 × 720 |
| `--keep-resolution` | Keep the input dimensions, rounding odd dimensions down for H.264 output. | 640 × 480 |

Choose one geometry option per command. Use even positive dimensions. Both
`--height` and `--resize` permit enlargement. With the default `--fit`, a
1920 × 1080 source becomes 1280 × 720, and a 1080 × 1920 portrait source fits
within the same box at approximately 406 × 720.

## Audio

The script selects the first video stream, excluding cover art, and the first
audio stream. For a whole file with AAC audio and a reported bitrate, it copies
the compressed audio directly. A timed cut, another audio codec or a missing
bitrate triggers AAC encoding at 128 kbit/s. A silent input stays silent.

Use `--audio-kbps 96` to force AAC encoding at 96 kbit/s, including when the
source already contains AAC. Use `--no-audio` for video only. Extra audio
tracks, subtitles and chapters are omitted.

## How the file-size limit works

Let $B$ be the cap in bytes, $T$ the selected duration in seconds, and $a$ the
budgeted audio rate in kbit/s. The initial video rate in kbit/s is

$$
v = \left\lfloor 0.96\,\frac{8B}{1000T} - a \right\rfloor.
$$

For **25 MB over 120 seconds** with AAC at **128 kbit/s**, the total budget is
$8(25{,}000{,}000)/(1000 \times 120) = 1666.67$ kbit/s. Reserving 4% for
container overhead and bitrate variation leaves 1600 kbit/s. Subtracting the
audio budget leaves **1472 kbit/s for video**.

The first pass analyses the video. The second encodes and writes the MP4. The
script measures that file in bytes. If it exceeds the cap, the script reduces
the video bitrate and retries up to twice. It publishes only a completed file
within the requested limit. Simple footage may finish well below the limit, and
a generous limit can produce a larger file than an already compact input.

If the audio consumes most of the budget, try `--audio-kbps 64`, shorten the
clip, or raise the limit. If the file fits but looks poor, a smaller frame size
such as `--fit 854x480` gives the encoder fewer pixels to represent. For a
quality-based encode, `--crf 23` disables the size limit and uses one pass.
Lower CRF values generally produce higher quality and larger files.

## Check the result

The script prints the final path, decimal MB and exact byte count. To inspect
the dimensions, codecs and duration yourself, run

```bash
ffprobe -v error \
  -show_entries format=duration,size:stream=codec_name,width,height \
  -of json upload.mp4
```

Encoding uses a temporary directory beside the requested output. The destination
folder must already exist and have room for the temporary MP4 and two-pass data.
Paths supplied with `-o` or as the third positional argument are relative to the
current directory unless absolute. Run `ffclip --help` for all options.

For the underlying FFmpeg options, see the
[command-line reference](https://ffmpeg.org/ffmpeg.html) and the
[scale filter reference](https://ffmpeg.org/ffmpeg-filters.html#scale).

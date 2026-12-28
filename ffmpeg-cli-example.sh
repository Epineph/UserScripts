#!/usr/bin/env bash
ffmpeg \
  -nostdin \
  -n \
  -ss 00:07:15 \
	-i Guerrila-Bars-55.mkv \
  -map 0:v:0 \
  -map 0:a:0 \
  -t 00:04:40 \
  -c:v libx264 \
  -c:a aac \
	Guerrila-Bars-55-clip.mp4 \
  -map 0:a:0 \
	-t 00:04:40 \
	-c:a libopus \
  -b:a 128k \
  Guerrila-Bars-55-clip.opus \
	-map 0:a:0 \
  -t 00:04:40 \
  -c:a libmp3lame \
  -q:a 2 \
	Guerrila-Bars-55-clip.mp3

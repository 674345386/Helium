#!/bin/bash
set -eo pipefail
stage/glance "$1" "${2:-4.5}" "${3:-0.75}" "${4:-768}" | ffmpeg -loglevel error -y -f rawvideo -pixel_format rgba -video_size 1280x720 -i - -vf "vflip,scale=${5:-960}:-2" -frames:v 1 -pix_fmt yuvj444p -q:v 2 stage/"$1".jpg

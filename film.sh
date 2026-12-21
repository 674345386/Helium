#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")"
clang++ -std=c++17 -O2 -framework OpenGL film.cpp -o stage/film
i=0
for look in prism silk bloom orbit; do
  i=$((i+1))
  stage/film "$look" | ffmpeg -loglevel error -y -f rawvideo -pixel_format rgba -video_size 960x540 -framerate 30 -i - -vf vflip -c:v libx264 -crf 15 -threads 3 -preset veryfast -pix_fmt yuv420p -an stage/look$i.mp4
  echo "$look done"
done

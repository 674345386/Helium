#!/bin/bash
set -eu
cd "$(dirname "$0")"
for i in 1 2 3 4; do
    ffmpeg -v error -y -i "stage/look$i.mp4" -filter_complex '[0:v]scale=720:406,split=2[a][b];[a]trim=start=0.8,setpts=PTS-STARTPTS[x];[b]trim=start=0:end=0.8,setpts=PTS-STARTPTS[y];[x][y]xfade=transition=fade:duration=0.8:offset=12.4,format=yuv420p[loop]' -map '[loop]' -an -c:v libx264 -crf 18 -threads 3 -preset veryfast -movflags +faststart "stage/Loop$i.mp4"
done

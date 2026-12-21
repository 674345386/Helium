#!/bin/bash
set -eu
cd "$(dirname "$0")"
swift labels.swift
ffmpeg -loglevel error -y -i stage/look1.mp4 -i stage/look2.mp4 -i stage/look3.mp4 -i stage/look4.mp4 -i stage/labels.png -filter_complex '[0:v][1:v][2:v][3:v]xstack=inputs=4:layout=0_0|960_0|0_540|960_540[v];[v][4:v]overlay=format=auto,format=yuv420p[out]' -map '[out]' -an -c:v libx264 -crf 16 -threads 4 -preset veryfast -movflags +faststart stage/Helium-Four.mp4
ffmpeg -loglevel error -y -ss 1.78 -i stage/Helium-Four.mp4 -frames:v 1 -pix_fmt yuvj444p -q:v 2 stage/Helium-Four.jpg

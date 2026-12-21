#!/bin/bash
set -eu
ffmpeg -hide_banner -nostdin -loglevel error -f avfoundation -pixel_format uyvy422 -framerate 30 -video_size 1920x1080 -i "Web Camera:none" -an -vf "select=gte(n\,12)" -frames:v 1 -q:v 2 -update 1 -y "stage/room/$1.jpg"

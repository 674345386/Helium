#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p stage/studio
swiftc -swift-version 5 -target arm64-apple-macosx14.2 controller/StudioMovie.swift studio/SyncCheck.swift -o stage/studio/check
file="stage/studio/sync-$(date +%s).mov"
stage/studio/check "$file"
ffprobe -v error -show_entries stream=codec_name,width,height,channels,duration -of compact "$file"
python3 - "$file" <<'PY'
from subprocess import check_output
from array import array
import sys
def decode(*params):
    return check_output(['ffmpeg','-v','error','-i',sys.argv[1],*params,'-'])
audio=array('f',decode('-ac','1','-ar','48000','-f','f32le'))
video=decode('-vf','scale=1:1','-pix_fmt','gray','-f','rawvideo')
v=next(i for i,p in enumerate(video) if p>100)/30
a=next(i for i in range(0,len(audio)-960,480) if sum(x<0<=y for x,y in zip(audio[i:i+960],audio[i+1:i+961]))>=15)/48000
print("light",v,"tone",a,"difference ms",round(abs(a-v)*1000,2))
assert abs(a-v)<1/30 and abs(v-1)<1/30 and len(audio)>91000 and len(video)>=58
PY

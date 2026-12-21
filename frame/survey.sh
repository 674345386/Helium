#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
: "${HELIUM_DEVICE:?Set HELIUM_DEVICE to the paired projector serial from adb devices}"
function projector() { "${HELIUM_ADB:-adb}" -s "$HELIUM_DEVICE" "$@"; }
mkdir -p stage/room
filters='format=rgb24'
for x in 0.12 0.32 0.74 0.9; do
 for y in 0.12 0.235 0.49 0.75 0.885; do
 filters="$filters,drawbox=x=iw*$x-20:y=ih*$y-20:w=40:h=40:c=black:t=fill,drawbox=x=iw*$x-12:y=ih*$y-12:w=24:h=24:c=white:t=fill"
 done
done
ffmpeg -v error -y -f lavfi -i "color=c=0x333333:size=1920x1080" -vf "$filters" -frames:v 1 stage/room/measure.png
projector shell "dumpsys window windows |grep mCurrentFocus |grep -F local.cppeng.helium"
file="/sdcard/Pictures/Helium-Mapping-$(date +%s).png"
projector shell "test ! -e '$file'"
projector push "$PWD/stage/room/measure.png" "$file"
function restore_projection() {
  if projector shell 'dumpsys window windows|grep mCurrentFocus' |grep -q ImagePlayActivity;then
    projector shell am start -W -n local.cppeng.helium/.Helium
  fi
  projector shell "rm '$file'"
}
trap restore_projection EXIT
projector shell am start -W -a android.intent.action.VIEW -n com.xgimi.gimiplayer/.activity.ImagePlayActivity -d "file://$file" -t image/png
sleep 2
bash frame/grab.sh marks

#!/bin/bash
# Clips whose size is not a multiple of 32, with a white line on the picture's last rows and columns.
set -e
cd ~/fc-dectest
mk() {  # name size pix_fmt profile
  local name=$1 size=$2 pix=$3 w=${2%x*} h=${2#*x}
  ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=$size:rate=60:duration=4" \
    -vf "drawbox=x=0:y=0:w=$w:h=$h:color=white:t=6,format=$pix" -c:v libx265 -preset ultrafast -x265-params log-level=error "$name.hevc" </dev/null
  ffmpeg -nostdin -hide_banner -loglevel error -y -r 60 -i "$name.hevc" -c copy -tag:v hvc1 "$name.mp4" </dev/null
  echo "$name: $(ffprobe -v error -select_streams v:0 -show_entries stream=width,height,coded_width,coded_height,pix_fmt -of csv=p=0 "$name.mp4") $(du -h "$name.mp4" | cut -f1)"
}
mk h8_5400x2700_box 5400x2700 yuv420p
mk h10_5400x2700_box 5400x2700 yuv420p10le
mk h8_3800x2100_box 3800x2100 yuv420p
src="testsrc2=size=1920x1080:rate=60:duration=4"
box="drawbox=x=0:y=0:w=1920:h=1080:color=white:t=6,format=yuv420p"
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "$src" -vf "$box" -c:v libx264 -preset ultrafast a8_1920x1080_box.mp4 </dev/null
ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "$src" -vf "$box" -c:v libx265 -preset ultrafast -x265-params log-level=error -tag:v hvc1 h8_1920x1080_box.mp4 </dev/null

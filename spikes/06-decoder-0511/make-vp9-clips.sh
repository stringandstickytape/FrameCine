#!/bin/bash
# Synthetic VP9 clips for the hardware VP9 test. Run in WSL. Output: ~/fc-dectest/vp9/*.webm
# The "good" clips have hidden alt-ref frames (superframes), as web video has; the "rt" clips have none.
set -u
OUT=~/fc-dectest/vp9
mkdir -p "$OUT"
cd "$OUT" || exit 1

# make NAME SIZE PIX PROFILE SECONDS MODE(good|rt)
make() {
  local name=$1 size=$2 pix=$3 profile=$4 secs=$5 mode=$6
  [ -s "$name.webm" ] && { echo "have $name"; return; }
  local t0=$SECONDS
  local opts
  if [ "$mode" = good ]; then
    opts="-deadline good -cpu-used 5 -auto-alt-ref 1 -lag-in-frames 16"
  else
    opts="-deadline realtime -cpu-used 8"
  fi
  # shellcheck disable=SC2086
  ffmpeg -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=$size:rate=60:duration=$secs" \
    -c:v libvpx-vp9 -pix_fmt "$pix" -profile:v "$profile" $opts -row-mt 1 -threads 24 -tile-columns 4 \
    -b:v 12M -g 60 "$name.webm" || { echo "FAILED $name"; return; }
  echo "made $name ($((SECONDS - t0)) s, $(stat -c %s "$name.webm") bytes)"
}

make v8_1920x1080_good  1920x1080 yuv420p     0 4 good
make v8_3840x2160_good  3840x2160 yuv420p     0 4 good
make v10_3840x2160_good 3840x2160 yuv420p10le 2 4 good
make v8_3840x2160_rt    3840x2160 yuv420p     0 4 rt
make v8_7680x3840_rt    7680x3840 yuv420p     0 3 rt
make v10_7680x3840_rt   7680x3840 yuv420p10le 2 3 rt
ls -l "$OUT"
echo DONE

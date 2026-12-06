#!/bin/bash
# Synthetic 8K clips for the decoder tests of 2026-12-05. Run in WSL. Output: ~/fc-dectest/*.hevc and *.mp4
set -u
OUT=~/fc-dectest
mkdir -p "$OUT"
cd "$OUT" || exit 1

# name size pix_fmt profile x265-params
make() {
  local name=$1 size=$2 pix=$3 profile=$4 params=$5
  [ -s "$name.hevc" ] && { echo "have $name"; return; }
  local t0=$SECONDS
  ffmpeg -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=$size:rate=60:duration=4" \
    -c:v libx265 -preset ultrafast -pix_fmt "$pix" -profile:v "$profile" \
    -x265-params "log-level=error:repeat-headers=1${params:+:$params}" -f hevc "$name.hevc" || { echo "FAILED $name"; return; }
  ffmpeg -hide_banner -loglevel error -y -r 60 -i "$name.hevc" -c copy -tag:v hvc1 "$name.mp4"
  local dpb
  dpb=$(ffmpeg -hide_banner -i "$name.hevc" -c copy -bsf:v trace_headers -frames:v 1 -f null - 2>&1 | grep -m2 -e "sps_max_dec_pic_buffering_minus1\[" -e "sps_max_num_reorder_pics\[" | sed 's/.*] //' | tr -s ' ' | tr '\n' ';')
  echo "made $name ($((SECONDS - t0)) s, $(stat -c %s "$name.hevc") bytes): $dpb"
}

make h10_8192x4096_def  8192x4096 yuv420p10le main10 ""
make h10_8192x4096_ref1 8192x4096 yuv420p10le main10 "bframes=0:ref=1"
make h10_7680x3840_def  7680x3840 yuv420p10le main10 ""
make h10_8192x4032_def  8192x4032 yuv420p10le main10 ""
make h10_3840x2160_def  3840x2160 yuv420p10le main10 ""
make h8_8192x4096_def   8192x4096 yuv420p     main   ""
make h8_8192x4096_dpb6  8192x4096 yuv420p     main   "bframes=4:ref=5"
make h8_3840x2160_def   3840x2160 yuv420p     main   ""
make h10_8192x4096_dpb6 8192x4096 yuv420p10le main10 "bframes=4:ref=5"
make h10_7680x3840_dpb6 7680x3840 yuv420p10le main10 "bframes=4:ref=5"
make h10_5760x2880_def  5760x2880 yuv420p10le main10 ""
make h10_4096x4096_def  4096x4096 yuv420p10le main10 ""
ls -l "$OUT"
echo DONE

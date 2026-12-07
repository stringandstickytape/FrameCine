#!/bin/bash
# Spike 08, the driver alone (budget.c of spike 06, no GPU): what the decoder gives for H.264 that allows field
# pictures, and for H.264 and HEVC with damaged packets.
# usage: bash fu-driver-tests.sh [filter]        (no film playing in the player)
set -u
D=~/fc-dectest; F=$D/fu; R=$D/results
cd "$D" || exit 1
mkdir -p "$R"
filter=${1:-}

run() {
  local clip=$1 size=$2; shift 2
  case "$clip" in *"$filter"*) ;; *) return ;; esac
  local log="$R/fu-$clip.log"
  local before; before=$(dmesg | wc -l)
  timeout -s TERM 90 ./budget-av1 --file "$F/$clip" --size "$size" --capture NV12 --pace 30 --trace 400 "$@" >"$log" 2>&1
  local rc=$?
  printf '%-28s rc %d  ' "$clip" "$rc"
  grep -E "^RESULT" "$log" | sed -E 's/^RESULT +//; s/ declared [0-9x]+ [A-Z0-9]+://' | cut -c1-150 || echo "no result"
  grep -q "^RESULT" "$log" || { echo; tail -3 "$log" | sed 's/^/      /'; }
  # The CAPTURE buffers as they came: runs of good pictures (.) and error buffers (E), keyframes in capitals (K, X).
  grep -E "^ *cap|CAPTURE" "$log" | awk '{ e = /ERROR/; k = / KEY/; printf "%s", e ? (k ? "X" : "E") : (k ? "K" : ".") } END { print "" }' | fold -w 120 | sed 's/^/      /' | head -5
  local k; k=$(dmesg | tail -n +$((before + 1)) | grep -i -c -e iris -e video-codec)
  [ "$k" -gt 0 ] && { echo "      kernel lines: $k"; dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec | cut -c16-170 | sort | uniq -c | head -4 | sed 's/^/      /'; }
  sleep 2
}

run i_1920x1080_mbaff.h264 1920x1080 --h264
run i_1920x1080_mbaff60.h264 1920x1080 --h264
run i_720x576_mbaff.h264 720x576 --h264
run i_1920x1080_fake.h264 1920x1080 --h264
run d_h264_good.h264 1920x1080 --h264
run d_h264_mid.h264 1920x1080 --h264
run d_h264_tail.h264 1920x1080 --h264
run d_hevc_good.hevc 1920x1080
run d_hevc_mid.hevc 1920x1080
run d_hevc_tail.hevc 1920x1080

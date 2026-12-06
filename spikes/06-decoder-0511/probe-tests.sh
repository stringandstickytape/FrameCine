#!/bin/bash
# Part 2: is a 10-bit picture read exactly through the GPU's YCbCr sampler at 8K? (the 2^24-sample question)
# Our q10c-probe decodes the first picture, imports the buffer as the engine does, reads it back and compares it
# with FFmpeg's software decode of the same picture, sample by sample.
# usage: bash probe-tests.sh
set -u
D=~/fc-dectest
R=$D/results
mkdir -p "$R"
cd "$D" || exit 1
chmod +x q10c-probe

# one NAME W H CAPTURE
one() {
  local name=$1 w=$2 h=$3 cap=$4
  local ref="ref-$name.yuv" out="out-$name-$cap" log="$R/probe-$name-$cap.txt"
  if [ ! -s "$ref" ]; then
    ffmpeg -hide_banner -loglevel error -y -i "$name.hevc" -frames:v 1 -f rawvideo -pix_fmt yuv420p10le "$ref" || { echo "no reference for $name"; return; }
  fi
  rm -rf "$out"
  timeout -s TERM 120 ./q10c-probe --decode "$name.hevc" --capture "$cap" --out "$out" --ref "$ref" >"$log" 2>&1
  local rc=$?
  echo "--- $name ${w}x$h as $cap ($((w * h)) luma samples; 2^24 = 16777216): probe rc $rc"
  grep -e "SOURCE_CHANGE" -e "^  CAPTURE " -e "ERROR" -e "failed" -e "ENOMEM" "$log" | cut -c1-200 | head -8 | sed 's/^/    /'
  grep -A2 -e "^RESULT" "$log" | grep -v "^--" | cut -c1-220 | sed 's/^/    /'
  for y in "$out"/*.yuv; do
    [ -f "$y" ] || continue
    echo "    rows, $(basename "$y"):"
    python3 rowdiff.py "$ref" "$y" "$w" "$h" | sed 's/^/      /'
  done
  rm -rf "$out"
  sleep 3
}

one h10_3840x2160_def  3840 2160 Q10C
one h10_3840x2160_def  3840 2160 P010
one h10_7680x3840_def  7680 3840 Q10C
one h10_7680x3840_def  7680 3840 P010
one h10_8192x4032_def  8192 4032 Q10C
one h10_8192x4032_def  8192 4032 P010
one h10_8192x4096_ref1 8192 4096 Q10C
one h10_8192x4096_ref1 8192 4096 P010
rm -f ref-*.yuv
echo DONE

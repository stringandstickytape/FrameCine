#!/bin/bash
# Part 4: the driver alone again. Does declaring a smaller OUTPUT size at the start get the failing 8K streams
# started? (v4l2-ctl does not honour a CAPTURE buffer count here, so buffer budgets need our own client.)
# usage: bash driver-tests2.sh
set -u
D=~/fc-dectest
R=$D/results
cd "$D" || exit 1
DEV=/dev/video-dec0

# run NAME DECLARED_W DECLARED_H CAPTURE BUFFERS
run() {
  local name=$1 w=$2 h=$3 cap=$4 n=$5
  local log="$R/v4l2ctl2-$name-$cap-${w}x$h-$n.txt"
  local before
  before=$(dmesg | wc -l)
  timeout -s TERM 40 v4l2-ctl -d $DEV \
    --set-fmt-video-out=pixelformat=HEVC,width="$w",height="$h" \
    --set-fmt-video=pixelformat="$cap" \
    --stream-out-mmap --stream-mmap="$n" --stream-from="$name.hevc" --stream-count=60 --stream-to=/dev/null >"$log" 2>&1
  local rc=$?
  local verdict
  if grep -q "streamon error" "$log"; then verdict="STREAMON FAILED"
  elif grep -qi "reqbufs.*error\|REQBUFS.*failed\|Cannot allocate" "$log"; then verdict="REQBUFS FAILED"
  elif [ $rc = 124 ]; then verdict="TIMED OUT"
  elif grep -q "EOS EVENT" "$log" && grep -q "<" "$log"; then verdict="starts, picture out"
  elif [ $rc = 0 ]; then verdict="rc 0, no picture seen"
  else verdict="rc $rc"; fi
  printf '%-20s declared %-9s %-5s %2s buffers: %s\n' "$name" "${w}x$h" "$cap" "$n" "$verdict"
  grep -i -m2 "error\|fail" "$log" | cut -c1-140 | sed 's/^/      /'
  dmesg | tail -n +$((before + 1)) | grep -i -e iris | cut -c50-200 | sort | uniq -c | head -4 | sed 's/^/      kernel: /'
  sleep 3
}

echo "== declared start size 4096x2320"
run h10_8192x4096_def  4096 2320 Q10C 4
run h10_8192x4096_def  4096 2320 P010 4
run h8_8192x4096_dpb6  4096 2320 NV12 4
run h8_8192x4096_dpb6  4096 2320 Q08C 4
echo "== sanity"
run h8_3840x2160_def   3840 2160 NV12 4
echo DONE

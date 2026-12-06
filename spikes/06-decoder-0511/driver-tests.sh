#!/bin/bash
# Decoder driver tests on the headset, 2026-12-05. Part 1: the driver alone, through v4l2-ctl.
# usage: bash driver-tests.sh        (clips in ~/fc-dectest)
set -u
D=~/fc-dectest
R=$D/results
mkdir -p "$R"
cd "$D" || exit 1
DEV=/dev/video-dec0

echo "== $(grep -e VERSION_ID -e BUILD_ID /etc/os-release | tr '\n' ' ') kernel $(uname -r)"
echo "== holders of the decoder before the tests:"
for p in /proc/[0-9]*; do for f in "$p"/fd/*; do t=$(readlink "$f" 2>/dev/null); case "$t" in /dev/video2[0-9]) echo "   $(cat "$p"/comm 2>/dev/null) $t";; esac; done; done 2>/dev/null | sort | uniq -c
KLOG=0
if dmesg >/dev/null 2>&1; then KLOG=1; fi
echo "== kernel log readable: $KLOG"

# run NAME W H CAPTURE
run() {
  local name=$1 w=$2 h=$3 cap=$4
  local log="$R/v4l2ctl-$name-$cap.txt"
  local before=0
  [ $KLOG = 1 ] && before=$(dmesg | wc -l)
  local t0
  t0=$(date +%s.%N)
  timeout -s TERM 40 v4l2-ctl -d $DEV \
    --set-fmt-video-out=pixelformat=HEVC,width="$w",height="$h" \
    --set-fmt-video=pixelformat="$cap" \
    --stream-out-mmap --stream-mmap --stream-from="$name.hevc" --stream-count=60 --stream-to=/dev/null >"$log" 2>&1
  local rc=$?
  local t1
  t1=$(date +%s.%N)
  local verdict="?"
  if grep -q "streamon error\|STREAMON.*failed\|VIDIOC_STREAMON.*error" "$log"; then verdict="STREAMON FAILED"
  elif grep -q "VIDIOC_REQBUFS.*failed\|reqbufs.*error" "$log"; then verdict="REQBUFS FAILED"
  elif [ $rc = 124 ]; then verdict="TIMED OUT (40 s)"
  elif [ $rc = 0 ]; then verdict="OK"
  else verdict="rc $rc"; fi
  local fps
  fps=$(grep -o "[0-9.]* fps" "$log" | tail -1)
  printf '%-22s %-5s %-18s %5.1f s  %s\n' "$name" "$cap" "$verdict" "$(awk "BEGIN{print $t1 - $t0}")" "${fps:-}"
  grep -i -m3 "error\|fail\|ENOMEM\|Cannot allocate" "$log" | cut -c1-160 | sed 's/^/      /'
  if [ $KLOG = 1 ]; then
    dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec -e smmu | cut -c1-200 | head -6 | sed 's/^/      kernel: /'
  fi
  sleep 3
}

echo "== Part 1: v4l2-ctl, 60 pictures each"
run h8_3840x2160_def   3840 2160 NV12
run h10_3840x2160_def  3840 2160 Q10C
run h10_3840x2160_def  3840 2160 P010
run h8_8192x4096_def   8192 4096 NV12
run h8_8192x4096_def   8192 4096 Q08C
run h8_8192x4096_dpb6  8192 4096 NV12
run h8_8192x4096_dpb6  8192 4096 Q08C
run h10_7680x3840_def  7680 3840 Q10C
run h10_7680x3840_def  7680 3840 P010
run h10_8192x4032_def  8192 4032 Q10C
run h10_8192x4032_def  8192 4032 P010
run h10_8192x4096_ref1 8192 4096 Q10C
run h10_8192x4096_ref1 8192 4096 P010
run h10_8192x4096_def  8192 4096 Q10C
run h10_8192x4096_def  8192 4096 P010
echo "== sanity after the failures: does a plain 4K stream still decode?"
run h8_3840x2160_def   3840 2160 NV12
echo "== holders of the decoder after the tests:"
for p in /proc/[0-9]*; do for f in "$p"/fd/*; do t=$(readlink "$f" 2>/dev/null); case "$t" in /dev/video2[0-9]) echo "   $(cat "$p"/comm 2>/dev/null) $t";; esac; done; done 2>/dev/null | sort | uniq -c
echo DONE

#!/bin/bash
# Part 5: the CAPTURE buffer budget and the decode speed, with our own client (budget.c).
# usage: bash budget-tests.sh [start|count|speed]...   (default: all three; the player must not be running)
set -u
D=~/fc-dectest
R=$D/results
cd "$D" || exit 1
N=0

# b CLIP SIZE CAPTURE [budget options...]
b() {
  local clip=$1 size=$2 cap=$3
  shift 3
  N=$((N + 1))
  local log="$R/budget-$N.txt" before
  before=$(dmesg | wc -l)
  timeout -s TERM 150 ./budget --file "$clip.hevc" --size "$size" --capture "$cap" "$@" >"$log" 2>&1
  local rc=$?
  printf '%-19s %-22s ' "$clip" "$*"
  grep "^RESULT" "$log" | sed -e 's/^RESULT //' -e 's/ [0-9]*x[0-9]* declared [0-9]*x[0-9]*//' || echo "no result, rc $rc"
  grep -q "^RESULT" "$log" || tail -2 "$log" | sed 's/^/      /'
  dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec | grep -v "Modules linked" | sed 's/^\[[^]]*\] //' | cut -c1-150 | sort | uniq -c | head -3 | sed 's/^/      kernel: /'
  sleep 2
}

SMALL="--declare 4096x2320"
for part in ${@:-start count speed}; do
  case $part in
  start)
    echo "== start: what gets a stream started (hold 0, one pass)"
    b h10_7680x3840_def  7680x3840 P010 --initial 12
    b h10_7680x3840_def  7680x3840 P010 --initial 9
    b h10_7680x3840_def  7680x3840 P010 $SMALL --initial 12
    b h10_7680x3840_def  7680x3840 P010 --initial min --add 5
    b h10_7680x3840_def  7680x3840 Q10C --initial 12
    b h10_8192x4096_def  8192x4096 P010 --initial min
    b h10_8192x4096_def  8192x4096 P010 $SMALL --initial min
    b h10_8192x4096_def  8192x4096 Q10C $SMALL --initial min
    b h10_8192x4096_def  8192x4096 Q10C $SMALL --initial 12
    b h10_8192x4096_ref1 8192x4096 Q10C --initial min
    b h10_8192x4096_ref1 8192x4096 Q10C $SMALL --initial 12
    b h8_8192x4096_dpb6  8192x4096 Q08C --initial min
    b h8_8192x4096_dpb6  8192x4096 Q08C $SMALL --initial min
    b h8_8192x4096_dpb6  8192x4096 Q08C $SMALL --initial 12
    b h8_8192x4096_dpb6  8192x4096 NV12 $SMALL --initial 12
    ;;
  count)
    echo "== count: how many buffers the driver takes (minimum first, then one at a time)"
    b h10_3840x2160_def  3840x2160 P010 --initial min --add 40
    b h10_3840x2160_def  3840x2160 Q10C --initial min --add 40
    b h10_7680x3840_def  7680x3840 P010 $SMALL --initial min --add 24
    b h10_7680x3840_def  7680x3840 P010 $SMALL --initial min --add 24 --add-early
    b h10_7680x3840_def  7680x3840 Q10C $SMALL --initial min --add 24
    b h10_8192x4032_def  8192x4032 P010 $SMALL --initial min --add 24
    b h10_8192x4032_def  8192x4032 Q10C $SMALL --initial min --add 24
    b h10_8192x4096_def  8192x4096 P010 $SMALL --initial min --add 24
    b h10_8192x4096_def  8192x4096 Q10C $SMALL --initial min --add 24
    b h10_8192x4096_def  8192x4096 Q10C $SMALL --initial min --add 24 --add-early
    b h10_8192x4096_ref1 8192x4096 Q10C $SMALL --initial min --add 24
    b h8_8192x4096_def   8192x4096 Q08C $SMALL --initial min --add 40
    b h8_8192x4096_def   8192x4096 NV12 $SMALL --initial min --add 40
    b h8_8192x4096_dpb6  8192x4096 Q08C $SMALL --initial min --add 40
    ;;
  speed)
    echo "== speed: three passes (720 pictures), three pictures held, as fast as the decoder goes"
    b h10_3840x2160_def  3840x2160 P010 --initial min --add 5 --hold 3 --loops 3
    b h10_3840x2160_def  3840x2160 Q10C --initial min --add 5 --hold 3 --loops 3
    b h10_7680x3840_def  7680x3840 P010 $SMALL --initial min --add 5 --hold 3 --loops 3
    b h10_7680x3840_def  7680x3840 Q10C $SMALL --initial min --add 5 --hold 3 --loops 3
    b h10_8192x4096_def  8192x4096 P010 $SMALL --initial min --add 5 --hold 3 --loops 3
    b h10_8192x4096_def  8192x4096 Q10C $SMALL --initial min --add 5 --hold 3 --loops 3
    b h8_8192x4096_def   8192x4096 Q08C $SMALL --initial min --add 5 --hold 3 --loops 3
    b h8_8192x4096_def   8192x4096 NV12 $SMALL --initial min --add 5 --hold 3 --loops 3
    b h8_8192x4096_dpb6  8192x4096 Q08C $SMALL --initial min --add 5 --hold 3 --loops 3
    ;;
  esac
done
echo "== sanity"
b h8_3840x2160_def 3840x2160 NV12
echo DONE

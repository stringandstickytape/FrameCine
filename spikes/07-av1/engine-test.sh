#!/bin/bash
# AV1 through the player's engine on the headset, flat window: does it go to the hardware, do all pictures come out,
# what did the decoder fail on, and a screenshot at frame 200.
# usage: [ENGINE=...] [TAG=...] [RUNS=n] bash engine-test.sh clip...     (clips in ~/fc-dectest/av1, no extension;
#        the player must not be running)
set -u
D=~/fc-dectest; R=$D/results; E=~/devkit-game/FrameCine
ENGINE=${ENGINE:-$E/bin/framecine-engine}; TAG=${TAG:-av1}; RUNS=${RUNS:-1}
if pgrep -x framecine-engin >/dev/null; then echo "the player is running: not testing"; exit 2; fi
for name in "$@"; do
  for run in $(seq 1 "$RUNS"); do
    log="$R/$TAG-$name-$run.log"; png="$R/$TAG-$name.png"; rm -f "$png"
    before=$(dmesg | wc -l)
    ( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" timeout -s TERM 120 "$ENGINE" --path "$E/app" \
        --display-driver x11 --xr-mode off -- --file="$D/av1/$name.mkv" --mode=flat --env=void --no-ui --no-save \
        --quit-after=${FRAMES:-420} --screenshot="$png" --screenshot-frame=200 >"$log" 2>&1 )
    rc=$?
    if [ "$RUNS" = 1 ]; then
      echo "--- $name rc $rc, screenshot $([ -s "$png" ] && echo yes || echo NO), kernel lines $(dmesg | tail -n +$((before + 1)) | grep -i -c -e iris)"
      grep -E "hardware decode|software decode|AV1|CAPTURE generation|the visible picture|drained|fault|HANG|can't|SCRIPT ERROR" "$log" | sed -E 's/, pitch.*visible/ ... visible/; s/, [0-9]+ buffers.*//' | cut -c1-210 | awk '!seen[$0]++' | head -12
    else
      printf '%s run %d: rc %d; %s; %s\n' "$name" "$run" "$rc" "$(grep -o -E "drained: [0-9]+ frames decoded|software decode" "$log" | head -1)" "$(grep -o -E "AV1: [0-9]+ units.*" "$log" | cut -c1-150)"
    fi
    sleep 2
  done
done

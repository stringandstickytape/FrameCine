#!/bin/bash
# Spike 08: the engine's decoder follow-ups on the headset (fu_test.gd), flat window, the player not running.
# usage: [ENGINE=...] [TAG=...] bash fu-engine-tests.sh [test...]     (default: interlaced damaged vp9retry open vp9stop limits)
# A run that does not end is left alone: restart the headset before the decoder is used again.
set -u
D=~/fc-dectest; R=$D/results; E=~/devkit-game/FrameCine
ENGINE=${ENGINE:-$D/engine-fu}; TAG=${TAG:-new}
if pgrep -x framecine-engin >/dev/null; then echo "the player is running: not testing"; exit 2; fi
[ $# -eq 0 ] && set -- interlaced damaged vp9retry open vp9stop limits
for t in "$@"; do
  log="$R/fu-engine-$TAG-$t.log"
  before=$(dmesg | wc -l)
  extra=""; [ "$t" = vp9stop ] && extra="HWVIDEO_VP9_STOP_AT=20"
  # shellcheck disable=SC2086
  ( cd "$E" && exec env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" $extra "$ENGINE" --path "$D/av1proj" \
      --display-driver x11 --xr-mode off --script res://fu_test.gd -- --dir="$D" "$t" >"$log" 2>&1 ) &
  pid=$!
  s=0
  while kill -0 $pid 2>/dev/null; do sleep 1; s=$((s + 1)); if [ $s -ge 240 ]; then
    echo "!! STUCK: pid $pid did not end in 240 s. LEFT ALONE. Restart the headset before the decoder is used again."; break; fi; done
  wait $pid 2>/dev/null; echo "--- $t: rc $?, $s s, kernel lines $(dmesg | tail -n +$((before + 1)) | grep -i -c -e iris -e video-codec)"
  dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec | cut -c16-150 | sort | uniq -c | head -4 | sed 's/^/      /'
  grep -E "^==|PASS|FAIL|RESULT|SCRIPT ERROR|Parse Error" "$log" | cut -c1-420
  grep -E "damaged video|tries the hardware again|off for the rest|can't play this|HANG|decoder fault|waiting .* ms since" "$log" | cut -c1-230 | awk '!seen[$0]++' | head -8 | sed 's/^/      log: /'
  sleep 2
done

#!/bin/bash
# Spike 08: the software decoder's speed on the headset (sw_test.gd), flat window, the player not running.
# usage: [ENGINE=...] [THREADS="4 8"] [BUSY=n] bash fu-sw-tests.sh [filter]
# BUSY=n: n busy loops run beside it, as a stand-in for the player's own threads in the headset view.
set -u
D=~/fc-dectest; F=$D/fu; R=$D/results; E=~/devkit-game/FrameCine
ENGINE=${ENGINE:-$E/bin/framecine-engine}; filter=${1:-sw_}
if pgrep -x framecine-engin >/dev/null; then echo "the player is running: not testing"; exit 2; fi
clips=$(ls "$F"/*"$filter"*.mkv 2>/dev/null | sort -t_ -k2,2 -k3,3n)
busy_pids=""
for i in $(seq 1 "${BUSY:-0}"); do ( while :; do :; done ) & busy_pids="$busy_pids $!"; done
trap '[ -n "$busy_pids" ] && kill $busy_pids 2>/dev/null' EXIT
for threads in ${THREADS:-4}; do
  log="$R/fu-sw-t$threads-b${BUSY:-0}.log"
  echo "== $threads decoder threads, ${BUSY:-0} busy loops beside"
  # shellcheck disable=SC2086
  ( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" HWVIDEO_FORCE_SW=1 timeout -s TERM 900 "$ENGINE" --path "$D/av1proj" \
      --display-driver x11 --xr-mode off --script res://sw_test.gd -- --threads="$threads" $clips >"$log" 2>&1 )
  echo "rc $?"
  grep -E "^(clip|sw_|i_|d_)|cannot|SCRIPT ERROR|Parse Error" "$log" | cut -c1-200
done

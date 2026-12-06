#!/bin/bash
# Is the picture's edge right when the coded size is larger than the picture? Flat window, a screenshot at frame 300.
# The clips have a white line 6 pixels wide on the picture's own edge.
# usage: [ENGINE=...] [TAG=...] bash edge-test.sh clip...        (the player must not be running)
set -u
D=~/fc-dectest; R=$D/results; E=~/devkit-game/FrameCine
ENGINE=${ENGINE:-$E/bin/framecine-engine}; TAG=${TAG:-edge}
if pgrep -x framecine-engin >/dev/null; then echo "the player is running: not testing"; exit 2; fi
for name in "$@"; do
  log="$R/$TAG-$name.log"; png="$R/$TAG-$name.png"; rm -f "$png"
  ( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" timeout -s TERM 120 "$ENGINE" --path "$E/app" \
      --display-driver x11 --xr-mode off -- --file="$D/$name.mp4" --mode=flat --env=void --no-ui --no-save \
      --quit-after=600 --screenshot="$png" --screenshot-frame=300 >"$log" 2>&1 )
  echo "--- $name rc $?, screenshot $([ -s "$png" ] && echo yes || echo NO)"
  grep -E "CAPTURE generation|the visible picture is|ENOMEM|refus|fault" "$log" | sed -E 's/, pitch.*visible/ ... visible/; s/, [0-9]+ buffers.*//' | cut -c1-200 | awk '!seen[$0]++' | head -6
  sleep 3
done

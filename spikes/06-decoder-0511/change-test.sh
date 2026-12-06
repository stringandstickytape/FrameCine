#!/bin/bash
# File changes into the tightest stream (8192x4096 10-bit), many times.
D=~/fc-dectest; R=$D/results; E=~/devkit-game/FrameCine
A="$D/h10_8192x4096_def.mp4"; K="$D/h10_3840x2160_def.mp4"; B="$D/h10_7680x3840_def.mp4"; C="$D/h8_8192x4096_def.mp4"
steps=""
for i in 1 2 3; do
  for f in "$K" "$A" "$B" "$A" "$C" "$A" "$A"; do steps="$steps{\"open\": \"$f\", \"mode\": \"flat\", \"for\": 1.5},"; done
done
echo "{\"name\": \"change\", \"quit\": true, \"loop\": false, \"steps\": [{\"overlay\": true}, $steps {\"wait\": 0.5}]}" >"$D/change-tour.json"
l=$R/new-change-tour.log
( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" timeout -s TERM 240 ~/fc-dectest/engine-new --path "$E/app" \
    --display-driver x11 --xr-mode off -- --tour="$D/change-tour.json" --no-ui --no-save --quit-after=20000 >"$l" 2>&1 )
echo "rc $? opens $(grep -c '^Opened ' $l), generations $(grep -c 'CAPTURE generation' $l), first-try ENOMEM $(grep -c 'ENOMEM at the start' $l), failures $(grep -c 'too little memory' $l), $(grep -o 'Tour: done.*' $l)"
grep -e "ENOMEM at the start" -e "waited" -e "^Opened" -e "CAPTURE generation" $l | sed -e 's/, pitch.*visible [0-9x+]*//' -e 's/ (asked.*//' -e 's/(1\/1 in playlist).*//' | cut -c1-120 | grep -B3 "ENOMEM at the start" | head -40
echo "waits: $(grep -o 'waited [0-9]* ms' $l | tr '\n' ' ')"

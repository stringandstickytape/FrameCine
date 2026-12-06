#!/bin/bash
# The new engine: summary of the full run, then seeks and file changes on the 8K clips.
D=~/fc-dectest; R=$D/results; E=~/devkit-game/FrameCine
cd $R
echo "== summary of the run with the new engine"
for l in new-*.log; do
  printf '%-34s %s\n' "${l%.log}" "$(grep -o 'CAPTURE generation 1: [A-Z0-9]* [0-9x]*.*, [0-9]* buffers' $l | sed -e 's/CAPTURE generation 1: //' -e 's/, pitch.*visible [0-9x+]*//' | head -1) | errors: $(grep -c '^ERROR' $l) $(grep -m1 -o 'too little memory[^.]*\|No Q10C import worked' $l)"
done
cat >"$D/seek-tour.json" <<EOT
{
  "name": "seek8k", "quit": true, "loop": false,
  "steps": [
    {"overlay": true},
    {"open": "$D/h10_8192x4096_def.mp4", "mode": "flat", "for": 2.5},
    {"seek": 1.0}, {"wait": 1.5}, {"seek": 0.2}, {"wait": 1.5}, {"seek": 3.0}, {"wait": 2.0},
    {"seek": 0.5}, {"play": true}, {"wait": 2},
    {"pause": true}, {"wait": 7}, {"play": true}, {"wait": 1.5},
    {"open": "$D/h10_7680x3840_def.mp4", "mode": "flat", "for": 2.5},
    {"seek": 2.0}, {"wait": 1.5},
    {"open": "$D/h8_8192x4096_dpb6.mp4", "mode": "flat", "for": 2.5},
    {"seek": 1.0}, {"wait": 1.5},
    {"open": "$D/h10_3840x2160_def.mp4", "mode": "flat", "for": 2},
    {"open": "$D/h10_8192x4096_def.mp4", "mode": "flat"},
    {"print": "TOUR played the last file to its end"},
    {"wait": 1}
  ]
}
EOT
echo "== seeks, a 7 s pause and file changes, new engine"
before=$(dmesg | wc -l)
( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" timeout -s TERM 150 ~/fc-dectest/engine-new --path "$E/app" \
    --display-driver x11 --xr-mode off -- --tour="$D/seek-tour.json" --no-ui --no-save --quit-after=12000 >"$R/new-seek-tour.log" 2>&1 )
echo "rc $?"
l=$R/new-seek-tour.log
echo "generations $(grep -c 'CAPTURE generation' $l), restarts $(grep -c 'session restart' $l), hangs $(grep -c HANG $l), errors $(grep -c '^ERROR' $l), software $(grep -c 'switching to software' $l), tour: $(grep -o 'Tour: done.*' $l)"
grep -e "^ERROR" -e HANG -e "WARNING: Tour" -e "has room for" -e "seek (serial" -e "end of the stream" -e "TOUR" $l | grep -v 'key "look"' | cut -c1-200 | awk '!s[$0]++' | head -30
echo "kernel:"; dmesg | tail -n +$((before + 1)) | grep -i -e iris | grep -v Modules | sed 's/^\[[^]]*\] //' | cut -c1-140 | sort | uniq -c | head -6

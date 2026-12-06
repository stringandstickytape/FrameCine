#!/bin/bash
# The VP9 fault notice with the real engine: a 4K VP9 clip damaged after its first second, then other films.
# Runs a COPY of the installed app's scripts (the install is not changed). A run that does not end is left alone.
set -u
D=~/fc-dectest
E=~/devkit-game/FrameCine
T=$D/app-test
R=$D/results
if pgrep -x framecine-engin >/dev/null; then echo "the player is running: not testing"; exit 2; fi
if [ "${1:-}" = setup ]; then
  rm -rf "$T"; mkdir -p "$T"
  for x in "$E"/app/* "$E"/app/.[a-z]*; do
    n=$(basename "$x")
    case "$n" in scripts|ui|locale) cp -r "$x" "$T/$n" ;; *) ln -s "$x" "$T/$n" ;; esac
  done
  cp -r "$D"/new-app/scripts/. "$T/scripts/"; cp -r "$D"/new-app/ui/. "$T/ui/"; cp -r "$D"/new-app/locale/. "$T/locale/"
  ls -la "$T" | cut -c1-110 | head -30
  diff -rq "$E/app/scripts" "$T/scripts"; diff -rq "$E/app/ui" "$T/ui"; diff -rq "$E/app/locale" "$T/locale"
  exit 0
fi
cat >"$D/fault-tour.json" <<JSON
{
  "name": "fault", "quit": true, "loop": false,
  "steps": [
    {"overlay": true},
    {"open": "$D/vp9/v8_3840x2160_bad.webm", "mode": "flat"},
    {"wait": 14},
    {"print": "TOUR after the damaged file"},
    {"open": "$D/vp9/v8_1920x1080_good.webm", "mode": "flat", "for": 3},
    {"print": "TOUR after 1080p VP9"},
    {"open": "$D/vp9/v8_3840x2160_good.webm", "mode": "flat", "for": 3},
    {"print": "TOUR after 4K VP9"},
    {"open": "$D/h10_3840x2160_def.mp4", "mode": "flat", "for": 3},
    {"print": "TOUR after 4K HEVC"},
    {"wait": 1}
  ]
}
JSON
log="$R/fault-${1:-run}.log"; png="$R/fault-${1:-run}.png"; rm -f "$png"
before=$(dmesg | wc -l)
( cd "$E" && exec env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" "$E/bin/framecine-engine" --path "$T" \
    --display-driver x11 --xr-mode off -- --tour="$D/fault-tour.json" --no-save --quit-after=9000 \
    --screenshot="$png" --screenshot-frame=${SHOT_FRAME:-900} >"$log" 2>&1 ) &
pid=$!
t=0
while kill -0 $pid 2>/dev/null; do sleep 1; t=$((t + 1)); if [ $t -ge 150 ]; then
  echo "!! STUCK: pid $pid did not end in 150 s. LEFT ALONE. Restart the headset before the decoder is used again."
  dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec | cut -c1-200 | tail -8; break; fi; done
wait $pid 2>/dev/null; echo "rc $?  $t s  screenshot $([ -s "$png" ] && echo yes || echo NO)"
echo "kernel lines: $(dmesg | tail -n +$((before + 1)) | grep -i -c -e iris -e video-codec -e Oops)"
dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec -e Oops | cut -c16-190 | sort | uniq -c | head -6
grep -E "HW video|Decoder recovery|hardware VP9 is off|TOUR|Tour: TOUR|ERROR_RUN|error buffers|HANG|oftware|too large|SCRIPT ERROR|Parse Error|CAPTURE generation|decoder fault|failed" "$log" \
  | grep -v -e 'never freed' -e 'leaked at exit' -e 'still in use at exit' | cut -c1-260 | awk '!seen[$0]++' | head -40

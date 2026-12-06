#!/bin/bash
# Hardware VP9 on the newer driver: does a second, third, twentieth session crash the firmware (SteamOS#2865)?
# Part A: the issue's own repro, FFmpeg's vp9_v4l2m2m, session after session.
# Part B: our player: VP9 files one after another in one run, with seeks and a replay after the end; several runs.
# A session that does not end is LEFT ALONE (killing a process stuck in the decoder crashed the earlier kernel):
# the script says so and stops. Reboot the headset then.
# usage: [ENGINE=/path/to/another/engine] [TAG=name] bash vp9-tests.sh [a|b|ab]     (the player must not be running)
set -u
D=~/fc-dectest
V=$D/vp9
R=$D/results
E=~/devkit-game/FrameCine
ENGINE=${ENGINE:-$E/bin/framecine-engine}
TAG=${TAG:-vp9-app}
mkdir -p "$R"
WHAT=${1:-ab}
N=0
FAULTS=0

kernel_new() { dmesg | tail -n +$(($1 + 1)) | grep -i -e iris -e video-codec -e "Unable to handle" -e Oops -e smmu; }

# wait_for PID SECONDS: 0 when it ended, 1 when it is still there (left alone)
wait_for() {
  local pid=$1 limit=$2 t=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 1
    t=$((t + 1))
    [ $t -ge "$limit" ] && return 1
  done
  return 0
}

stuck() {
  echo "!! STUCK: $1 (pid $2) did not end in $3 s. It is left alone. Kernel log since its start:"
  kernel_new "$4" | cut -c1-200 | tail -12 | sed 's/^/      /'
  echo "!! Stopping the test here. Reboot the headset before anything else uses the decoder."
  exit 3
}

# ff CODEC FILE
ff() {
  local codec=$1 file=$2
  N=$((N + 1))
  local log="$R/vp9-ff-$N.txt" before t0
  before=$(dmesg | wc -l)
  t0=$(date +%s.%N)
  ffmpeg -nostdin -hide_banner -loglevel error -stats -c:v "$codec" -i "$file" -f null - </dev/null >"$log" 2>&1 &
  local pid=$!
  wait_for $pid 60 || stuck "ffmpeg $codec $(basename "$file")" $pid 60 "$before"
  wait $pid
  local rc=$?
  local frames kern
  frames=$(tr '\r' '\n' <"$log" | grep -o "frame= *[0-9]*" | tail -1 | tr -dc 0-9)
  kern=$(kernel_new "$before" | wc -l)
  [ "$kern" -gt 0 ] && FAULTS=$((FAULTS + 1))
  printf '%2d %-13s %-24s rc %-3s frames %-4s %5.1f s  kernel lines %s\n' "$N" "$codec" "$(basename "$file")" "$rc" "${frames:-?}" \
    "$(awk "BEGIN{print $(date +%s.%N) - $t0}")" "$kern"
  [ "$kern" -gt 0 ] && kernel_new "$before" | cut -c16-190 | sort | uniq -c | head -5 | sed 's/^/      kernel: /'
  grep -v "^frame=" "$log" | tr '\r' '\n' | grep -v "^frame=" | grep . | head -3 | cut -c1-170 | sed 's/^/      /'
  sleep 2
}

echo "== $(grep -e VERSION_ID /etc/os-release) kernel $(uname -r), up $(cut -d. -f1 /proc/uptime) s"

if [ "$WHAT" != b ]; then
  echo "== Part A: FFmpeg's wrapper, 22 sessions"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_1920x1080_good.webm"
  ff vp9_v4l2m2m  "$V/v10_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v10_3840x2160_good.webm"
  ff hevc_v4l2m2m "$D/h8_3840x2160_def.mp4"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_rt.webm"
  ff vp9_v4l2m2m  "$V/v8_7680x3840_rt.webm"
  ff vp9_v4l2m2m  "$V/v8_7680x3840_rt.webm"
  ff vp9_v4l2m2m  "$V/v10_7680x3840_rt.webm"
  ff vp9_v4l2m2m  "$V/v8_1920x1080_good.webm"
  ff vp9_v4l2m2m  "$V/v8_1920x1080_good.webm"
  ff vp9_v4l2m2m  "$V/v10_3840x2160_good.webm"
  ff hevc_v4l2m2m "$D/h10_3840x2160_def.mp4"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_rt.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v10_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_7680x3840_rt.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  ff vp9_v4l2m2m  "$V/v8_3840x2160_good.webm"
  echo "== Part A done: $FAULTS session(s) with kernel lines"
fi

if [ "$WHAT" != a ]; then
  cat >"$D/vp9-tour.json" <<EOF
{
  "name": "vp9",
  "quit": true,
  "loop": false,
  "steps": [
    {"overlay": true},
    {"open": "$V/v8_3840x2160_good.webm", "mode": "flat", "for": 2.5},
    {"seek": 1.0}, {"wait": 1.2}, {"seek": 0.2}, {"wait": 1.2}, {"seek": 3.0}, {"wait": 2.5},
    {"print": "TOUR past the end of the first file"},
    {"seek": 0.5}, {"play": true}, {"wait": 2},
    {"open": "$V/v10_3840x2160_good.webm", "mode": "flat", "for": 2.5},
    {"seek": 2.0}, {"wait": 1.2}, {"seek": 0.0}, {"wait": 1.2},
    {"open": "$V/v8_1920x1080_good.webm", "mode": "flat", "for": 2},
    {"open": "$V/v8_7680x3840_rt.webm", "mode": "flat", "for": 2.5},
    {"seek": 1.0}, {"wait": 1.5},
    {"open": "$D/h8_3840x2160_def.mp4", "mode": "flat", "for": 2},
    {"open": "$V/v8_3840x2160_rt.webm", "mode": "flat", "for": 2},
    {"open": "$V/v10_7680x3840_rt.webm", "mode": "flat", "for": 2.5},
    {"open": "$V/v8_3840x2160_good.webm", "mode": "flat"},
    {"print": "TOUR played the last file to its end"},
    {"wait": 1}
  ]
}
EOF
  KEEP='CAPTURE generation|imported .* decoder buffers|oftware|switching|ERROR|ENOMEM|EINVAL|EBUSY|EIO|HANG|hang|fault|P010 layout|Q10C through|refus|not supported|too (big|large|much)|stall|VP9|TOUR|Tour|tour'
  for run in 1 2 3 4; do
    log="$R/$TAG-$run.log"
    before=$(dmesg | wc -l)
    t0=$SECONDS
    ( cd "$E" && exec env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" "$ENGINE" --path "$E/app" \
        --display-driver x11 --xr-mode off -- --tour="$D/vp9-tour.json" --no-ui --no-save --quit-after=6000 >"$log" 2>&1 ) &
    pid=$!
    wait_for $pid 150 || stuck "the player, run $run" $pid 150 "$before"
    wait $pid
    rc=$?
    kern=$(kernel_new "$before" | wc -l)
    echo "--- player run $run: rc $rc, $((SECONDS - t0)) s, kernel lines $kern, hardware sessions set up $(grep -c "CAPTURE generation" "$log")"
    [ "$kern" -gt 0 ] && kernel_new "$before" | cut -c16-190 | sort | uniq -c | head -6 | sed 's/^/      kernel: /'
    grep -E "$KEEP" "$log" | grep -v -e 'never freed' -e 'leaked at exit' -e 'still in use at exit' -e 'Pages in use' -e 'Candidates:' -e '^Video format' -e 'HWVideoSource: /home' \
      | cut -c1-230 | awk '!seen[$0]++' | head -60 | sed 's/^/    /'
    sleep 4
  done
fi
echo DONE

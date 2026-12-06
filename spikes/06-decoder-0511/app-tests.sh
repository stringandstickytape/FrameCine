#!/bin/bash
# Part 3: the installed player (its own engine and V4L2 client) on the same clips. Flat window, no XR, no settings
# read or written; 600 frames each, a screenshot at frame 300.
# usage: [ENGINE=/path/to/another/engine] [TAG=new] bash app-tests.sh [name-filter]
# ENGINE runs another engine binary on the installed app's files; TAG goes into the result file names.
set -u
D=~/fc-dectest
R=$D/results
E=~/devkit-game/FrameCine
mkdir -p "$R"
FILTER=${1:-}
ENGINE=${ENGINE:-$E/bin/framecine-engine}
TAG=${TAG:-app}
KEEP='CAPTURE (formats|generation)|declared to the decoder|has room for|too little memory|imported .* decoder buffers|oftware|switching|ERROR|ENOMEM|EINVAL|EBUSY|HANG|hang|fault|P010|Q10C|refus|not supported|too (big|large|much)|REQBUFS|STREAMON|decode path|stall|test pattern|couldn'

# app NAME LABEL [VAR=value ...]
app() {
  local name=$1 label=$2
  shift 2
  case "$name-$label" in *"$FILTER"*) ;; *) return ;; esac
  local log="$R/$TAG-$name-$label.log" png="$R/$TAG-$name-$label.png" file="$D/$name.mp4"
  [ -e "$file" ] || file="$D/vp9/$name.webm"
  rm -f "$png"
  ( cd "$E" && env DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/"$(id -u)" "$@" timeout -s TERM 120 "$ENGINE" --path "$E/app" \
      --display-driver x11 --xr-mode off -- --file="$file" --mode=flat --env=void --no-ui --overlay --no-save \
      --quit-after=600 --screenshot="$png" --screenshot-frame=300 >"$log" 2>&1 )
  local rc=$?
  echo "--- $name [$label] rc $rc, screenshot $([ -s "$png" ] && echo yes || echo NO), log $(wc -l <"$log") lines"
  grep -E "$KEEP" "$log" | grep -v -e 'never freed' -e 'leaked at exit' -e 'still in use at exit' -e 'Pages in use' -e 'key "look"' -e 'HWVideoSource: /home' -e '^Video format' -e 'Candidates:' | cut -c1-420 | awk '!seen[$0]++' | head -24 | sed 's/^/    /'
  sleep 4
}

app h8_3840x2160_def   plain
app h10_3840x2160_def  p010
app h10_3840x2160_def  q10c HWVIDEO_P010=0
app h8_8192x4096_def   plain
app h8_8192x4096_dpb6  plain
app h10_7680x3840_def  p010
app h10_7680x3840_def  q10c HWVIDEO_P010=0
app h10_8192x4032_def  p010
app h10_8192x4032_def  q10c HWVIDEO_P010=0
app h10_8192x4096_ref1 p010
app h10_8192x4096_ref1 q10c HWVIDEO_P010=0
app h10_8192x4096_def  p010
app h10_8192x4096_def  q10c HWVIDEO_P010=0
app h10_5760x2880_def  p010
app h10_4096x4096_def  p010
app h10_7680x3840_dpb6 p010
app h10_8192x4096_dpb6 p010
app v8_7680x3840_rt    vp9
app v10_7680x3840_rt   vp9
echo DONE

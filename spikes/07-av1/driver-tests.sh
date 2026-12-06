#!/bin/bash
# AV1 through the headset's hardware decoder, the driver alone: our decode-only client (spikes/06-decoder-0511/budget.c,
# --av1) feeds the temporal units of an IVF file. One line per run: does it start, how many pictures, how fast, the
# visible picture the driver reports, and what the kernel logged.
# usage: bash driver-tests.sh [filter]        (no film playing in the player)
set -u
D=~/fc-dectest; A=$D/av1; R=$D/results
mkdir -p "$R"; cd "$D" || exit 1
chmod +x budget-av1
FILTER=${1:-}
# t CLIP SIZE CAPTURE [budget options...]
t() {
  local clip=$1 size=$2 cap=$3
  shift 3
  local label="$clip $cap $*"
  case "$label" in *"$FILTER"*) ;; *) return ;; esac
  local log="$R/av1-drv-$clip-$cap$(echo "$*" | tr -c 'A-Za-z0-9\n' '-').txt" before
  before=$(dmesg | wc -l)
  timeout -s TERM 90 ./budget-av1 --av1 --file "$A/$clip.ivf" --size "$size" --capture "$cap" "$@" >"$log" 2>&1
  local rc=$?
  printf '%-22s %-5s %-22s rc %-3s ' "$clip" "$cap" "$*" "$rc"
  grep -E "^RESULT" "$log" | sed -E 's/^RESULT +//; s/ declared [0-9x]+ [A-Z0-9]+://' | cut -c1-150
  grep -E "source change|SELECTION COMPOSE \(mplane" "$log" | sed 's/^ */      /' | cut -c1-150 | head -3
  grep -E "ERROR|failed|refus" "$log" | head -3 | cut -c1-160 | sed 's/^/      /'
  dmesg | tail -n +$((before + 1)) | grep -i -e iris -e video-codec -e Oops | cut -c16-170 | sort | uniq -c | head -4 | sed 's/^/      kernel: /'
  sleep 2
}
echo "== $(grep VERSION_ID /etc/os-release), kernel $(uname -r), up $(cut -d. -f1 /proc/uptime) s"
t av8_1920x1080        1920x1080 NV12
t av8_1920x1080        1920x1080 Q08C
t av10_1920x1080       1920x1080 P010
t av10_1920x1080       1920x1080 Q10C
t av8_1916x1076        1916x1076 Q08C
t av8_1920x1080_grain  1920x1080 Q08C
t av8_1920x1080_aom    1920x1080 Q08C
t av8_3840x2160        3840x2160 Q08C
t av10_3840x2160       3840x2160 P010
t av8_7680x3840        7680x3840 Q08C --declare 4096x2320 --initial min --add 5
t av10_7680x3840       7680x3840 P010 --declare 4096x2320 --initial min --add 5
t av8_1920x1080        1920x1080 Q08C --loops 3
echo DONE

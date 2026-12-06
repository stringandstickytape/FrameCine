#!/bin/bash
# AV1 test clips for the headset's hardware decoder (run in WSL; FFmpeg with libsvtav1 and libaom).
# Each clip twice: .ivf (temporal units with their temporal delimiters, for the decode-only client) and .mkv (as a
# film has it: no temporal delimiters, the sequence header also in the track's private data).
# Synthetic, 4 s at 60 fps, a white line on the picture's own edge.
set -u
D=~/fc-dectest/av1
mkdir -p "$D" && cd "$D" || exit 1

# mk NAME SIZE PIX_FMT ENCODER [encoder options...]
mk() {
  local name=$1 size=$2 pix=$3 enc=$4
  shift 4
  local w=${size%x*} h=${size#*x}
  if [ ! -s "$name.ivf" ]; then
    ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=$size:rate=60:duration=4" \
      -vf "drawbox=x=0:y=0:w=$w:h=$h:color=white:t=6,format=$pix" -c:v "$enc" "$@" -f ivf "$name.ivf" </dev/null || { echo "$name: FAILED to encode"; rm -f "$name.ivf"; return; }
  fi
  ffmpeg -nostdin -hide_banner -loglevel error -y -i "$name.ivf" -c copy "$name.mkv" </dev/null
  echo "$name: $(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,profile,width,height,pix_fmt,level -of csv=p=0 "$name.mkv"), $(ffprobe -v error -count_packets -select_streams v:0 -show_entries stream=nb_read_packets -of csv=p=0 "$name.ivf") packets, $(du -h "$name.ivf" | cut -f1)"
}

S="-preset 10 -crf 35 -svtav1-params lp=8"
mk av8_1920x1080   1920x1080 yuv420p     libsvtav1 $S
mk av10_1920x1080  1920x1080 yuv420p10le libsvtav1 $S
mk av8_3840x2160   3840x2160 yuv420p     libsvtav1 $S
mk av10_3840x2160  3840x2160 yuv420p10le libsvtav1 $S
mk av8_1916x1076   1916x1076 yuv420p     libsvtav1 $S
mk av8_1920x1080_grain 1920x1080 yuv420p libsvtav1 -preset 10 -crf 35 -svtav1-params lp=8:film-grain=12
# libaom's good quality: alternate reference frames that are never shown, and frames shown again later.
mk av8_1920x1080_aom 1920x1080 yuv420p libaom-av1 -cpu-used 8 -crf 35 -b:v 0 -row-mt 1 -lag-in-frames 19
mk av10_7680x3840  7680x3840 yuv420p10le libsvtav1 -preset 12 -crf 40 -svtav1-params lp=8
mk av8_7680x3840   7680x3840 yuv420p     libsvtav1 -preset 12 -crf 40 -svtav1-params lp=8
# For the seek test (av1_test.gd): 12 s at 30 fps with a keyframe every second, and an HEVC clip to compare with.
for d in "8 yuv420p" "10 yuv420p10le"; do
  set -- $d
  [ -s "av$1_3840x2160_seek.mkv" ] || ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=3840x2160:rate=30:duration=12"     -vf "format=$2" -c:v libsvtav1 -preset 10 -crf 35 -g 30 -svtav1-params lp=8 "av$1_3840x2160_seek.mkv" </dev/null
done
[ -s h8_3840x2160_seek.mkv ] || ffmpeg -nostdin -hide_banner -loglevel error -y -f lavfi -i "testsrc2=size=3840x2160:rate=30:duration=12"   -vf format=yuv420p -c:v libx265 -preset ultrafast -x265-params keyint=30:min-keyint=30:log-level=error h8_3840x2160_seek.mkv </dev/null
ls -la "$D" | wc -l

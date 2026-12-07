#!/bin/bash
# Synthetic clips for spike 08. Run in WSL. Output: ~/fc-dectest/fu/
#   i_*    H.264 that allows field pictures (frame_mbs_only_flag 0; x264 codes it as MBAFF), with real interlaced motion
#   d_*    1080p H.264 and HEVC with damaged packets (.h264/.hevc and .ts): "mid" from the 61st to the 151st, "tail"
#          from the 62nd to the end
#   sw_*   larger streams of the kinds that go to the software decoder (H.264 High 10, HEVC 4:2:2, VP9, plain H.264)
set -u
OUT=~/fc-dectest/fu
mkdir -p "$OUT"
cd "$OUT" || exit 1
FF="ffmpeg -hide_banner -loglevel error -y"

have() { [ -s "$1" ] && echo "have $1"; }
done_() { echo "made $1 ($(stat -c %s "$1") bytes)"; }

# Interlaced: a field every 1/50 s (or 1/60 s) woven into frames, top field first.
interlaced() {
  local name=$1 size=$2 fields=$3
  have "$name.mkv" && return
  $FF -f lavfi -i "testsrc2=size=$size:rate=$fields:duration=6" -vf "interlace=scan=tff,format=yuv420p" \
    -c:v libx264 -preset fast -flags +ilme+ildct -x264opts tff=1 -b:v 8M -g 25 -bf 2 "$name.mkv" || { echo "FAILED $name"; return; }
  $FF -i "$name.mkv" -c copy -bsf:v h264_mp4toannexb -f h264 "$name.h264"
  done_ "$name.mkv"
}
interlaced i_1920x1080_mbaff 1920x1080 50
interlaced i_720x576_mbaff 720x576 50
interlaced i_1920x1080_mbaff60 1920x1080 60000/1001
# Progressive pictures in a stream that allows field pictures ("fake interlaced", as 25p and 30p on a Blu-ray).
have i_1920x1080_fake.mkv || {
  $FF -f lavfi -i "testsrc2=size=1920x1080:rate=25:duration=6" -pix_fmt yuv420p -c:v libx264 -preset fast     -x264opts fake-interlaced=1 -b:v 8M -g 25 -bf 2 i_1920x1080_fake.mkv
  $FF -i i_1920x1080_fake.mkv -c copy -bsf:v h264_mp4toannexb -f h264 i_1920x1080_fake.h264
  done_ i_1920x1080_fake.mkv
}

# A clean 1080p clip of each codec (10 s at 30 fps, a keyframe every second), then the damaged copies.
clean() {
  local name=$1 enc=$2 ext=$3
  have "$name.mp4" && return
  # shellcheck disable=SC2086
  $FF -f lavfi -i "testsrc2=size=1920x1080:rate=30:duration=10" -pix_fmt yuv420p $enc -g 30 -bf 2 "$name.mp4" || { echo "FAILED $name"; return; }
  $FF -i "$name.mp4" -c copy -f "$ext" "$name.$ext"
  done_ "$name.mp4"
}
clean d_h264_good "-c:v libx264 -preset fast -b:v 8M" h264
clean d_hevc_good "-c:v libx265 -preset fast -b:v 6M -x265-params log-level=error" hevc
# The damage goes into the Annex-B bytes (in an MP4 it would break the NAL lengths, and the demuxer would drop the
# packets): a raw stream for the driver test, MPEG-TS for the player.
damaged() {
  local codec=$1 to=$2 expr=$3
  have "$to.ts" && return
  $FF -i "d_${codec}_good.mp4" -c copy -bsf:v "${codec}_mp4toannexb,noise=amount='$expr'" -f "$codec" "$to.$codec" || { echo "FAILED $to"; return; }
  $FF -i "d_${codec}_good.mp4" -c copy -bsf:v "${codec}_mp4toannexb,noise=amount='$expr'" -f mpegts "$to.ts" || { echo "FAILED $to.ts"; return; }
  done_ "$to.ts"
}
for c in h264 hevc; do
  damaged $c d_${c}_mid "if(between(n,60,150),30,0)"
  damaged $c d_${c}_tail "if(gt(n,60),30,0)"
done

# Software decode: 8 s each, moving detail (the test picture with noise over it) at a bit rate a real file has.
sw() {
  local name=$1 size=$2 fps=$3 pix=$4 rate=$5; shift 5
  have "$name.mkv" && return
  local t0=$SECONDS
  # shellcheck disable=SC2068
  $FF -f lavfi -i "testsrc2=size=$size:rate=$fps:duration=8" -vf "noise=alls=8:allf=t,format=$pix" $@ -b:v "$rate" \
    -maxrate "$rate" -bufsize "$rate" -g $((fps * 2)) "$name.mkv" || { echo "FAILED $name"; return; }
  echo "made $name.mkv ($((SECONDS - t0)) s, $(stat -c %s "$name.mkv") bytes)"
}
X264="-c:v libx264 -preset fast -bf 3 -refs 4"   # sw() caps the rate: x264 alone goes to four times it on this picture
X265="-c:v libx265 -preset fast -x265-params log-level=error"
VP9="-c:v libvpx-vp9 -deadline good -cpu-used 5 -row-mt 1 -threads 24 -tile-columns 4"
for f in 30 60; do
  sw sw_h264_1920x1080_$f      1920x1080 $f yuv420p     $((6 * f / 30 + 4))M  $X264
  sw sw_h264_2560x1440_$f      2560x1440 $f yuv420p     $((10 * f / 30 + 6))M $X264
  sw sw_h264_3840x2160_$f      3840x2160 $f yuv420p     $((20 * f / 30 + 15))M $X264
  sw sw_h264hi10_1920x1080_$f  1920x1080 $f yuv420p10le $((6 * f / 30 + 4))M  $X264
  sw sw_h264hi10_2560x1440_$f  2560x1440 $f yuv420p10le $((10 * f / 30 + 6))M $X264
  sw sw_h264hi10_3840x2160_$f  3840x2160 $f yuv420p10le $((20 * f / 30 + 15))M $X264
  sw sw_hevc422_1920x1080_$f   1920x1080 $f yuv422p10le $((5 * f / 30 + 3))M  $X265
  sw sw_hevc422_2560x1440_$f   2560x1440 $f yuv422p10le $((8 * f / 30 + 4))M  $X265
  sw sw_hevc422_3840x2160_$f   3840x2160 $f yuv422p10le $((15 * f / 30 + 10))M $X265
  sw sw_hevc_3840x2160_$f      3840x2160 $f yuv420p     $((15 * f / 30 + 10))M $X265
  sw sw_vp9_2560x1440_$f       2560x1440 $f yuv420p     $((6 * f / 30 + 3))M  $VP9
  sw sw_vp9_3840x2160_$f       3840x2160 $f yuv420p     $((10 * f / 30 + 8))M $VP9
done
ls -l "$OUT"
echo DONE

#!/bin/bash
# The same decode many times over: how many runs lost a picture, how many had a picture the decoder failed on, and how
# often the units went in again (--refeed). The build of spikes/06-decoder-0511/budget.c is ~/fc-dectest/budget-av1.
# usage: bash repeat.sh RUNS LABEL budget-options...      (nothing playing in the player)
#   bash repeat.sh 120 flat   --av1 --file av1/av8_1920x1080.ivf --size 1920x1080 --capture Q08C
#   bash repeat.sh 200 refeed --av1 --file av1/av8_1920x1080.ivf --size 1920x1080 --capture Q08C --refeed
cd ~/fc-dectest || exit 1
runs=$1; label=$2; shift 2
bad=0; lost=0; withfail=0; refeeds=0; before=$(dmesg | wc -l)
for i in $(seq 1 "$runs"); do
  ./budget-av1 --trace 100000 "$@" > results/av1-rep.txt 2>&1
  r=$(grep RESULT results/av1-rep.txt | sed -E 's/.*hold [0-9]+: ([0-9]+) of ([0-9]+) pictures.*/\1 \2/')
  got=${r% *}; want=${r#* }
  f=$(grep FAILED results/av1-rep.txt | sed -E 's/FAILED ([0-9]+) .* keyframe ([0-9]+) times/\1 \2/')
  [ "${f% *}" != "0" ] && withfail=$((withfail+1))
  refeeds=$((refeeds + ${f#* }))
  if [ -z "$got" ] || [ "$got" -lt "$want" ]; then bad=$((bad+1)); lost=$((lost + want - got)); cp results/av1-rep.txt "results/av1-rep-$label-bad-$bad.txt"; fi
done
echo "$label: $bad of $runs runs lost pictures ($lost in all); $withfail runs had a failed picture, fed again $refeeds times; $(grep RESULT results/av1-rep.txt | sed -E 's/.*pictures, [0-9]+ errors, ([0-9.]+ fps).*/\1/'); kernel lines $(dmesg | tail -n +$((before + 1)) | grep -i -c -e iris)"

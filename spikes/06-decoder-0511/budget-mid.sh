#!/bin/bash
cd ~/fc-dectest || exit 1
source <(sed -n '/^# b CLIP/,/^}/p' budget-tests.sh)
R=~/fc-dectest/results; N=200
SMALL="--declare 4096x2320"
echo "== in-between sizes, 10-bit P010"
b h10_5760x2880_def 5760x2880 P010 --initial 12
b h10_5760x2880_def 5760x2880 P010 --initial min --add 24
b h10_5760x2880_def 5760x2880 P010 $SMALL --initial min --add 24
b h10_4096x4096_def 4096x4096 P010 --initial 12
b h10_4096x4096_def 4096x4096 P010 --initial min --add 24
b h10_4096x4096_def 4096x4096 P010 $SMALL --initial min --add 24
echo "== 4K with the small declaration? (not planned; to know)"
b h10_3840x2160_def 3840x2160 P010 --declare 1920x1088 --initial min --add 5
echo "== errno of a refused CREATE_BUFS"
grep -h "CREATE_BUFS" results/budget-*.txt | sort | uniq -c

#!/bin/bash
# The worst case (10-bit, six reference pictures) and the floor: how many pictures may the player hold?
cd ~/fc-dectest || exit 1
source <(sed -n '/^# b CLIP/,/^}/p' budget-tests.sh)
R=~/fc-dectest/results; N=100
SMALL="--declare 4096x2320"
echo "== six reference pictures, 10-bit"
b h10_7680x3840_dpb6 7680x3840 P010 $SMALL --initial min --add 24
b h10_7680x3840_dpb6 7680x3840 P010 $SMALL --initial min --add 5 --hold 3 --loops 2
b h10_8192x4096_dpb6 8192x4096 P010 $SMALL --initial min --add 24
b h10_8192x4096_dpb6 8192x4096 Q10C $SMALL --initial min --add 24
b h10_8192x4096_dpb6 8192x4096 P010 $SMALL --initial min --add 5 --hold 2 --loops 2
echo "== the floor: pictures held against buffers (8192x4096 10-bit, 10 buffers, minimum 7)"
b h10_8192x4096_def 8192x4096 P010 $SMALL --initial min --add 5 --hold 4
b h10_8192x4096_def 8192x4096 P010 $SMALL --initial min --add 5 --hold 5
b h10_8192x4096_def 8192x4096 P010 $SMALL --initial min --add 5 --hold 6
b h10_8192x4096_def 8192x4096 P010 $SMALL --initial min --add 0 --hold 2
b h10_8192x4096_def 8192x4096 P010 $SMALL --initial min --add 0 --hold 3
echo "== other declared sizes (8192x4096 10-bit)"
b h10_8192x4096_def 8192x4096 P010 --declare 1920x1088 --initial min --add 24
b h10_8192x4096_def 8192x4096 P010 --declare 7680x3840 --initial min --add 24
b h10_8192x4096_def 8192x4096 P010 --declare 4096x4096 --initial min --add 24
echo "== sanity"
b h8_3840x2160_def 3840x2160 NV12

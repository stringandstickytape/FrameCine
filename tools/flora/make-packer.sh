#!/bin/bash
# Builds tools/flora/flora_pack (the flora texture packer, docs/environments/flora.md) against the ASTC encoder in the
# engine fork's source tree, so no other download is needed. Runs in WSL or any Linux with g++.
#   tools/flora/make-packer.sh            output: ~/src/flora_pack/flora_pack
# GODOT_SRC picks the engine tree (default ~/src/godot-library; any 4.7 tree with thirdparty/astcenc works).
set -euo pipefail
GODOT_SRC=${GODOT_SRC:-$HOME/src/godot-library}
OUT=${OUT:-$HOME/src/flora_pack}
ASTC=$GODOT_SRC/thirdparty/astcenc
[ -f "$ASTC/astcenc.h" ] || { echo "no $ASTC/astcenc.h: set GODOT_SRC" >&2; exit 2; }
mkdir -p "$OUT"
HERE=$(cd "$(dirname "$0")" && pwd)
ISA="-mavx2 -mfma -mf16c -mpopcnt -msse4.2"
[ "$(uname -m)" = "x86_64" ] || ISA=""
g++ -O2 -std=c++17 $ISA -I"$ASTC" -o "$OUT/flora_pack" "$HERE/flora_pack.cpp" "$ASTC"/astcenc_*.cpp -lpthread
echo "$OUT/flora_pack"

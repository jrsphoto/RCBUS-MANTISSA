#!/bin/sh
# Build one z88dk-ticks carrying BOTH the MC68882 model and the Xosera model,
# so a demo that drives the FPU and the video card can be run before it is run
# on the board.
#
# Needs the z88dk source for the installed version, z88dk-src-<version>.tgz.
# Put it in this folder, or pass its path as the first argument.
#
# The result is simulator/z88dk-ticks. Nothing installed is touched.
set -e
here=$(cd "$(dirname "$0")" && pwd)
out="$here/work"
src=${1:-$(ls -1 "$here"/z88dk-src-*.tgz 2>/dev/null | tail -1)}

[ -n "$src" ] && [ -f "$src" ] || { echo "No z88dk source tarball found. See README.md in this folder."; exit 1; }
echo "source: $src"
rm -rf "$out"; mkdir -p "$out"
tar xzf "$src" -C "$out" \
    z88dk/src/ticks/ z88dk/src/Make.common z88dk/src/common/ z88dk/ext/uthash/

tree="$out/z88dk/src/ticks"
cp "$here/mc68882.c" "$tree/"
cp "$here/xosera.c" "$tree/"
python3 -I "$here/patch-mc68882.py" "$tree"
python3 -I "$here/patch-xosera.py" "$tree"

( cd "$tree" && make z88dk-ticks >"$out/build.log" 2>&1 ) || {
    echo "build failed, see $out/build.log"; tail -25 "$out/build.log"; exit 1
}
cp "$tree/z88dk-ticks" "$here/z88dk-ticks"
echo "built $here/z88dk-ticks"
"$here/z88dk-ticks" 2>&1 | grep -E "^  -(fpu|xosera) " || true

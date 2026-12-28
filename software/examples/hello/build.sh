#!/bin/sh
# Build HELLO.COM against the MC68882 math library. Needs z88dk.
#
#   ./build.sh          32-bit float
#   ./build.sh 64       64-bit double
#   ./build.sh sim      build it as float and run it in the simulator
#   ./build.sh sim64    the same as double
set -e
cd "$(dirname "$0")"
sw=../..
ticks=../../../simulator/z88dk-ticks
mkdir -p build

case "${1:-32}" in
32|sim)
    lib=$sw/mathlib/mc68882_f32.asm
    flags="-Cc-fp-mode=ieee -pragma-define:CLIB_32BIT_FLOATS=1
           -Cc-D__MATH_MATH32 -Ca-D__MATH_MATH32 -D__MATH_MATH32" ;;
64|sim64)
    lib=$sw/mathlib/mc68882_f64.asm
    flags="-Cc-fp-mode=mbf64 -pragma-define:CLIB_64BIT_FLOATS=1 -DUSE_DOUBLE" ;;
*)  echo "usage: $0 [32|64|sim|sim64]"; exit 1 ;;
esac

# Never leave an old program behind for a failed build to be mistaken for.
rm -f build/HELLO.COM
zcc +cpm $flags -create-app -Ca-I$sw/driver hello.c $lib -o build/HELLO
echo "built: build/HELLO.COM ($(wc -c < build/HELLO.COM) bytes)"

case "$1" in
sim*)
    [ -x $ticks ] || { echo "no simulator yet: run simulator/build.sh"; exit 1; }
    $ticks -mz180 -fpu 40 -l 256 -pc 100 -counter 60000000 build/HELLO.COM ;;
esac

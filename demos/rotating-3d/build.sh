#!/bin/sh
# Build the rotating 3D demo.
#
#   ./build.sh sw       the software float wireframe cube, CUBESW.COM
#   ./build.sh solid    the software float lit solid, SOLIDSW.COM
#   ./build.sh solidfpu the same solid on the MC68882, SOLIDFPU.COM
#   ./build.sh fpucheck one frame of it under the simulator, with its
#                       geometry and shading checked against the same sums
#   ./build.sh tri      the triangle filler under the simulator
#
# The video layer is assembly because everything in it is per-pixel work; see
# the note at the top of src/cube3d_vid.asm. It includes the Xosera library
# and the card's power-up palette, so both of those are copied in beside it.
#
# Two things about the simulator run, both from ../mandelbrot/build.sh:
#   -l 256 is DECIMAL where -pc and -end are hex.
#   -b z180 is left OFF; see F9 in docs/known-issues.md.
#
# The software builds use -clib=z180, so math32 gets the Z180's hardware
# multiply. Without it they run up to a third slower and flatter the card.
set -e
here=$(cd "$(dirname "$0")" && pwd)
cd "$here"
out=build
mkdir -p "$out"

FPUINCS="-I$out -I../../software/driver -I../../software/mathlib -I../../software/xosera"

# sym NAME BASE - an address from a build's map file, as four hex digits.
sym() {
    v=$(sed -n "s/^$1  *= *\$\([0-9A-Fa-f]*\) .*/\1/p" "$out/$2.map" | head -1)
    [ -n "$v" ] || { echo "no $1 in $out/$2.map"; exit 1; }
    echo "$v"
}

stage() {
    cp src/cube3d_vid.asm "$out/"
    cp ../../software/xosera/xosera.z80 "$out/"
    cp ../../software/xosera/xopal_default.inc "$out/"
}

# ./build.sh tri - the triangle filler under the simulator.
#
# The C programs cannot run there (console calls ticks does not provide; see
# the note in ../mandelbrot/build.sh), but vidtri is assembly and it is the
# piece most likely to be subtly wrong, so it gets driven directly and the
# result compared against a rasteriser written separately in test/check_tri.py.
if [ "$1" = "tri" ]; then
    stage
    cp test/tritest.z80 "$out/"
    ticks=../../simulator/z88dk-ticks
    rc=0
    # Twice: the blitter path the board uses, then the pixel-at-a-time path a
    # card built without a blitter takes. Both go through the same rasteriser
    # check, because both have to draw the same picture.
    for pass in blit pix; do
        if [ "$pass" = pix ]; then d=-DPIXPATH; else d=; fi
        ( cd "$out" && z88dk-z80asm -b -m $d -o"tritest_$pass.bin" tritest.z80 )
        echo "--- $pass ---"
        XOSERA_DUMP="$out/tri_${pass}_vram.bin" "$ticks" -mz180 -xosera A0 \
            -l 256 -pc 100 -end 0 -output "$out/tri_$pass.log" \
            "$out/tritest_$pass.bin" 2>&1 | tail -2
        # Where the picture starts, taken from the build rather than assumed.
        # The library moved it off word 0 so a demo stops writing over the
        # console's text; a checker with the old address built in reads the
        # wrong part of the dump and calls a correct picture broken.
        base=$(sed -n 's/^XO_DRAW_BASE  *= *\$\([0-9A-Fa-f]*\) .*/\1/p' \
               "$out/tritest_$pass.map" | head -1)
        [ -n "$base" ] || { echo "no XO_DRAW_BASE in the map file"; exit 1; }
        python3 -I test/check_tri.py "$out/tri_${pass}_vram.bin" "$base" || rc=1
    done
    exit $rc
fi

# ./build.sh bench - time the filling path on the board.
if [ "$1" = "bench" ]; then
    stage
    cp test/spanbench.z80 "$out/"
    ( cd "$out" && z88dk-z80asm -b -oSPANBENCH.bin spanbench.z80 )
    mv "$out/SPANBENCH.bin" "$out/SPANBNCH.COM"
    echo "$out/SPANBNCH.COM, $(wc -c < "$out/SPANBNCH.COM") bytes"
    exit 0
fi

if [ "$1" = "sim" ]; then
    echo "no simulator target for the C programs; see the note above and use"
    echo "./build.sh tri for the triangle filler, which is assembly"
    exit 1
fi

# ./build.sh solidfpu - the lit solid with the arithmetic on the card.
#
# Hand assembly rather than the C with the FPU math library under it: through
# the library this card's add is slower than software and so is its multiply,
# and a rotation is mostly adds and multiplies. What wins is keeping the
# numbers in the chip's registers, which C cannot express. The long note at
# the top of src/solid_fpu.z80 has the figures.
if [ "$1" = "solidfpu" ]; then
    stage
    cp src/solid_fpu.z80 src/solid_data.inc "$out/"
    z88dk-z80asm -b -mz180 -s -m $FPUINCS -O="$out" \
                 -o="$out/SOLIDFPU.COM" "$out/solid_fpu.z80"
    echo "$out/SOLIDFPU.COM, $(wc -c < "$out/SOLIDFPU.COM") bytes"
    exit 0
fi

# ./build.sh fpucheck - does the card's version compute the same shape?
#
# The C programs cannot run under the simulator, but this one is assembly, so
# it can: built with -DSIM it fixes the two angles, draws one frame and stops.
# test/check_solid_fpu.py then reads the screen positions and the per-face
# shade out of the memory dump and compares them with the same arithmetic
# written separately from the same vertex table.
if [ "$1" = "fpucheck" ]; then
    stage
    cp src/solid_fpu.z80 src/solid_data.inc "$out/"
    z88dk-z80asm -b -mz180 -s -m -DSIM $FPUINCS -O="$out" \
                 -o="$out/solidsim.bin" "$out/solid_fpu.z80"
    start=$(sym START solidsim); end=$(sym DONE solidsim)
    XOSERA_DUMP="$out/solidsim_vram.bin" \
    ../../simulator/z88dk-ticks -mz180 -fpu 40 -xosera A0 -l 256 \
        -pc "$start" -end "$end" -output "$out/solidsim_ram.bin" \
        "$out/solidsim.bin" 2>&1 | sed 's/^/  /'
    python3 -I test/check_solid_fpu.py "$out/solidsim_ram.bin" \
            "$out/solidsim.map" "$out/solid_data.inc"
    exit 0
fi

if [ "$1" = "solid" ]; then
    stage
    cp src/solid_sw.c "$out/solidsw.c"
    cp src/solid_data.h "$out/"
    ( cd "$out" && zcc +cpm -clib=z180 --math32 -create-app -o SOLIDSW solidsw.c cube3d_vid.asm )
    echo "$out/SOLIDSW.COM, $(wc -c < "$out/SOLIDSW.COM") bytes"
    exit 0
fi

stage
cp src/cube_sw.c "$out/cubesw.c"
( cd "$out" && zcc +cpm -clib=z180 --math32 -create-app -o CUBESW cubesw.c cube3d_vid.asm )
echo "$out/CUBESW.COM, $(wc -c < "$out/CUBESW.COM") bytes"

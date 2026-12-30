#!/bin/sh
# Build the 320x240 Mandelbrot, the one that draws on the Xosera card.
#
#   ./build.sh         assemble MANDFPU.COM for the machine
#   ./build.sh sw      the 78x30 console software comparison, MANDSWC.COM
#   ./build.sh swgfx   the 320x240 software comparison, MANDSW.COM
#   ./build.sh sim     assemble a three-row version and run it under the
#                      simulator, then render those rows as text to check them
#
# There is no simulator target for the software version. It is a C program,
# so its output and its wait-for-a-key both go through CP/M calls the
# simulator does not provide, and it hangs. The precision question that a
# comparison would have answered is answered properly by
# src/precision_check.py, which computes both pictures on this machine at
# the FPU's own 64-bit mantissa. That is the real comparison; a three-row
# simulator run would only have been a sample of it.
#
# The console kernel is a different program, built by
# software/diagnostics/build.sh mandel.
#
# The simulator run needs a z88dk-ticks carrying BOTH card models, which
# simulator/build.sh builds.
#
# Two things about that simulator run, both learned the hard way:
#
#   -l 256 is DECIMAL, unlike -pc, -end and the rest, which are hex. The
#   program is ORG $0100, so it loads at 256.
#
#   -b z180 is left OFF. It turns on the Z180 bank mapping model, which loads
#   a program of this size about 4 KB from where it says, so the simulator
#   runs bytes from elsewhere in the same program while the file on disk is
#   correct. See F9 in docs/known-issues.md. The real machine's
#   RomWBW sets its own mapping up so CP/M sees a flat 64 KB, which is what
#   plain -mz180 gives.
#
# The software builds use -clib=z180, so math32 gets the Z180's hardware
# multiply. Without it they run up to a third slower and flatter the card.
set -e
here=$(cd "$(dirname "$0")" && pwd)
cd "$here"
out=build
mkdir -p "$out"

INCS="-Isrc -I../../software/driver -I../../software/mathlib -I../../software/xosera"

sym() { grep -E "^$1 " "$out/$2.map" | grep -oE '\$[0-9A-F]{4}' | head -1 | tr -d '$'; }

if [ "$1" = "sim" ]; then
    ticks=../../simulator/z88dk-ticks
    [ -x "$ticks" ] || { echo "no two-card simulator; run simulator/build.sh"; exit 1; }
    z88dk-z80asm -b -mz180 -s -m -DSIM $INCS -O="$out" \
                 -o="$out/mandsim.bin" src/mandel_gfx.z80
    start=$(sym START mandsim); end=$(sym DONE mandsim)
    echo "entry \$$start, exit \$$end, $(wc -c < "$out/mandsim.bin") bytes"
    XOSERA_DUMP="$out/gfx_vram.bin" \
    $ticks -mz180 -fpu 40 -xosera A0 -l 256 -pc "$start" -end "$end" \
           -output "$out/gfx_ram.bin" "$out/mandsim.bin" 2>&1 | sed 's/^/  /'

    iters=$(sym ITERS mandsim)
    # Where the picture starts, from the build rather than assumed: the
    # library moved it off word 0, which is the console's text map.
    base=$(sym XO_DRAW_BASE mandsim)
    python3 -I - "$out" "$iters" "$base" <<'PY'
import sys
out, iters = sys.argv[1], int(sys.argv[2], 16)
base = int(sys.argv[3], 16)
ram = open(out + '/gfx_ram.bin', 'rb').read()
print('  iterations: %d' % int.from_bytes(ram[iters:iters+4], 'little'))
v = open(out + '/gfx_vram.bin', 'rb').read()
MAXITER = 20                       # matches mandel_gfx_data_sim.inc
for row in range(3):
    b = (base + row * 160) * 2
    px = [v[b + w*2 + h] for w in range(160) for h in (0, 1)]
    print('  ' + ''.join('#' if p >= MAXITER else ' .:-=+*'[min(6, p*6//MAXITER)]
                         for p in px))
print('  The margin left of x = -2 should be blank, the bands should rise,')
print('  and the solid run should end at x = 0.25, pixel 261.')
PY
elif [ "$1" = "sw" ]; then
    cp src/mandel_sw.c "$out/mandswc.c"
    cp ../common/cpmhelp.asm "$out/"
    ( cd "$out" && zcc +cpm -clib=z180 --math32 -create-app -o MANDSWC mandswc.c cpmhelp.asm )
    echo "$out/MANDSWC.COM, $(wc -c < "$out/MANDSWC.COM") bytes"
elif [ "$1" = "swgfx" ]; then
    # The video wrappers include xosera.z80 and the shared palette, so the
    # library's own folder has to be on the include path the same way the
    # assembly build does it.
    cp src/mandsw_gfx.c "$out/mandsw.c"
    cp src/mandsw_vid.asm src/mandel_gfx_pal.inc "$out/"
    cp ../../software/xosera/xosera.z80 "$out/"
    cp ../../software/xosera/xopal_default.inc "$out/"
    ( cd "$out" && zcc +cpm -clib=z180 --math32 -create-app -o MANDSW mandsw.c mandsw_vid.asm )
    echo "$out/MANDSW.COM, $(wc -c < "$out/MANDSW.COM") bytes"
elif [ "$1" = "deep" ]; then
    # The deep zoom: the same kernel with its operand loads widened to
    # double. The view and the palette come out of src/gen_deep.py, so
    # changing where it looks is a matter of rerunning that and rebuilding.
    z88dk-z80asm -b -mz180 -s -m $INCS -O="$out" \
                 -o="$out/MANDEEP.COM" src/mandel_deep.z80
    echo "$out/MANDEEP.COM, $(wc -c < "$out/MANDEEP.COM") bytes"

elif [ "$1" = "trace" ]; then
    # Boundary tracing: the traversal in C, the arithmetic in assembly. The
    # assembler stage needs the same include path the pure-assembly builds
    # use, which is what the -Ca- options pass through.
    CAINCS=$(echo $INCS | sed 's/-I/-Ca-I/g')
    zcc +cpm -create-app $CAINCS -o "$out/MANDTR" \
        src/mandel_trace.c src/mandel_trace_sup.asm
    echo "$out/MANDTR.COM, $(wc -c < "$out/MANDTR.COM") bytes"
elif [ "$1" = "tracesim" ]; then
    # The tracer against the same eight-row view the pass renderer is checked
    # on, and the same pixel-exact comparison. The picture must come out
    # identical however the points were reached: that is the whole claim.
    CAINCS=$(echo $INCS | sed 's/-I/-Ca-I/g')
    zcc +cpm -create-app $CAINCS -Ca-DSIM -DSCRH=8 -DBANDROWS=8 \
        -o "$out/MANDTRS" src/mandel_trace.c src/mandel_trace_sup.asm
    echo "$out/MANDTRS.COM, $(wc -c < "$out/MANDTRS.COM") bytes"
    XOSERA_DUMP="$out/trace_vram.bin" \
    ../../simulator/z88dk-ticks -mz180 -fpu 40 -xosera A0 -l 256 \
           -pc 100 -counter 2000000000 "$out/MANDTRS.COM" 2>&1 | sed 's/^/  /'
    python3 -I test/check_deep.py "$out/trace_vram.bin" \
            src/mandel_deep_data_sim.inc 12C0
elif [ "$1" = "deepsim" ]; then
    ticks=../../simulator/z88dk-ticks
    [ -x "$ticks" ] || { echo "no two-card simulator; run simulator/build.sh"; exit 1; }
    z88dk-z80asm -b -mz180 -s -m -DSIM $INCS -O="$out" \
                 -o="$out/deepsim.bin" src/mandel_deep.z80
    start=$(sym START deepsim); end=$(sym DONE deepsim)
    echo "entry \$$start, exit \$$end, $(wc -c < "$out/deepsim.bin") bytes"
    XOSERA_DUMP="$out/deep_vram.bin" \
    $ticks -mz180 -fpu 40 -xosera A0 -l 256 -pc "$start" -end "$end" \
           -counter 2000000000 "$out/deepsim.bin" 2>&1 | sed 's/^/  /'
    base=$(sym XO_DRAW_BASE deepsim)
    python3 -I test/check_deep.py "$out/deep_vram.bin" \
            src/mandel_deep_data_sim.inc "$base"

else
    z88dk-z80asm -b -mz180 -s -m $INCS -O="$out" \
                 -o="$out/MANDFPU.COM" src/mandel_gfx.z80
    echo "$out/MANDFPU.COM, $(wc -c < "$out/MANDFPU.COM") bytes"
fi

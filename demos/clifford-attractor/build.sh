#!/bin/sh
# Build the Clifford attractor, which draws a density plot on the Xosera card.
#
#   ./build.sh         assemble CLIFFPU.COM for the machine
#   ./build.sh sim     assemble a 200-point version and run it under the
#                      two-card simulator, checking where the points landed
#   ./build.sh one     one point only, checked against hand arithmetic; this
#                      is the check that actually proves the kernel, because
#                      the map is chaotic and 200 points of it cannot be
#                      compared with anything point by point
#
# The simulator runs need the two-card z88dk-ticks from
# simulator/build.sh. See demos/mandelbrot/build.sh for
# why -l is decimal here and why -b z180 is left off.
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
run() {                                  # $1 = basename
    start=$(sym START "$1"); end=$(sym DONE "$1")
    XOSERA_DUMP="$out/$1_vram.bin" \
    ../../simulator/z88dk-ticks -mz180 -fpu 40 -xosera A0 -l 256 \
        -pc "$start" -end "$end" -output "$out/$1_ram.bin" "$out/$1.bin" \
        2>&1 | sed 's/^/  /'
}

case "$1" in
cover)
    # Does the pixel mapping reach every column and every row? The first
    # version of MUL8SHR could only reach 201 of 320 columns and 171 of 240
    # rows, at even spacings, so the attractor drew as a regular grid of
    # blocks. This runs the real routine over every input the plot can give
    # it. A model of the routine would not have caught it: a model written
    # to match the code agrees with the code, right or wrong.
    sed -n '/^MUL8SHR:/,/^        RET$/p' src/clifford_fpu.z80 > "$out/mul8shr.inc"
    for cfg in "401 205 319 columns" "341 181 239 rows"; do
        set -- $cfg
        z88dk-z80asm -b -mz180 -s -m -DNINPUT=$1 -DGAIN=$2 -DLIMIT=$3 \
                     -I"$out" -O="$out" -o="$out/mulcov.bin" src/mulcov.z80
        ../../simulator/z88dk-ticks -mz180 -l 256 \
            -pc "$(sym START mulcov)" -end "$(sym DONE mulcov)" \
            -output "$out/mulcov_ram.bin" "$out/mulcov.bin" >/dev/null 2>&1
        python3 -I "$here/cover.py" "$out/mulcov_ram.bin" "$(sym COVER mulcov)" "$3" "$4"
    done
    ;;
one)
    z88dk-z80asm -b -mz180 -s -m -DSIM -DONEPT $INCS -O="$out" \
                 -o="$out/clif1.bin" src/clifford_fpu.z80
    run clif1
    python3 -I - "$out" "$(sym PXRAW clif1)" "$(sym PYRAW clif1)" "$(sym PXPIX clif1)" <<'PY'
import sys, math
out = sys.argv[1]
d = open(out + '/clif1_ram.bin', 'rb').read()
def rd(h): o = int(h, 16); return int.from_bytes(d[o:o+2], 'little', signed=True)
px_raw, py_raw, px_pix = (rd(a) for a in sys.argv[2:5])
def mul8shr(h, m):
    return (h * m) >> 8          # the whole product, then the shift
# From x = y = 0: x1 = sin(0) + c*cos(0) = c, y1 = sin(0) + d*cos(0) = d.
print('  100*x1: card %d, arithmetic %d' % (px_raw, 100))
print('  100*y1: card %d, arithmetic %d   (0.7 as a single is a shade under,' % (py_raw, 70))
print('                                    and the model truncates: see F10)')
print('  px:     card %d, arithmetic %d' % (px_pix, mul8shr(300, 205)))
ok = (px_raw == 100 and px_pix == mul8shr(300, 205) and abs(py_raw - 70) <= 1)
print('  %s' % ('PASS' if ok else 'FAIL'))
PY
    ;;
sim)
    z88dk-z80asm -b -mz180 -s -m -DSIM $INCS -O="$out" \
                 -o="$out/clifsim.bin" src/clifford_fpu.z80
    run clifsim
    # Where the picture starts, from the build rather than assumed: the
    # library moved it off word 0, which is the console's text map.
    base=$(sym XO_DRAW_BASE clifsim)
    python3 -I - "$out" "$base" <<'PY'
import sys
v = open(sys.argv[1] + '/clifsim_vram.bin', 'rb').read()
base = int(sys.argv[2], 16)
hits = [(w*2+h, y, v[((base + y*160)+w)*2+h])
        for y in range(240) for w in range(160) for h in (0, 1)
        if v[((base + y*160)+w)*2+h]]
print('  %d pixels hit, x %d..%d, y %d..%d, densest %d'
      % (len(hits), min(h[0] for h in hits), max(h[0] for h in hits),
         min(h[1] for h in hits), max(h[1] for h in hits),
         max(h[2] for h in hits)))
print('  All of those must sit inside 0..319 by 0..239. Two hundred points of')
print('  a strange attractor look scattered; the shape needs tens of thousands,')
print('  so this checks the plumbing and ./build.sh one checks the arithmetic.')
PY
    ;;
noplot)
    # The same kernel with the plotting left out, so the arithmetic can be
    # timed against the software path, which does not plot either.
    z88dk-z80asm -b -mz180 -s -m -DNOPLOT $INCS -O="$out" \
                 -o="$out/CLIFNP.COM" src/clifford_fpu.z80
    echo "$out/CLIFNP.COM, $(wc -c < "$out/CLIFNP.COM") bytes"
    ;;
sw)
    # The software float path, for the comparison. z88dk math32, written the
    # way anyone would write it in C.
    cp src/clifford_sw.c "$out/clifsw.c"
    cp ../common/cpmhelp.asm "$out/"
    ( cd "$out" && zcc +cpm -clib=z180 --math32 -create-app -o CLIFSW clifsw.c cpmhelp.asm )
    echo "$out/CLIFSW.COM, $(wc -c < "$out/CLIFSW.COM") bytes"
    ;;
*)
    z88dk-z80asm -b -mz180 -s -m $INCS -O="$out" \
                 -o="$out/CLIFFPU.COM" src/clifford_fpu.z80
    echo "$out/CLIFFPU.COM, $(wc -c < "$out/CLIFFPU.COM") bytes"
    ;;
esac

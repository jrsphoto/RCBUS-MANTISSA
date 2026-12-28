#!/bin/sh
# Build and test the MC68882 float backend for z88dk. Needs z88dk: z80asm,
# zcc and z88dk-ticks.
#
#   ./build.sh          assemble the 32-bit backend and its test harness
#   ./build.sh sim      run the 32-bit known-answer test under z88dk-ticks
#   ./build.sh c        compile a C program against the 32-bit backend
#   ./build.sh conv64   the MBF64 and IEEE conversions, against test/mbf64.py
#   ./build.sh sim64    the 64-bit known-answer test, arithmetic included
#   ./build.sh bench64  what one double operation costs, in T-states
#   ./build.sh c64      CTEST64.COM, a C program using double, and run it
#
# The simulator runs use simulator/z88dk-ticks, a private copy of ticks
# carrying the MC68882 model; build it with simulator/build.sh.
set -e
cd "$(dirname "$0")"
out=build
drv=../driver
mkdir -p "$out"

asm() {
    z88dk-z80asm -b -mz180 -s -m -I"$drv" -I. \
                 -O="$out" -o="$out/f32_test.bin" test/f32_test.z80
    echo "assembled: $out/f32_test.bin ($(wc -c < "$out/f32_test.bin") bytes)"
}

fputicks() {
    for t in ../../simulator/z88dk-ticks; do
        [ -x "$t" ] && { echo "$t"; return; }
    done
    echo "no MC68882 simulator: run simulator/build.sh" >&2
    exit 1
}

# sym <name> <mapfile> -> the hex address, or nothing.
sym64() {
    sed -n "s/^$1  *= *\\$\([0-9A-Fa-f]*\) .*/\1/p" "$2" | head -1
}

# stage64 - everything the 64-bit harnesses include, into build/.
stage64() {
    cp mc68882_f64.asm "$out/"
    cp "$drv/mc68882.z80" "$out/"
}

# ticks loads at 0, so an ORG 0100h image is padded up to its origin.
img64() {
    { head -c 256 /dev/zero; cat "$1"; } > "$2"
}

# The flags for a C program that uses double on this backend. NOT
# --math-mbf64: that would also link -lmbf64, which is the Microsoft BASIC
# ROM binding and does not resolve on CP/M at all.
F64FLAGS="-Cc-fp-mode=mbf64 -pragma-define:CLIB_64BIT_FLOATS=1"

case "${1:-all}" in
all)
    asm
    ;;
sim)
    asm
    ticks=$(fputicks)
    sym() { sed -n "s/^$1  *= *\\\$\([0-9A-Fa-f]*\) .*/\1/p" "$out/f32_test.map" | head -1; }
    { head -c 256 /dev/zero; cat "$out/f32_test.bin"; } > "$out/f32_img.bin"
    "$ticks" -mz180 -b z180 -fpu 40 \
             -pc "$(sym T_START)" -end "$(sym T_END)" \
             -output "$out/ram.bin" "$out/f32_img.bin" 2>&1 >/dev/null | sed 's/^/  /'
    b() { od -An -tu1 -j "$(printf '%d' "0x$(sym "$1")")" -N1 "$out/ram.bin" | tr -d ' '; }
    rc=$(b STARTRC); f=$(b FAILS); g=$(b FAILS_HI)
    [ "$rc" = 0 ] || { echo "FAIL: fpu_start returned $rc"; exit 1; }
    if [ "$f" = 0 ] && [ "$g" = 0 ]; then
        echo "PASS: arithmetic, comparisons, conversions, sqrt, fabs, log and exp all match"
    else
        echo "FAIL: mismatch bitmap $f"
        echo "  low byte: 1 add 2 sub 4 mul 8 div 16 lt 32 gt 64 sint2f 128 f2sint"
        echo "  high byte ($g): 1 sqrt 2 fabs 4 log 8 exp"
        exit 1
    fi
    ;;
c)
    src=${2:-test/ctest.c}
    [ -f "$src" ] || { echo "no such C file: $src"; exit 1; }
    zcc +cpm -Cc-fp-mode=ieee -pragma-define:CLIB_32BIT_FLOATS=1 \
         -Cc-D__MATH_MATH32 -Ca-D__MATH_MATH32 -D__MATH_MATH32 \
         -Ca-I"$drv" "$src" mc68882_f32.asm -o "$out/$(basename "$src" .c)"
    echo "built: $out/$(basename "$src" .c) ($(wc -c < "$out/$(basename "$src" .c)") bytes)"
    ;;
conv64)
    # The conversions on their own. They need no FPU, which is the point of
    # testing them separately: a fault in them looks like an arithmetic fault,
    # and would be hunted for in the wrong place.
    stage64
    cp test/f64_conv.z80 "$out/"
    python3 -I test/check_conv.py --emit "$out/f64_conv_vec.inc"
    z88dk-z80asm -b -mz180 -s -m -I"$out" -O="$out" \
                 -o="$out/f64_conv.bin" "$out/f64_conv.z80"
    img64 "$out/f64_conv.bin" "$out/f64_conv_img.bin"
    $(fputicks) -mz180 -fpu 40 \
        -pc "$(sym64 T_START "$out/f64_conv.map")" \
        -end "$(sym64 T_END "$out/f64_conv.map")" \
        -output "$out/conv_ram.bin" "$out/f64_conv_img.bin" 2>&1 \
        | sed 's/^/  /'
    python3 -I test/check_conv.py "$out/conv_ram.bin" "$out/f64_conv.map"
    ;;
sim64)
    # The whole path a C expression takes: the operand pushed with
    # l_f64_dldpsh, the other loaded, the operation, the store. Known answers
    # worked out in test/check_f64.py from the operands the Z80 actually saw.
    stage64
    cp test/f64_test.z80 "$out/"
    python3 -I test/check_f64.py --emit "$out/f64_test_vec.inc"
    z88dk-z80asm -b -mz180 -s -m -I"$out" -O="$out" \
                 -o="$out/f64_test.bin" "$out/f64_test.z80"
    img64 "$out/f64_test.bin" "$out/f64_test_img.bin"
    $(fputicks) -mz180 -fpu 40 \
        -pc "$(sym64 T_START "$out/f64_test.map")" \
        -end "$(sym64 T_END "$out/f64_test.map")" \
        -output "$out/test_ram.bin" "$out/f64_test_img.bin" 2>&1 \
        | sed 's/^/  /'
    python3 -I test/check_f64.py "$out/test_ram.bin" "$out/f64_test.map"
    ;;
bench64)
    # One run an operation. ticks restarts its counter every time the program
    # reaches -start, so what comes back is the last pass through the loop,
    # which is one operation in its steady state. Checked by running it with
    # one repetition and with thirty-two: the same figure both ways.
    stage64
    cp test/f64_bench.z80 "$out/"
    echo "  T-states, one operation, the two operand fetches included"
    for op in 0 1 2 3 4 5 6 7 8; do
        z88dk-z80asm -b -mz180 -s -m -DBOP=$op -I"$out" -O="$out" \
                     -o="$out/bench$op.bin" "$out/f64_bench.z80"
        img64 "$out/bench$op.bin" "$out/bench${op}_img.bin"
        c=$($(fputicks) -mz180 -fpu 40 -counter 90000000 \
            -start "$(sym64 B_START "$out/bench$op.map")" \
            -end "$(sym64 B_END "$out/bench$op.map")" \
            "$out/bench${op}_img.bin" 2>/dev/null \
            | grep -E '^[0-9]+$' | tail -1)
        case $op in
          0) n="the loop alone: two operands fetched, one dropped" ;;
          1) n="add" ;;      2) n="subtract" ;;  3) n="multiply" ;;
          4) n="divide" ;;   5) n="less than" ;; 6) n="sqrt" ;;
          7) n="cos" ;;      8) n="both format conversions, no chip" ;;
        esac
        printf '  %7s  %s\n' "$c" "$n"
    done
    ;;
c64)
    # A C program using double, built and then run under the simulator. ticks
    # does provide the CP/M console calls, so this runs as it would on the
    # machine and prints the same answers.
    src=${2:-test/ctest64.c}
    [ -f "$src" ] || { echo "no such C file: $src"; exit 1; }
    base=$(basename "$src" .c)
    zcc +cpm $F64FLAGS -create-app -Ca-I"$drv" -Ca-I. \
        "$src" mc68882_f64.asm -o "$out/$(echo "$base" | tr a-z A-Z)"
    com="$out/$(echo "$base" | tr a-z A-Z).COM"
    echo "built: $com ($(wc -c < "$com") bytes)"
    $(fputicks) -mz180 -fpu 40 -l 256 -pc 100 -counter 60000000 "$com" 2>&1 \
        | sed 's/^/  /'
    ;;
*)
    echo "usage: $0 [all|sim|c [file.c]|conv64|sim64|bench64|c64]"; exit 1 ;;
esac

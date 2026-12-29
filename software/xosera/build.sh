#!/bin/sh
# Build the Xosera access layer test. Needs z88dk: z80asm and z88dk-ticks.
#
#   ./build.sh            assemble xotest for the real machine (CP/M, ORG 0100h)
#   ./build.sh sim        assemble the harness and run it under z88dk-ticks
#   ./build.sh show       XOSHOW.COM, the bands and overlay on a real screen
#   ./build.sh showcheck  the same program under the simulator, with its clock
#                         checked against the simulator's own
#   ./build.sh c          XCDEMO.COM, the C library's example
#   ./build.sh bench      XCBENCH.COM, the C library against the assembly one
#   ./build.sh csim       the C library's test under the simulator
#   ./build.sh creal      the same test for the machine, XCTEST0 to 3.COM
#
# The simulator run uses simulator/z88dk-ticks if it is there, which is a
# private copy of ticks carrying the Xosera model; build it with
# simulator/build.sh. Without it the run falls
# back to the installed z88dk-ticks, which has no Xosera, so the library can
# only reach A = 2 with E = XO_ERR_ABSENT.
set -e
here=$(cd "$(dirname "$0")" && pwd)
out="$here/build"
simt="$here/../../simulator/z88dk-ticks"
mkdir -p "$out"
cd "$here"

sym() {                 # sym <name> -> hex address, from the .map
    sed -n "s/^$1  *= *\\\$\([0-9A-Fa-f]*\) .*/\1/p" "$out/xotest_sim.map" | head -1
}

if [ "$1" = "probe" ]; then
    # The hardware probe: does this card have a blitter and pixel addressing?
    # Neither can be answered in the simulator, which models what the sources
    # say rather than what the author'"'"'s bitstream was built with.
    z88dk-z80asm -b -mz180 -s -m -I. -Itest -O="$out" \
                 -o="$out/BLITPROB.COM" test/blitprobe.z80
    echo "$out/BLITPROB.COM, $(wc -c < "$out/BLITPROB.COM") bytes"
    exit 0
fi

if [ "$1" = "show" ]; then
    # The test program for the real machine: colour bands, the palette ramp,
    # two lines of overlay text and a running clock on a third.
    z88dk-z80asm -b -mz180 -s -m -I. -Itest -O="$out" \
                 -o="$out/XOSHOW.COM" test/xoshow.z80
    echo "$out/XOSHOW.COM, $(wc -c < "$out/XOSHOW.COM") bytes"
    exit 0
fi

if [ "$1" = "showcheck" ]; then
    # The same program under the simulator, built with -DSIM so the console
    # calls go nowhere and it stops itself. It runs past one wrap of the
    # card's 16-bit timer, which is why the run is longer than the others
    # here: 6.5536 seconds of simulated time is about 121 million cycles, so
    # the ceiling has to be lifted, and -counter is what lifts it. NOT -w:
    # that one means "this is a test run that should never finish", so ticks
    # exits with an error the moment -end is reached and skips the RAM dump
    # altogether, leaving the checker nothing to read.
    #
    # What this is for is the clock. Bands and text can be judged by eye on
    # the real screen, but a clock running at the wrong rate still looks like
    # a clock, and one that loses 6.5 seconds every wrap looks like a clock
    # between wraps. test/check_clock.py reads the line back out of the card's
    # memory and compares it with the number of ticks the machine ran for.
    z88dk-z80asm -b -mz180 -s -m -DSIM -I. -Itest -O="$out" \
                 -o="$out/xoshowsim.bin" test/xoshow.z80
    xshow() {           # an address from the xoshow build's map
        sed -n "s/^$1  *= *\\$\([0-9A-Fa-f]*\) .*/\1/p" \
            "$out/xoshowsim.map" | head -1
    }
    start=$(xshow START); end=$(xshow SIM_END)
    [ -n "$start" ] && [ -n "$end" ] || { echo "no symbols in the map"; exit 1; }
    { head -c 256 /dev/zero; cat "$out/xoshowsim.bin"; } > "$out/xoshowsim_img.bin"
    ticks="$simt"
    XOSERA_DUMP="$out/xoshow_vram.bin" \
    "$ticks" -mz180 -xosera A0 -counter 400000000 -pc "$start" -end "$end" \
             -output "$out/xoshow_ram.bin" "$out/xoshowsim_img.bin" \
             > "$out/xoshow_sim.log" 2>&1 || true
    sed 's/^/  /' "$out/xoshow_sim.log"
    # The last all-digits line ticks prints is the cycle count it stopped at.
    cycles=$(grep -E '^[0-9]+$' "$out/xoshow_sim.log" | tail -1)
    [ -n "$cycles" ] || { echo "the simulator printed no cycle count"; exit 1; }
    # Did it actually stop where it was meant to? A program whose clock never
    # reaches SIM_STOP runs to the cycle ceiling instead, and the memory dump
    # it leaves behind looks perfectly reasonable. Without this the check
    # passes a clock that has stopped counting.
    if [ "$cycles" -ge 400000000 ]; then
        echo "  FAIL: the run hit the cycle ceiling instead of stopping at"
        echo "        SIM_STOP, so the clock never got there"
        exit 1
    fi
    if grep -q 'protocol violation' "$out/xoshow_sim.log"; then
        nv=$(sed -n 's/.*[^0-9]\([0-9][0-9]*\) protocol violation.*/\1/p' \
             "$out/xoshow_sim.log" | tail -1)
        [ "$nv" = "0" ] || { echo "  FAIL: $nv protocol violation(s)"; exit 1; }
    fi
    python3 -I test/check_clock.py "$out/xoshow_ram.bin" \
            "$out/xoshow_vram.bin" "$out/xoshowsim.map" "$cycles"
    exit $?
fi

if [ "$1" = "fix" ]; then
    # Put a machine's console screen back after it ran the demos that used
    # to draw over it. Harmless at any time; see the notes in xofix.z80.
    z88dk-z80asm -b -mz180 -s -m -I. -Itest -O="$out" \
                 -o="$out/XOFIX.COM" test/xofix.z80
    echo "$out/XOFIX.COM, $(wc -c < "$out/XOFIX.COM") bytes"
    exit 0
fi

if [ "$1" = "map" ]; then
    # Read-only: what the console keeps in the card's memory, so the demos'
    # picture can be put somewhere that does not land on it.
    z88dk-z80asm -b -mz180 -s -m -I. -Itest -O="$out" \
                 -o="$out/VRAMAP.COM" test/vramap.z80
    echo "$out/VRAMAP.COM, $(wc -c < "$out/VRAMAP.COM") bytes"
    exit 0
fi

if [ "$1" = "c" ]; then
    rm -f "$out/XCDEMO.COM"
    zcc +cpm -create-app -I. -Ca-I. \
        xcdemo.c xosera_c.asm -o "$out/XCDEMO"
    echo "$out/XCDEMO.COM, $(wc -c < "$out/XCDEMO.COM") bytes"
    exit 0
fi

if [ "$1" = "bench" ]; then
    rm -f "$out/XCBENCH.COM"
    zcc +cpm -create-app -I. -Ca-I. \
        test/xcbench.c test/xcbench.asm -o "$out/XCBENCH"
    echo "$out/XCBENCH.COM, $(wc -c < "$out/XCBENCH.COM") bytes"
    exit 0
fi

if [ "$1" = "creal" ]; then
    # The same test for the machine, XCTEST0.COM to XCTEST3.COM: both modes,
    # then both again without the blitter. The simulator's sums are printed
    # here; the machine must print the same ones.
    n=0
    for nb in "" -DNOBLIT; do for mode in 0 1; do
        d="$out/creal$n"; mkdir -p "$d"
        python3 -I test/check_c.py ops $mode > "$d/xctest_ops.h"
        zcc +cpm -create-app -DREAL -DMODE=$mode $nb -I"$d" -I. \
            -Ca-I. test/xctest.c xosera_c.asm -o "$out/XCTEST$n"
        echo "XCTEST$n.COM: $("$simt" -mz180 -xosera A0 -l 256 \
            -pc 100 -counter 900000000 "$out/XCTEST$n.COM" 2>/dev/null \
            | grep -E 'FAIL|sum|checks' | tr '\n' ' ')"
        n=$((n + 1))
    done; done
    exit 0
fi

if [ "$1" = "csim" ]; then
    # The C library: both modes, and each with the card's fill switched off,
    # so the slow way of filling has to draw the same picture. ticks loads
    # the .COM itself and stands in for CP/M's printing.
    ticks="$simt"
    [ -x "$ticks" ] || { echo "no simulator: run simulator/build.sh"; exit 1; }
    bad=0
    for mode in 0 1; do for how in blit noblit; do
        d="$out/c_$mode$how"; mkdir -p "$d"
        rm -f "$d/XCTEST.COM" "$d/vram.bin"
        python3 -I test/check_c.py ops $mode > "$d/xctest_ops.h"
        [ $how = noblit ] && nb=-DNOBLIT || nb=
        zcc +cpm -create-app -DMODE=$mode $nb -I"$d" -I. -Ca-I. \
            test/xctest.c xosera_c.asm -o "$d/XCTEST"
        echo "mode $mode, $how:"
        XOSERA_DUMP="$d/vram.bin" "$ticks" -mz180 -xosera A0 -l 256 -pc 100 \
            -counter 900000000 "$d/XCTEST.COM" > "$d/run.log" 2>&1 || true
        grep -E 'FAIL|checks done|VIOLATION' "$d/run.log" | head -20 | sed 's/^/  /'
        grep -q 'checks done, 0 failed' "$d/run.log" || { bad=1; echo "  FAIL: see $d/run.log"; }
        grep -q ', 0 protocol violation' "$d/run.log" || { bad=1; echo "  FAIL: protocol violations"; }
        python3 -I test/check_c.py check $mode "$d/vram.bin" || bad=1
    done; done
    [ $bad = 0 ] && echo "PASS" || echo "FAILED"
    exit $bad
fi

if [ "$1" = "sim" ]; then
    cd "$here/test"
    if [ -x "$simt" ]; then
        ticks="$simt"
        echo "simulator: $ticks (Xosera model)"
        bases="A0 C0"
    else
        ticks=z88dk-ticks
        echo "simulator: installed z88dk-ticks (no Xosera; run simulator/build.sh for one)"
        bases="A0"
    fi

    # The second base is the check on the library's port patch table: a port
    # access left out of it keeps the base the module was assembled with, so
    # it passes at $A0 and fails here.
    simfail=0
    for base in $bases; do
    dec=$(printf '%d' "0x$base")
    z88dk-z80asm -b -mz180 -I.. -s -m -O="$out" -DTESTBASE=$dec \
           -o="$out/xotest_sim.bin" xotest_sim.z80
    start=$(sym SIM_START); end=$(sym SIM_END); res=$(sym RES_A)
    [ -n "$start" ] && [ -n "$end" ] && [ -n "$res" ] || { echo "could not read symbols from the map"; exit 1; }

    # ticks loads the image at 0, so pad the ORG 0100h binary up to its origin
    { head -c 256 /dev/zero; cat "$out/xotest_sim.bin"; } > "$out/xotest_sim_img.bin"
    echo "base \$$base: $out/xotest_sim_img.bin ($(wc -c < "$out/xotest_sim_img.bin") bytes), entry \$$start"

    [ "$ticks" = "z88dk-ticks" ] && xo= || xo="-xosera $base"
    XOSERA_DUMP="$out/vram_$base.bin" \
    $ticks -mz180 -b z180 $xo ${XOTRACE:+-xoseratrace} \
           -pc "$start" -end "$end" \
           -output "$out/ram.bin" "$out/xotest_sim_img.bin" 2>&1 >/dev/null \
           | tee "$out/sim_$base.err" | sed 's/^/  /' || true

    off=$(printf '%d' "0x$res")
    b() { od -An -tu1 -j $((off+$1)) -N1 "$out/ram.bin" | tr -d ' '; }
    A=$(b 0); E=$(b 1); D=$(b 2); BB=$(b 3); C=$(b 4)
    toff=$(printf '%d' "0x$(sym XO_TEST)")
    T=$(od -An -tu1 -j "$toff" -N1 "$out/ram.bin" | tr -d ' ')
    case "$T" in
      1)  TN="XO_SET_BASE" ;;        2)  TN="XO_INIT" ;;
      3)  TN="XM_WR_ADDR round trip" ;; 4) TN="XM_RD_ADDR round trip" ;;
      5)  TN="VRAM three words" ;;   6)  TN="VRAM write auto-increment" ;;
      7)  TN="VRAM fill" ;;          8)  TN="VRAM block stream" ;;
      9)  TN="XR register round trip" ;; 10) TN="XR palette block" ;;
      11) TN="timer counts" ;;       12) TN="wait for vertical blank" ;;
      13) TN="XO_MODE_SET 8bpp GFX_CTRL" ;; 14) TN="the mode description block" ;;
      15) TN="XO_MODE_SET 4bpp two buffers" ;; 16) TN="a bad mode is refused" ;;
      17) TN="XO_ROW_AT buffer 0" ;;   18) TN="XO_ROW_AT buffer 1" ;;
      19) TN="XO_FLIP" ;;              20) TN="XO_ROW_BLIT" ;;
      21) TN="XO_TEXT_ON overlay set-up" ;; 22) TN="XO_TEXT_AT" ;;
      23) TN="XO_TEXT_STR glyph and colour" ;;
      24) TN="XO_TEXT_ON clears what was there" ;; 25) TN="XO_TEXT_OFF" ;;
      26) TN="the card reports a blitter" ;;
      27) TN="XO_PIXEL lands in the right word and nibble" ;;
      28) TN="XO_PIXEL at all four nibbles" ;;
      29) TN="XO_BLIT_FILL, first word" ;;
      30) TN="XO_BLIT_FILL, last word" ;;
      31) TN="the library gives interrupts back" ;;
      32) TN="a pixel must not leave the write mask set" ;;
      33) TN="XO_SPAN across two words" ;;
      34) TN="XO_SPAN inside one word" ;;
      35) TN="the picture stays off the console's text" ;;
      *)  TN="test $T" ;;
    esac
    case "$A" in
      0)  verdict="PASS - all $T tests" ;;
      1)  verdict="XO_SET_BASE refused the base, error $E" ;;
      2)  verdict="XO_INIT: no card answered (error $E)" ;;
      3)  verdict="$TN reported error $E" ;;
      4)  verdict=$(printf '%s: read $%02X%02X, wanted $%02X%02X' "$TN" "$D" "$E" "$BB" "$C") ;;
      *)  verdict="unexpected result" ;;
    esac
    echo "result: A=$A E=$E D=$D B=$BB C=$C   $verdict"
    case "$A" in
      1) echo "  error $E: 1 = base not on a 32-byte boundary" ;;
      2) echo "  error $E: 2 = nothing answered, 3 = answered but bits stuck" ;;
      3) echo "  error $E: 1 = bad base, 2 = card absent, 3 = stuck bits" ;;
    esac
    [ "$A" = "0" ] || simfail=1

    # A protocol violation fails the run even when every test passes. The
    # model reports things the tests cannot see: a stale high-byte latch, a
    # read of a write-only register, or a read of VRAM the blitter has not
    # finished writing. That last one hands back finished data here and only
    # goes wrong on a board, so if it is merely printed it will be ignored.
    if [ -s "$out/sim_$base.err" ]; then
        nv=$(sed -n 's/.*[^0-9]\([0-9][0-9]*\) protocol violation.*/\1/p' "$out/sim_$base.err" | tail -1)
        if [ -n "$nv" ] && [ "$nv" != "0" ]; then
            echo "  FAIL: $nv protocol violation(s); see $out/sim_$base.err"
            simfail=1
        fi
    fi

    # The round trips above would all pass with the two bytes of every
    # register swapped, because they would be read back the same way. The
    # model's dump holds VRAM the way the card holds it, so this is the
    # check that settles the byte order. $1000 was written $1122.
    if [ -f "$out/vram_$base.bin" ]; then
        # od gives the two bytes in the order they sit in the file, and the
        # dump is written in host order, little-endian here, so the word is
        # the second byte then the first.
        w=$(od -An -tx1 -j $((0x1000 * 2)) -N2 "$out/vram_$base.bin" | tr -d ' ')
        word="${w#??}${w%??}"
        if [ "$word" = "1122" ]; then
            echo "  byte order: VRAM[\$1000] holds \$1122, high byte to the even port"
        else
            echo "  byte order: WRONG - VRAM[\$1000] holds \$$word, wanted \$1122"
            simfail=1
        fi
    fi
    done
    exit $simfail
fi

z88dk-z80asm -b -mz180 -s -m -O="$out" -I"$here" -o="$out/xotest.bin" "$here/test/xotest.z80"
echo "built $out/xotest.bin ($(wc -c < "$out/xotest.bin") bytes), load at \$0100"

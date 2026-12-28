#!/bin/sh
# Build the MC68882 bring-up test. Needs z88dk: z80asm and z88dk-ticks.
#
#   ./build.sh        assemble fpu_diag for the real machine (CP/M, ORG 0100h)
#   ./build.sh sim     assemble the harness and run it under z88dk-ticks
#   ./build.sh mandel  check and time the Mandelbrot inner loop
#
# The simulator run uses simulator/z88dk-ticks if it is there, which is a
# private copy of ticks carrying the MC68882 model; build it with
# simulator/build.sh. Without it the run falls back
# to the installed z88dk-ticks, which has no MC68882, so the driver can only
# reach A = 1 with E = ERR_NO_DEVICE.
set -e
here=$(cd "$(dirname "$0")" && pwd)
out="$here/build"
sim="$here/../../simulator/z88dk-ticks"
mkdir -p "$out"

sym() {                 # sym <name> -> hex address, from the .map
    sed -n "s/^$1  *= *\\\$\([0-9A-Fa-f]*\) .*/\1/p" "$out/diag_sim.map" | head -1
}

if [ "$1" = "sim" ]; then
    cd "$here/test"
    if [ -x "$sim" ]; then
        ticks="$sim"
        echo "simulator: $ticks (MC68882 model)"
        bases="40 60"
    else
        ticks=z88dk-ticks
        echo "simulator: installed z88dk-ticks (no MC68882; run simulator/build.sh for one)"
        bases="40"
    fi

    # The second base is the check on the driver's port patch table: a port
    # access left out of it keeps the base the module was assembled with, so
    # it passes at $40 and fails here.
    simfail=0
    for base in $bases; do
    dec=$(printf '%d' "0x$base")
    z88dk-z80asm -b -mz180 -I.. -I../../driver -s -m -O="$out" -DDIAGBASE=$dec \
           -o="$out/diag_sim.bin" diag_sim.z80
    start=$(sym SIM_START); end=$(sym SIM_END)
    res=$(sym RES_A)
    [ -n "$start" ] && [ -n "$end" ] && [ -n "$res" ] || { echo "could not read symbols from the map"; exit 1; }

    # ticks loads the image at 0, so pad the ORG 0100h binary up to its origin
    { head -c 256 /dev/zero; cat "$out/diag_sim.bin"; } > "$out/diag_sim_img.bin"
    echo "base \$$base: $out/diag_sim_img.bin ($(wc -c < "$out/diag_sim_img.bin") bytes), entry \$$start, results at \$$res"

    [ "$ticks" = "z88dk-ticks" ] && fpu= || fpu="-fpu $base"
    $ticks -mz180 -b z180 $fpu ${FPUTRACE:+-fputrace} \
           -pc "$start" -end "$end" \
           -output "$out/ram.bin" "$out/diag_sim_img.bin" 2>&1 >/dev/null | sed 's/^/  /' || true

    off=$(printf '%d' "0x$res")
    b() { od -An -tu1 -j $((off+$1)) -N1 "$out/ram.bin" | tr -d ' '; }
    A=$(b 0); E=$(b 1); BB=$(b 2); C=$(b 3)
    # DIAG_TEST says which of the tests was running, whatever the result code
    toff=$(printf '%d' "0x$(sym DIAG_TEST)")
    T=$(od -An -tu1 -j "$toff" -N1 "$out/ram.bin" | tr -d ' ')
    case "$T" in
      1)  TN="FPU_SET_BASE" ;;          2)  TN="double round trip" ;;
      3)  TN="register to register" ;;  4)  TN="single precision in" ;;
      5)  TN="extended out" ;;          6)  TN="long integer in" ;;
      7)  TN="word integer out" ;;      8)  TN="Condition CIR" ;;
      9)  TN="fixed sequence" ;;        10) TN="FPU_ADD" ;;
      11) TN="FPU_SUB" ;;               12) TN="FPU_MUL" ;;
      13) TN="FPU_DIV" ;;               14) TN="FPU_LOAD_PI" ;;
      15) TN="FPU_LOAD_E" ;;            16) TN="FPU_SQRT" ;;
      17) TN="FPU_SINCOS, sine" ;;      18) TN="FPU_SINCOS, cosine" ;;
      19) TN="FPU_STORE_FP1" ;;         20) TN="FPU_SIN" ;;
      21) TN="FPU_COS" ;;               22) TN="FPU_TAN" ;;
      23) TN="FPU_ATAN" ;;              24) TN="FPU_LOGN" ;;
      25) TN="FPU_LOG10" ;;             26) TN="FPU_ETOX" ;;
      27) TN="FPU_SAVE" ;;               28) TN="FPU_RESTORE" ;;
      *)  TN="test $T" ;;
    esac
    case "$A" in
      0)  verdict="PASS - all $T tests" ;;
      1)  verdict="FPU_INIT failed, error $E" ;;
      2)  verdict="FPU_LOAD_FP0 failed, error $E" ;;
      3)  verdict="FPU_STORE_FP0 failed, error $E" ;;
      4)  verdict="double round trip: byte $E was $BB, wanted $C" ;;
      5)  verdict="register-to-register op failed, error $E" ;;
      6)  verdict="register-to-register result: byte $E was $BB, wanted $C" ;;
      7)  verdict="single-precision load failed, error $E" ;;
      8)  verdict="single-precision result: byte $E was $BB, wanted $C" ;;
      9)  verdict="extended store failed, error $E" ;;
      10) verdict="extended result: byte $E was $BB, wanted $C" ;;
      11) verdict="long integer load failed, error $E" ;;
      12) verdict="long integer result: byte $E was $BB, wanted $C" ;;
      13) verdict="word integer store failed, error $E" ;;
      14) verdict="word integer result: byte $E was $BB, wanted $C" ;;
      15) verdict="comparison failed, error $E" ;;
      16) verdict="condition test failed, error $E" ;;
      17) verdict="condition test $E answered wrongly" ;;
      18) verdict="fixed-sequence run failed, error $E" ;;
      19) verdict="fixed-sequence result: byte $E was $BB, wanted $C" ;;
      20) verdict="FPU_SET_BASE refused the base, error $E" ;;
      21) verdict="$TN reported error $E" ;;
      22) verdict="$TN: byte $E was $BB, wanted $C" ;;
      23) verdict="FPU_SAVE gave a null frame, version byte $E, but the state had changed" ;;
      24) verdict="FPU_SAVE returned $E bytes, the format word implies $BB" ;;
      *)  verdict="unexpected result" ;;
    esac
    echo "result: A=$A E=$E B=$BB C=$C   $verdict"
    # E is a driver error code only for the failures that report one; for a
    # value mismatch it is a byte index and for 17 it is a test number.
    case "$A" in
      1|2|3|5|7|9|11|13|15|16|18|20|21)
        case "$E" in
          1) echo "  error 1 = timeout" ;;
          2) echo "  error 2 = no device: the CIR ports read back all ones" ;;
          3) echo "  error 3 = the FPU asked for an operand length the driver did not expect" ;;
          4) echo "  error 4 = unexpected response primitive" ;;
          5) echo "  error 5 = entry point reserved, not written yet" ;;
          6) echo "  error 6 = another context holds the FPU lock" ;;
          7) echo "  error 7 = operand format not supported" ;;
        esac ;;
    esac
    [ "$A" = 0 ] || simfail=1
    done
    if [ "$simfail" != 0 ]; then exit 1; fi
elif [ "$1" = "mandel" ]; then
    [ -x "$sim" ] || { echo "needs the MC68882 model: run simulator/build.sh"; exit 1; }
    cd "$here/test"
    # run <iterations> <fastseq> [looporder] -> "<cycles> <zr hex> <zi hex>"
    run() {
        n=$1; f=$2; lo=${3:-0}; tag="$n-$f-$lo"
        z88dk-z80asm -b -mz180 -I.. -I../../driver -s -m -O="$out" -DNITER=$n -DFASTSEQ=$f \
               -DLOOPORD=$lo -o="$out/mandel_$tag.bin" mandel_iter.z80
        map="$out/mandel_$tag.map"
        ram="$out/mandel_${tag}_ram.bin"
        sym() { sed -n "s/^$1  *= *\\\$\([0-9A-Fa-f]*\) .*/\1/p" "$map" | head -1; }
        { head -c 256 /dev/zero; cat "$out/mandel_$tag.bin"; } > "$out/mandel_${tag}_img.bin"
        cyc=$("$sim" -mz180 -b z180 -fpu 40 \
              -pc "$(sym T_START)" -end "$(sym T_END)" \
              -output "$ram" "$out/mandel_${tag}_img.bin" 2>/dev/null | tail -1)
        # eight bytes, little-endian in RAM, printed most significant first
        dump() { od -An -tx1 -j "$(printf '%d' "0x$(sym "$1")")" -N8 "$ram" \
                 | tr -s " " "\n" | grep . | tac | tr -d "\n"; }
        echo "$cyc $(dump OUT_ZR) $(dump OUT_ZI)"
    }
    bad=0
    for f in 0 1 2; do
        case $f in
          0) what="general path            " ;;
          1) what="fixed sequence          " ;;
          2) what="fixed sequence, one-byte" ;;
        esac
        set -- $(run 4  $f); c4=$1;  zr=$2; zi=$3
        set -- $(run 24 $f); c24=$1
        awk -v a="$c4" -v b="$c24" -v w="$what" 'BEGIN{p=(b-a)/20;
            printf "%s %6.0f T-states an iteration, %6.1f us at 18.432 MHz, %4.0f a command word\n",
                   w, p, p/18.432, p/13}'
        if [ "$zr" != "bfe6000000000000" ] || [ "$zi" != "3fd0000000000000" ]; then
            echo "  command words WRONG: zr = 0x$zr, zi = 0x$zi"
            bad=1
        fi
    done
    echo "want zr = bfe6000000000000 (-0.6875) and zi = 3fd0000000000000 (0.25)"
    [ "$bad" = 0 ] && echo "every path gives the right answer" || exit 1

    # What the escape test costs, on the path that ships (the fixed sequence).
    # Every result-producing operation rewrites the condition codes, so the
    # test cannot simply be appended; these are the two ways of fitting it in.
    echo
    echo "the escape test, on the fixed-sequence path:"
    for lo in 0 1 2; do
        case $lo in
          0) what="no escape test at all       " ;;
          1) what="split run, test after word 6" ;;
          2) what="one run, compare last       " ;;
        esac
        set -- $(run 4  1 $lo); c4=$1;  zr=$2; zi=$3
        set -- $(run 24 1 $lo); c24=$1
        per=$(awk -v a="$c4" -v b="$c24" 'BEGIN{printf "%.4f", (b-a)/20}')
        awk -v p="$per" -v w="$what" 'BEGIN{
            printf "  %s %6.0f T-states an iteration, %6.1f us at 18.432 MHz\n",
                   w, p, p/18.432}'
        eval "t$lo=$per"
        if [ "$zr" != "bfe6000000000000" ] || [ "$zi" != "3fd0000000000000" ]; then
            echo "    arithmetic WRONG: zr = 0x$zr, zi = 0x$zi"
            bad=1
        fi
    done
    [ "$bad" = 0 ] && echo "  both arrangements give the right answer" || exit 1
    # Compare last is quicker an iteration but runs one iteration past the
    # escape, so it only wins where escaping pixels average more than this.
    awk -v a="$t1" -v b="$t2" 'BEGIN{ if (a>b && b>0)
        printf "  compare last wins only where escaping pixels average more than %.0f iterations\n", b/(a-b);
      else print "  split run is quicker an iteration as well, so it wins outright" }'
else
    cd "$here"
    z88dk-z80asm -b -mz180 -s -m -I../driver -O="$out" -o="$out/fpu_diag.bin" fpu_diag.z80
    echo "built $out/fpu_diag.bin ($(wc -c < "$out/fpu_diag.bin") bytes), load at \$0100"
fi

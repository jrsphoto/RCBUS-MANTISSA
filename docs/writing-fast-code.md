# Writing fast code for the MC68882 card

Everything here is measured on the real board unless it says otherwise.
Figures are per operation on an 18.432 MHz Z180 with the FPU at 25 MHz.
Numbers come from `docs/performance.md`; this file is the advice drawn from
them.

## The one rule

Put the expensive maths on the card. Leave the cheap maths in software.

| Per operation | Software | This card | Put it on the card? |
|---|---:|---:|---|
| add | 30.7 us | 182.9 us | **no**, 6.0x slower |
| multiply | 63.7 us | 183.0 us | **no**, 2.9x slower |
| divide | 944.8 us | 182.4 us | **yes**, 5.2x faster |
| sqrt | 1257.3 us | 137.4 us | **yes**, 9.2x faster |
| cos, sin, tan, atan, log, exp | 1130.7 us (cos) | 143.8 us | **yes**, 7.9x faster |

A float add costs about 30 us in software, and simply moving two numbers in
and one answer out over the bus costs more than that before the chip has done
anything. No amount of driver work changes it. A sine costs over a
millisecond in software, which is why the card wins there by 8x.

So the shape of fast code on this machine is: do the adds and multiplies in
software, and reach for the card when you hit a divide, a root, or anything
trigonometric, logarithmic or exponential.

The one thing that changes this is **keeping values on the chip**. See below.

## Where the time actually goes

An operation driven from C costs about 2672 T-states in simulation, made up
roughly like this, measured one piece at a time:

| Piece | T-states | Share |
|---|---:|---:|
| Take and release the FPU lock | 247 | 9% |
| Move the first operand in, 4 bytes | 540 | 20% |
| Move the second operand in, 4 bytes | 540 | 20% |
| **The arithmetic itself** | **431** | **16%** |
| Move the answer out, 4 bytes | 540 | 20% |
| Binding overhead | ~374 | 14% |

And of that 431 T-states for "the arithmetic", only about 2.2 us is a real
FADD inside the chip. Everything else is protocol.

**Transfers are the cost. Plan around moving fewer numbers, not around doing
fewer sums.**

## Techniques, best payoff first

### 1. Keep values in FP0 to FP7 and work on them there

The chip has eight 80-bit registers. An operation on two values already in
registers is one command word and no transfer. The same operation on two C
variables is three transfers plus a command.

This is the single biggest win available and it is why
`demos/mandelbrot` gets thirteen command words into one iteration. If you are
writing an inner loop, load what it needs once, run the whole loop on the
chip's registers, and store the answer at the end.

A 1991 MacTech measurement on a Mac SE/30, where the same chip sits on the
processor's own bus with no port I/O at all, found hand assembly beating an
optimising compiler by more than 2x almost entirely by doing this.

### 2. Send runs of commands with `FPU_SEQ_RR`

For a sequence of register-to-register commands, `FPU_SEQ_RR` issues the
expected primitive sequence rather than decoding the response fully each time.

| Path | T-states a command word |
|---|---:|
| General, full decode | 334 |
| `FPU_SEQ_RR`, chip already idle | 120 |

Between words in a run the chip is usually still working on the previous one,
because an FADD holds it 2.2 us and the Z180 comes back sooner. `FPU_SEQ_RR`
waits in place for that rather than unwinding, so a run costs the 120 plus
however long the chip actually needs, which is the unavoidable part.

Measured whole, the Mandelbrot kernel's thirteen words and one condition read
come to 230 us an iteration. Of that, roughly 96 us is the port accesses
themselves at about 34 T-states each and about 29 us is the chip's own
serialised execution. **Getting below that means fewer bus accesses, not
faster ones**, which is what the register-resident technique above is for.

It takes a table of command words and a count. Every word must be opclass 000:
a word asking for an operand transfer opens a dialog it does not service. Use
`FPU_FAST_LOAD_I` and `FPU_FAST_STORE_I` for those, under a lock you hold
yourself.

### 3. Get constants from the chip's ROM, never across the bus

The MC68882 has pi, e, log constants and zero in on-chip ROM, reachable with
one command and no transfer.

| | Cost |
|---|---:|
| Constant from on-chip ROM | 1.3 us |
| Same constant sent over the bus | 29 us |

**Twenty-two times dearer to send it.** Use `FPU_LOAD_PI` and `FPU_LOAD_E`, or
build the command yourself for the others. If your loop needs a constant every
pass, this is free speed.

### 4. Ask for sine and cosine together

`FSINCOS` returns both into two registers in one instruction.

| | FPU cycles | At 25 MHz |
|---|---:|---:|
| FSIN then FCOS separately | 788 | 31.5 us |
| FSINCOS | 454 | 18.2 us |

The driver has `FPU_SINCOS`. Any rotation, circle or polar conversion wants
this rather than two calls.

### 5. Do not make one instruction wait on the one before it

The MC68882 pipelines, where the MC68881 does not. Part of each instruction,
its "head", runs alongside the previous instruction's arithmetic, but only if
the next instruction does not need the previous one's result. Writing a
sequence so that consecutive instructions use different registers is worth
around 16 per cent, from the Dr. Dobb's measurements, and costs nothing but
the ordering.

Bad, each waiting on the last:

    FADD  FP0, FP1
    FADD  FP1, FP2

Better, independent and overlapping:

    FADD  FP0, FP1
    FADD  FP2, FP3

### 6. Let the chip do your integer conversions

`FPU_LOAD_FPN` and `FPU_STORE_FPN` take a format, so a word or long word
integer goes in and a float comes out with no conversion code on the Z180 at
all. There is no reason to write integer-to-float arithmetic by hand.

### 7. Do not pick single precision for speed

The chip converts every format to 80-bit extended internally, so, in the
MacTech article's words, "calculations are always done using 80-bit extended
precision, so we don't gain any speed by using smaller formats for data."

Single precision is not faster inside the chip than double. The only
difference is four more bytes each way on the bus, and the per-byte part of a
transfer is small next to its fixed cost. Choose the precision your problem
needs, not the one you think is quicker.

## Accuracy: the chip is more precise than software float

Every one of FP0 to FP7 is 80-bit extended, whatever format you loaded into
it. z88dk's `math32` is 32-bit the whole way through. So the chip carries 64
bits of mantissa where software carries 24, and it carries them through
every intermediate step.

That is not a claim from the datasheet. It was measured: the 320x240
Mandelbrot run on the board did 1,308,048 iterations, and the same picture
computed on a desktop at 64 bits of mantissa predicts 1,308,035. Thirteen
apart in 1.3 million, 0.001 percent. The chip really does carry every
intermediate step at that width, whatever format you handed it.

That is free accuracy and you should want it. But it has three consequences
worth knowing before they surprise you.

**The card's answers will not match software float, and that is not a bug.**
Do not go looking for the fault. Two different precisions give two different
answers, and the card's is the better one.

**Where a comparison decides something, the two can disagree outright.** Not
by a little, but by taking the other branch. An escape test, a convergence
test, a "did this cross zero", a sort on a computed key: a value sitting
close to the line can land on either side of it depending on how many bits
you kept. The 320x240 Mandelbrot shows this plainly. The two versions draw
the same picture, but pixels right on the boundary of the set differ,
because the card's extra bits settle an escape test that single precision
leaves on the fence. Compare pictures by how much they differ and where, not
by whether they are identical.

**z88dk's `math32` is not quite the 24-bit reference either.** The same
prediction put the software side 0.036 percent out where the card's was
0.001 percent, over the same 1.3 million iterations. Small, but too large to
be noise, and it means software float is not an exact yardstick to measure
the card against below about a tenth of a percent. It changes no timing.

**A long accumulation is far more accurate on the card.** Adding up a few
thousand values in single precision loses the low bits of each one as the
total grows. The chip's 64-bit mantissa pushes that problem out of reach for
anything this machine has the speed to attempt.

The good news is that the accuracy advice and the speed advice point the
same way. Every store back to single throws the extra bits away, so the
habit that makes code fast, keeping values in FP0 to FP7 and only bringing
out the final answer, is also the habit that keeps the precision. You do not
have to choose.

If you genuinely need results that match software float bit for bit, you
have to force a round to single after every single step, and each of those
costs a command word. That is slow and it throws away the one thing the chip
does better than the Z180. Before paying for it, check whether you actually
need matching answers or just answers you can trust.

## From C

`software/mathlib/mc68882_f32.asm` replaces z88dk's `math32`
and needs no compiler change. Build with:

    zcc +cpm -Cc-fp-mode=ieee -pragma-define:CLIB_32BIT_FLOATS=1 \
         -Cc-D__MATH_MATH32 -Ca-D__MATH_MATH32 -D__MATH_MATH32 \
         prog.c mc68882_f32.asm -o prog

Call `fpu_start()` once before any floating point. It returns 0 if the card
answered. `fpu_errno()` gives the last driver error and clears it, because an
sccz80 float operation has nowhere to report one and a failed operation
answers zero.

Every `float` operation in C pays three transfers, because the operands live
in C variables and the answer has to go back to one. There is no way around
that inside the compiler's calling convention. So in C:

- Reach for `sqrt`, `sin`, `cos`, `tan`, `atan`, `exp`, `log` and division
  freely. They are where the card pays.
- Do not expect `a + b` or `a * b` to get faster. They will get slower.
- For an inner loop that does many operations on a few values, drop into
  assembly and keep them in the chip's registers. That is the only way to beat
  the three-transfer cost.

## From assembly

Reach the chip only through the entry points `mc68882.z80` documents. The
`_I` variants skip the lock and expect the caller to hold it, which is how you
get a whole sequence under one lock instead of four.

Watch the argument registers: `FPU_LOCK_GET` hands back the interrupt state in
A, so the internal entries take their arguments elsewhere. `FPU_LOAD_FPN_I`
and `FPU_STORE_FPN_I` want the format in B, `FPU_TEST_COND_I` wants the
predicate in L. Passing them in A is a bug that looks like arithmetic
corruption.

If you add any `IN` or `OUT` to the driver, add it to `FPU_IO_TAB` as well.
The base $60 run in `build.sh sim` exists to catch a forgotten one.

## Measuring

Time things on the board, not in the simulator. The device model has no wait
states, so it **understates this card's operations by about 1.26x**. A port
access costs 11 T-states in the model and roughly 34 on the board. Simulated
software float is accurate, because software float touches no ports, so a
simulated comparison flatters the card twice over.

`software/mathlib/test/f32_hwbench.z80` is a working pattern: it times
phases against the Xosera card's XM_TIMER at $A4 and $A5, which counts 0.1 ms
a tick and cannot tear because reading the high byte latches the low. Time an
empty loop of the same shape first and subtract it. On this machine that loop
should come out near 21 ticks per 1000 iterations; if it does not, something
is wrong with the timing rather than with the code under test.

## Mixing C with the assembly libraries

`mc68882_f32.asm` opens with `SECTION code_compiler`, because that is where
the compiler looks for `l_f32_add` and the rest of the float helpers. The
section stays in force for everything assembled after it. So a support file
that includes the driver and then another library puts that second library
into the compiler's section rather than its own:

    SECTION code_user
    ... your code ...
    INCLUDE "mc68882_f32.asm"        ; switches to code_compiler
    INCLUDE "xosera.z80"             ; lands in code_compiler too

Put the section back by hand after the driver include:

    INCLUDE "mc68882_f32.asm"
    SECTION code_user
    INCLUDE "xosera.z80"

Measured on the board 2026-12-27: without that line, `XO_INIT` never returned
and the program ran on into memory it did not own. The same call from a short
test program that includes the video library but not the driver answered on
the first try, which is what separates this from a fault on the cards. The
symptom looks like bad hardware and is not, so check the section first.

This does not arise in a pure assembly program, where the file is assembled
in one piece and there is no compiler section to fall into.

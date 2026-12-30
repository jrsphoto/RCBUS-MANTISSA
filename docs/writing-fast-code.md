# Writing fast code

Unless noted, the times here were measured on the real board with an 18.432 MHz Z180 and a 25 MHz FPU.

## What to put on the card

| Operation from C | Software | Card | Use the card? |
|---|---:|---:|---|
| add | 29.1 us | 182.9 us | no, 6.3x slower |
| multiply | 58.5 us | 183.0 us | no, 3.1x slower |
| divide | 242.4 us | 182.4 us | a small gain, 1.3x faster |
| sqrt | 626.8 us | 137.4 us | yes, 4.6x faster |
| cos | 747.8 us | 143.8 us | yes, 5.2x faster |

The software times are for the 29 December 2026 build of z88dk with the Z180's hardware multiply turned on. With version 2.4, a divide takes 574.5 us and the card is 3.1 times faster. [performance.md](performance.md) has both.

I'd expect the other trig, log and exponential functions to be similar to cosine, since each is a single command.

An add needs two numbers sent to the chip and one read back, and those transfers take longer than doing the whole add in software. A better driver won't change that. If the numbers are already in the chip's registers, though, there's nothing to transfer.

## Where the time goes

This is one 32-bit add from C, in the simulator:

| Step | T-states | Share |
|---|---:|---:|
| take and release the lock | 247 | 9% |
| first operand in | 540 | 20% |
| second operand in | 540 | 20% |
| the add | 431 | 16% |
| result out | 540 | 20% |
| everything else | about 374 | 14% |

Even the 431 is mostly the command protocol. The chip needs about 2.2 us to add two numbers.

## Keep values in the registers

This makes the biggest difference. The FPU has eight 80-bit registers, FP0 to FP7. Adding two of them takes one command, while adding two C variables takes a command and three transfers.

For an inner loop, load what you need before it starts, do all the work in the registers, and store the result at the end. The Mandelbrot demo does thirteen operations per iteration this way without moving an operand.

## Send commands in a batch

`FPU_SEQ_RR` takes a table of command words and a count. It's quicker than separate `FPU_OP_RR` calls because it only checks for the response it expects:

| Path | T-states per command, simulated |
|---|---:|
| general | 334 |
| `FPU_SEQ_RR` | 120 |

On real hardware you also wait for the chip to finish each command. The Mandelbrot loop, with thirteen commands and one condition test, measured 230 us per iteration.

The table can only hold register-to-register commands. For loads and stores, use `FPU_FAST_LOAD_I` and `FPU_FAST_STORE_I`, and take the lock yourself first.

## Use the constants in the chip

The FPU has pi, e, zero, powers of ten and some logarithms in ROM. Loading one takes a single command and no transfer. `FPU_LOAD_PI` and `FPU_LOAD_E` cover those two, and you can build the `FMOVECR` command yourself for the rest.

## Get sine and cosine together

`FPU_SINCOS` gives you both from one instruction.

| | FPU clocks | At 25 MHz |
|---|---:|---:|
| `FSIN` then `FCOS` | 788 | 31.5 us |
| `FSINCOS` | 454 | 18.2 us |

You also save sending the angle twice.

## Let the FPU convert integers

`FPU_LOAD_FPN` and `FPU_STORE_FPN` accept 8, 16 and 32-bit integers, and the chip converts them. The attractor demo uses this to get screen coordinates out as 16-bit integers.

## Single precision isn't faster inside the chip

Every number is converted to 80 bits on the way in, so the arithmetic takes the same time for `float` and `double`. In assembly, a double costs four more bytes on the bus each way. In C, doubles are a good deal slower because of the format conversion described in [design-decisions.md](design-decisions.md) under D16.

## Results won't match software float

The FPU keeps 64 bits of mantissa through a calculation, and `math32` keeps 24. The answers will differ slightly, and the card's will be closer.

This matters when a program compares two values that are nearly equal, because the two versions can take different branches. In the 320x240 Mandelbrot, a desktop calculation at both precisions puts 63 of the 76,800 pixels in different colors, all on the edge of the set. If you're comparing output from the two, look at how much differs and where.

The card also does better when you add up thousands of values. In single precision, each addition loses a few low bits as the total grows.

Don't treat `math32` as an exact 24-bit reference either. Over 1.3 million Mandelbrot iterations it was 0.036 percent away from the desktop prediction, and the card was 0.001 percent away.

Storing a value as a `float` partway through rounds it, so keeping values in the registers helps accuracy as well as speed.

## Notes for C

The compiler keeps `float` values in memory, so every operation pays for its transfers. Use `sqrt` and the trig and log functions as much as you like. Division gains a little too. If the slow part of your program is a long run of adds and multiplies, write that part in assembly.

Call `fpu_start()` before any floating point. The build options are in `software/examples/hello/build.sh`.

## Notes for assembly

Use the documented entry points in `mc68882.z80`. The ones ending in `_I` don't take the lock, so you can take it once and make several calls.

`FPU_LOCK_GET` returns the interrupt state in A, which overwrites any argument you had there. That's why `FPU_LOAD_FPN_I` and `FPU_STORE_FPN_I` take the format in B, and `FPU_TEST_COND_I` takes the condition in L.

If you add an `IN` or `OUT` to the driver, add it to `FPU_IO_TAB` too. `FPU_SET_BASE` uses that table to patch the port numbers. `software/diagnostics/build.sh sim` runs at two base addresses and will catch one you've missed.

## Mixing C and the assembly libraries

`mc68882_f32.asm` switches to `SECTION code_compiler`, and anything included after it lands in the same section. Switch back before you include another library:

```
    INCLUDE "mc68882_f32.asm"
    SECTION code_user
    INCLUDE "xosera.z80"
```

Without the middle line, `XO_INIT` never returned on my machine. It looked like a hardware fault.

## Timing your code

Do it on the real machine, because the simulator doesn't model `/WAIT` or the chip's execution time. For an example, `software/mathlib/test/f32_hwbench.z80` uses the timer on the Xosera card. Time an empty loop of the same shape and subtract it.

The timer is 16 bits at 0.1 ms, so it wraps every 6.55 seconds. For longer runs, add up shorter intervals.

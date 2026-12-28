# mandelbrot - results

## Console kernel, measured on the board 2026-12-26

`src/mandel_fpu.z80`, built as a CP/M .COM, 78x30 characters, 60 iterations
maximum, single precision in, 80-bit extended inside the chip. Timed against
the Xosera XM_TIMER at 0.1 ms a tick, with console output outside the timed
part. The picture came out symmetric about the real axis, and the simulator
run of one row along y = 0 put the set boundary within one grid step of the
true interval [-2, 0.25], so the arithmetic is right.

| | |
|---|---:|
| Pixels | 2340 |
| Iterations | 40428 |
| Average iterations a pixel | 17.3 |
| Time | 9.29 s |
| **Per iteration** | **230 us** |
| Per pixel | 4.0 ms |

Each iteration is thirteen register-to-register command words and one
condition read. Not one operand byte crosses the bus inside the loop: the only
transfers are ci and the left-hand cr, once a row.

Scaled to the 320x240 frame this demo is specified for, and at the same
average iteration count, that is about 7.2 minutes a frame.

## Against software float, same image, same timer

`src/mandel_sw.c` draws the same picture with z88dk's `math32`, written the
way somebody would write it in C. Same coordinates, same 60-iteration limit,
same ramp, same timer, iterations counted the same way.

| | Software float | This card | |
|---|---:|---:|---|
| Whole 78x30 image | 21.82 s | 9.29 s | **2.35x faster** |
| Per iteration | 543 us | 230 us | |
| Iterations counted | 40201 | 40428 | |

**2.35x, not the 6 to 8x this record first estimated.** It was 1.67x until F8
was fixed, which took the iteration from 324 us to 230 us. What remains is
close to the floor: of those 230 us, about 96 us is the port accesses at
roughly 34 T-states each and about 29 us is the chip's own serialised
execution. Going lower means fewer bus accesses rather than faster ones.

The two pictures are not identical, and the difference is real rather than a
bug. The card keeps zr and zi in 80-bit extended registers from one iteration
to the next and never rounds; the software path rounds to single after every
operation. Along the real axis, where the orbit near x = -2 is only marginally
stable, that rounding tips points out of the set: software draws
`=++**@#*#%@#@@@@` where the card draws `@@@@@@@@@@@@@@@@`. Two other rows
differ by one character each. The iteration counts differ by 0.56 per cent for
the same reason.

That is worth keeping. It is a 78x30 preview of what the deep zoom is for, and
it was free: nothing was done to provoke it.

## What the measurement changed

The record estimated a frame at a bit over a minute, from 120 T-states a
command word. That figure is a simulator artifact. See open issue F8: on the
real chip an operation is still running when the next command word arrives, so
`FPU_SEQ_RR` takes its fallback branch for nearly every word and costs more
like 334 T-states. The arithmetic is unaffected; only the rate is.

An iteration measured 324 us against the 110 us the simulator predicts, and the
13.1 s of that figure breaks down roughly as thirteen words through the
general path plus the condition read, which is consistent to within ten per
cent. The thirteen-word plan is still the right plan; it is the command rate
underneath it that is slower than the model said.

## Still to do

The 320x240 split-screen version with the software-float comparison and the
deep zoom needs `software/xosera` steps 3 and 4, which are the
bitmap mode setup and the scanline writer.

## 320x240 on the Xosera card, 2026-12-26

The same register-resident kernel as the console run, with a pixel write in
place of a character write. `src/mandel_gfx.z80`, built by
`../build.sh`, run on the board.

| | |
|---|---:|
| picture | 320 x 240, 76,800 pixels |
| view | x from -2.2 to 0.8, y from -1.2 to 1.2 |
| iteration cap | 60 |
| iterations | 1,308,048 |
| time | 300.5 s |
| per iteration | 229.8 us |
| per pixel | 17.03 iterations, 3.91 ms |

**229.8 us an iteration against the 230.0 us measured on the console version**,
which is two independent runs of the same arithmetic agreeing to 0.1 percent.
They share no output code: one writes characters through BDOS, the other
streams 160-word rows to video memory. So the per-iteration cost really is the
command-word protocol and the chip, and the video path adds nothing
measurable: clearing the frame and blitting 240 rows is 38,400 words either
way, and it disappears into a 300 second render.

The software-float path has not been run at this size yet. At the 543 us an
iteration measured on the console version it would come to roughly twelve
minutes, but that is an extrapolation and the iteration count would differ
slightly, because software rounds to single precision every operation where
the card keeps 80 bits. It is worth measuring rather than assuming.

## 320x240, both paths, measured on the board 2026-12-26

The matched pair: `MANDFPU` and `MANDSW`, same window, same iteration limit,
same palette, drawn through the same video calls.

| | iterations | time | per iteration |
|---|---:|---:|---:|
| MC68882 | 1,308,048 | 300.5 s | 229.7 us |
| Software float | 1,306,486 | 682.3 s | 522.2 us |

**2.27x.** Five minutes against eleven and a half.

The card's 229.7 us an iteration matches the console kernel's 230.0 us
through entirely different output code, so two runs on different programs
agree to a tenth of a percent. That says the per-iteration cost is the
command-word protocol plus the chip, and that streaming 38,400 words to
video does not show up against it.

2.27x is the low end of what this card does, and the reason is in
`docs/writing-fast-code.md`: the iteration is four multiplies
and four adds, which is the arithmetic the card has least advantage in. The
Clifford attractor, four transcendentals a point, gets 10.8x on the same
board.

## The two runs did not do the same work

Software did **1,562 fewer iterations**, 0.12 percent. That is the precision
difference arriving as a number rather than an argument: the chip holds its
working values in 80-bit extended registers while software float works in
32-bit single, so a point sitting close to the boundary escapes under one
and not the other.

`src/precision_check.py` computes the same picture twice on a desktop, at
64 bits of mantissa and at 24, and predicts what the board should report:

| | predicted | measured | apart |
|---|---:|---:|---:|
| MC68882, 80-bit | 1,308,035 | 1,308,048 | 13, or 0.001% |
| software, 32-bit | 1,306,950 | 1,306,486 | 464, or 0.036% |

**The FPU side agrees to thirteen iterations in 1.3 million.** That is the
hardware confirming, by itself, that the chip computes in extended precision
throughout and not in the precision of the operands it was handed. Nothing
else in this project pins that down so tightly.

The software side is 0.036 percent out, which is small but is not
measurement noise over 1.3 million iterations. The likeliest reason is that
z88dk's `math32` does not round exactly the way IEEE single-precision
round-to-nearest does, so it is not quite the 24-bit reference the desktop
computed. Worth knowing before quoting that side of any comparison to better
than about a tenth of a percent; it does not affect the timing, which is what
the comparison is for.

63 pixels of 76,800 differ, 0.08 percent, every one of them on a boundary
where neighbouring pixels already disagree and none in a flat area. Compare
the two pictures by how much they differ and where, never by whether they
are identical.

## Deep zoom, double precision, measured on the board 2026-12-27

`src/mandel_deep.z80`, the same register-resident kernel as
`mandel_gfx.z80` with its three operand loads widened from single to double.
Centre -0.743643887037151 + 0.131825904205330i, width 1.4e-06, which is a
zoom of about two million, 320x240 at up to 500 iterations a pixel.

Stopped with Escape after four rows:

| | |
|---|---:|
| Rows | 4 |
| Iterations | 593,301 |
| Average iterations a pixel | 464 of 500 |
| Time | 131.5 s |
| **Per iteration** | **222 us** |
| Per row | 32.9 s |
| **A whole frame** | **about 2.2 hours** |

222 us an iteration against the 203 us the step benchmark measured is the
same figure: that benchmark's step is twelve command words and a condition
read, this kernel's is thirteen and a read, and 203 x 14/13 is 219. Two
programs written independently, agreeing to within two per cent.

### What software would do with the same view

At 476 us a step, measured, the same frame in software 32-bit float is about
4.7 hours. It would also be **wrong**: at this width single precision cannot
tell one pixel from the next anywhere on the row, so what it draws is flat
blocks. `test/check_deep.py` reports that alongside the pixel check, and
refuses to be impressed by a view that is not deep enough to show it.

There is no software double on this machine to compare against, so no ratio
is quoted for like against like, and none should be.

### Two faults the first deep run on the board found

**The clock read four rows as 0.4 seconds.** The shallow version timed a
whole row at a time, which is right when a row takes a second and a quarter,
and the card's timer goes round every 6.5536 seconds. At 500 iterations a row
is thirty-three seconds and wraps five times. `TICKADD` now accumulates
differences every 32 pixels, which at this depth is under two seconds
between readings.

**The banner said 60 iterations**, because it was the shallow version's
fixed text. It prints `MAXITER` now, so the two builds cannot be confused on
screen. The progress dot was every sixteen rows, which at this depth is nine
minutes of apparent silence; it is every row now.

### How it was checked

`./build.sh deepsim` renders three rows and compares **every pixel** against
the same arithmetic done in Python double: 960 of 960 correct. Rebuilt with
the coordinate loads back at single precision, all 960 are wrong, which is
the demo's own claim tested rather than asserted.

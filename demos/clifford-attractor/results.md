# clifford-attractor - results

All measured on the board on 2026-12-26, against the Xosera timer. Parameters
a = -1.4, b = 1.6, c = 1.0, d = 0.7, started from x = y = 0.

## Points per second

| | points | time | per point | points a second |
|---|---:|---:|---:|---:|
| software float, arithmetic only | 4,000 | 20.99 s | 5,249 us | 190 |
| MC68882, arithmetic only | 200,000 | 97.05 s | 485 us | 2,061 |
| MC68882, with the density plot | 200,000 | 123.46 s | 617 us | 1,620 |

**The card is 10.8x faster on the arithmetic.** The two arithmetic figures are
of the same thing: the software path does not plot, so the card's path was
built with its plotting compiled out as well (`./build.sh noplot`). Comparing
a version that draws against one that does not would have flattered the card.

The software count is smaller because 200,000 points at that speed is 17
minutes. Points a second is a rate, so the counts do not have to match.

## Where the time goes

Software, per point, from the per-operation figures measured earlier in
`docs/performance.md`:

| | |
|---|---:|
| 4 transcendentals at 1,131 us | 4,524 us |
| 4 multiplies at 63.7 us | 255 us |
| 2 adds at 30.7 us | 61 us |
| predicted | 4,840 us |
| measured | 5,249 us |

The remaining 409 us is the C loop and the calls into the float library,
which is fair: the comparison is against C written the way anyone would
write it, because the FPU path is hand assembly only so that the recurrence
can stay in FP0 to FP7, which no compiler calling convention will do.

The card, per point: 22 command words and 2 transfers in 485 us, so about
20 us each. That is the protocol, not the chip. The four transcendentals
themselves are roughly 17 us each on silicon, about 70 us of the 485.

**This is why it is 10.8x and not the 20 to 30x the spec guessed at.** The
chip is 7.9x faster than software on a single cosine and the recurrence never
leaves its registers, but every one of the 22 command words still costs a
fixed toll to get across the 8-bit bus. The arithmetic is nearly free; the
talking is not.

## The density plot costs 132 us a point

617 us with plotting against 485 us without. That is the read-modify-write of
one pixel through video memory: the density buffer cannot live in Z180 RAM,
since 320 x 240 bytes is more than the whole TPA, so each hit is a read and a
write through the card's separate read and write addresses.

It is 21 percent of the run, which is worth knowing but not worth fixing
here. Xosera has pixel-address registers that would do the addressing on the
card; the library does not use them yet.

## What had to be got right

The picture was wrong three times before it was right, and none of the faults
were in the arithmetic.

**A regular grid of blocks.** The pixel mapping multiplied by a fraction, and
to avoid needing 24 bits it halved the value as it went and added the pieces
up. That throws away the input's low bits before they can contribute: 401
input values collapsed to 201 outputs, so 119 of the 320 columns and 69 of
the 240 rows could never be drawn, at even spacings. `./build.sh cover` now
runs the real routine over every input it can be given and counts the
columns and rows that come out. A model of the routine would not have caught
it, because a model written to match the code agrees with the code whether
the code is right or wrong.

**One flat shade of blue.** 200,000 points over roughly 30,000 pixels
averages about seven hits each, and a linear colour ramp puts that in its
first three percent. The ramp is logarithmic now.

**A time of 4.5 seconds for a run that took two minutes.** The Xosera timer
is 16 bits of 0.1 ms and rolls over every 6.55 seconds. The comment above
the code said to time each batch separately for exactly that reason, and the
code took one difference across the whole run.

**And two runs that stopped partway with no message**, at 74,000 and 65,000
points. Not the FPU, not the attractor, not the card: CP/M's print-string
call polls the keyboard as it prints and aborts the program on a Ctrl-C,
warm-booting silently. A two-minute run printing 200 progress dots gives it
200 chances to decide the run is over. Output goes through the direct console
call now, which does no polling, and the run completes. See
`README.md`.

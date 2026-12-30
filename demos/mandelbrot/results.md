# Mandelbrot results

I measured everything here on the board with the Xosera timer, unless noted.

I timed the software versions again on 2026-12-29, using the 29 December 2026 build of z88dk with the Z180's hardware multiply turned on. The first ones didn't use the multiply, which made the card look faster than it should.

## 320x240

The card was measured on 2026-12-26. The view is x from -2.2 to 0.8 and y from -1.2 to 1.2, with a limit of 60 iterations. `MANDFPU` and `MANDSW` use the same palette and video code.

| | Iterations | Time | Per iteration |
|---|---:|---:|---:|
| MC68882 | 1,308,048 | 300.5 s | 229.7 us |
| software float | 1,306,485 | 553.9 s | 424.0 us |
| software float, first build | 1,306,486 | 682.3 s | 522.2 us |

The card is 1.84 times faster. That's a much smaller gain than the attractor gets, because each iteration is all multiplies and adds, and those are quick in software.

The card's version averages 17.03 iterations and 3.91 ms per pixel. Writing to the screen takes too little time to show up in the total.

## 78x30 text version

First measured 2026-12-26 with `src/mandel_fpu.z80` and `src/mandel_sw.c`, also with a limit of 60 iterations. Printing isn't included in the times.

| | Software float, first build | Software float | MC68882 | Card against software |
|---|---:|---:|---:|---|
| whole picture | 21.82 s | 17.7 s | 9.29 s | 1.9x faster |
| per iteration | 543 us | 440 us | 230 us | |
| iterations | 40,201 | 40,183 | 40,428 | |

The picture is 2,340 pixels, so the card averages 17.3 iterations and 4.0 ms for each one.

My first estimate for the card was 6 to 8 times faster, based on simulator timings that left out the chip's execution time. The first real run came out at 324 us per iteration, or 1.67 times faster than the first software build. Fixing the driver's busy check (F8 in [known-issues.md](../../docs/known-issues.md)) brought that down to 230 us. About 96 us of it is port accesses and 29 us is the chip finishing its work.

## Differences between the two pictures

The two versions don't draw exactly the same thing. The card keeps zr and zi at 80 bits, and software rounds to 32 bits after every operation, so points close to the edge of the set can go either way. In the text version, software draws `=++**@#*#%@#@@@@` along part of the real axis where the card draws `@@@@@@@@@@@@@@@@`.

`src/precision_check.py` calculates the 320x240 picture on a desktop at both precisions. This is how its iteration counts compare with the board, using the first software build:

| | Predicted | Measured | Difference |
|---|---:|---:|---:|
| MC68882 | 1,308,035 | 1,308,048 | 13 (0.001%) |
| software float | 1,306,950 | 1,306,486 | 464 (0.036%) |

In the desktop calculation, 63 of the 76,800 pixels come out different between the two precisions, and they're all on the edge of the set. The software count is further from its prediction, probably because `math32` doesn't round exactly the way IEEE single precision does.

## Deep zoom

Measured 2026-12-27 with an early version of `src/mandel_deep.z80`. The view is centered on -0.743643887037151 + 0.131825904205330i with a width of 1.4e-06, about two million times magnification. The limit is 500 iterations. I stopped it after four rows:

| | |
|---|---:|
| rows | 4 |
| iterations | 593,301 |
| average per pixel | 464 of 500 |
| time | 131.5 s |
| per iteration | 222 us |
| per row | 32.9 s |
| estimated for the whole frame | about 2.2 hours |

Changing the view and adding boundary tracing got a frame down to 13 minutes 8 seconds. Those times are in [performance.md](../../docs/performance.md).

I estimate software float would take about 4.7 hours for the original view, at the 476 us per iteration I measured with the first software build. The picture would be useless anyway, because 32-bit float can't tell neighboring pixels apart at this scale. z88dk doesn't have a software `double` that works on CP/M, so I can't give a speedup.

Running it on the board turned up two bugs. The timer wrapped five times per row, so the program reported 0.4 seconds for four rows. It now reads the timer every 32 pixels. The banner also still said 60 iterations, which was left over from the other version.

`./build.sh deepsim` checks three rows against the same calculation in Python, and all 960 pixels matched. When I tried it with the coordinates loaded in single precision, all 960 were wrong.

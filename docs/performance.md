# Performance

I measured these on the first board, with the Z180 at 18.432 MHz and the FPU at 25 MHz, using the 0.1 ms timer on the Xosera card. The software figures are for z88dk's `math32`. Anything simulated is marked.

I timed the software three ways:

| Column | z88dk version | Uses the Z180's hardware multiply |
|---|---|---|
| new | daily build, 29 December 2026 | yes |
| 2.4 | 2.4 | yes |
| 2.4, plain Z80 | 2.4 | no |

The last one is what I first published. It made the card look better than it should, because the software wasn't using everything the Z180 has. To build a program with the multiply, add `-clib=z180` to the `zcc` line. The demo build scripts now do this.

The speedups below compare the card with the "new" column.

## 32-bit operations from C

| | Software, new | Software, 2.4 | Software, 2.4, plain Z80 | Card | Card against new |
|---|---:|---:|---:|---:|---|
| add | 29.1 us | 30.6 us | 30.7 us | 182.9 us | 6.3x slower |
| multiply | 58.5 us | 53.1 us | 63.7 us | 183.0 us | 3.1x slower |
| divide | 242.4 us | 574.5 us | 944.8 us | 182.4 us | 1.3x faster |
| square root | 626.8 us | 633.3 us | 1257.3 us | 137.4 us | 4.6x faster |
| cosine | 747.8 us | 739.8 us | 1130.7 us | 143.8 us | 5.2x faster |

```
  software   add     |##                                    29 us
  (new)      divide  |#############                        242 us
             sqrt    |##################################   627 us
             cosine  |######################################## 748 us
  card       add     |##########                           183 us
             divide  |##########                           182 us
             sqrt    |#######                              137 us
             cosine  |########                             144 us
```

The new z88dk divides more than twice as fast as 2.4, so the card is now only a little ahead there. The card's own divide takes the same time as before.

The card's times are all close together because most of each one is spent moving numbers over the bus. The add itself takes the chip about 2 us.

## 64-bit operations from C (simulated)

| | |
|---|---:|
| add, subtract, multiply, divide | 394 us |
| comparison | 306 us |
| square root, cosine and similar | 280 us |

The simulator doesn't count the chip's own execution time, so expect the real figures to be higher. More than half the time for an add goes on converting between the compiler's number format and the chip's. I have no software figure for comparison because z88dk doesn't have a 64-bit float library that works on CP/M.

## Demos

| | Software, new | Software, 2.4 | Software, 2.4, plain Z80 | Card | Card against new |
|---|---:|---:|---:|---:|---|
| Clifford attractor, without plotting | 282 points/s | 286 points/s | 190 points/s | 2,061 points/s | 7.3x |
| Mandelbrot, 320x240, 60 iterations | 553.9 s | 542.8 s | 682.3 s | 300.5 s | 1.84x |
| Mandelbrot, 78x30 text | 17.7 s | 17.3 s | 21.82 s | 9.29 s | 1.9x |
| Rotating solid, 80 faces | 3.7 frames/s | 3.4 frames/s | 2.50 frames/s | 5.38 frames/s | 1.5x |

It takes around 18 to 20 us to get a command to the chip, whichever command it is. The attractor does four sines and cosines per point, so it gets a lot of work out of each command. The Mandelbrot loop is all adds and multiplies and gains much less. Each demo's `results.md` goes into more detail.

## Deep zoom

These are times for one frame of the Mandelbrot at about two million times magnification, 320x240 with a limit of 500 iterations, on the card:

| | Time per frame |
|---|---:|
| first version | about 2 h 20 min |
| different view | 31 min |
| with boundary tracing | 13 min 8 s |

## Accuracy

The chip calculates in 80-bit precision, so its results won't match software float exactly. As a check, I compared the iteration count for the 320x240 Mandelbrot with a desktop calculation at the same precision. The board did 1,308,048 and the desktop predicted 1,308,035.

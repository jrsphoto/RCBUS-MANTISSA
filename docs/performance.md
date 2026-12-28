# Performance

I measured these on the first board, with the Z180 at 18.432 MHz and the FPU at 25 MHz, using the 0.1 ms timer on the Xosera card. The software figures are for z88dk's `math32`. Anything simulated is marked.

## 32-bit operations from C

| | Software | Card | |
|---|---:|---:|---|
| add | 30.7 us | 182.9 us | 6.0x slower |
| multiply | 63.7 us | 183.0 us | 2.9x slower |
| divide | 944.8 us | 182.4 us | 5.2x faster |
| square root | 1257.3 us | 137.4 us | 9.2x faster |
| cosine | 1130.7 us | 143.8 us | 7.9x faster |

```
  software   add     |#                                     31 us
             divide  |##############################       945 us
             sqrt    |######################################## 1257 us
  card       add     |######                               183 us
             divide  |######                               182 us
             sqrt    |####                                 137 us
```

The card's times are all close together because most of each one is spent moving numbers over the bus. The add itself takes the chip about 2 us.

## 64-bit operations from C (simulated)

| | |
|---|---:|
| add, subtract, multiply, divide | 394 us |
| comparison | 306 us |
| square root, cosine and similar | 280 us |

The simulator doesn't count the chip's own execution time, so expect the real figures to be higher. More than half the time for an add goes on converting between the compiler's number format and the chip's. I have no software figure for comparison because z88dk doesn't have a 64-bit float library that works on CP/M.

## Demos

| | Software | Card | |
|---|---:|---:|---|
| Clifford attractor, without plotting | 190 points/s | 2,061 points/s | 10.8x |
| Mandelbrot, 320x240, 60 iterations | 682.3 s | 300.5 s | 2.27x |
| Mandelbrot, 78x30 text | 21.82 s | 9.29 s | 2.35x |
| Rotating solid, 80 faces | 2.50 frames/s | 5.38 frames/s | 2.2x |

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

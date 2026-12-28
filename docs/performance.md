# Performance

Everything here was measured on the first board unless it says simulated: Z180 at 18.432 MHz, FPU at 25 MHz, timed with the Xosera card's 0.1 ms timer. Software means z88dk's `math32`.

## One operation from C, 32-bit

| | Software | This card | |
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

The card costs about the same whatever you ask, because nearly all of it is moving numbers. The chip itself does an add in about 2 us.

## One operation from C, 64-bit (simulated)

| | |
|---|---:|
| add, subtract, multiply, divide | 394 us |
| comparison | 306 us |
| square root, cosine and the rest | 280 us |

Real figures will be higher, since the simulator charges nothing for the chip's own time. More than half of an add is converting between the compiler's number format and the chip's. There is nothing to compare with: z88dk has no 64-bit software float that works on CP/M.

## Whole programs

| | Software | This card | |
|---|---:|---:|---|
| Clifford attractor, arithmetic only | 190 points/s | 2,061 points/s | 10.8x |
| Mandelbrot, 320x240, 60 iterations | 682.3 s | 300.5 s | 2.27x |
| Mandelbrot, 78x30 in text | 21.82 s | 9.29 s | 2.35x |
| Rotating solid, 80 faces | 2.50 frames/s | 5.38 frames/s | 2.2x |

The demos' `results.md` files have the detail.

**Why they differ so much.** Every command costs roughly 18 to 20 us to deliver, whether it is an add or a cosine. An add buys almost nothing for that; a cosine buys a great deal.

## Deep zoom

The Mandelbrot at about two million times magnification, 320x240, 500 iterations, card only:

| | A frame |
|---|---:|
| first version | about 2 h 20 min |
| a better choice of view | 31 min |
| boundary tracing added | **13 min 8 s** |

## Accuracy

The chip works in 80 bits throughout. On the Mandelbrot it did 1,308,048 iterations where a desktop calculation at the same precision predicts 1,308,035. So answers will not match software float exactly, and the card's are the closer ones.

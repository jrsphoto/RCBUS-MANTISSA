# Rotating solid results

I measured these on the board, running the card's version for 45 seconds on 2026-12-27 and the software version for 22 seconds on 2026-12-29. The software version was built with the 29 December 2026 build of z88dk with the Z180's hardware multiply turned on. Both use the same drawing code (`cube3d_vid.asm`), so only the math differs.

## The solid

It has 42 corners and 80 faces, and 40 of the faces are drawn in each frame.

| | Software float | MC68882 | |
|---|---:|---:|---|
| frames per second | 3.7 | 5.38 | 1.5x |
| ms per frame | 273 | 186 | |
| frames in the run | 80 in 21.8 s | 241 in 44.8 s | |

I first published 2.50 frames per second for software and a speedup of 2.2. That build used z88dk 2.4 without the Z180's multiply.

The time in each frame, in ms:

| | Software float | MC68882 | |
|---|---:|---:|---|
| rotate and project 42 corners | 52 | 37 | 1.4x |
| shade and fill 80 faces | 217 | 147 | 1.5x |
| filling only | 91 | 91 | same code |
| shading only | 126 | 55 | 2.3x |
| trig, overlay and loop | 3 | 2 | |

Rotation and shading together drop from 178 ms to 92, which is 1.9 times faster. Filling the faces takes 91 ms either way and is now half of each frame, so the frame rate doesn't improve by as much.

Shading gains the most because each visible face needs a square root and a divide.

## The wireframe cube

| | Software float |
|---|---:|
| frames per second | 13.3 |
| ms per frame | 75 |

I didn't write a version of this for the card, because most of each frame goes on drawing the lines. I wrote the cube to test the video code.

## Why the card's version is in assembly

An add or multiply through the C library is slower with the card than without it. A register-to-register operation takes 17.7 us, and the same operation from C takes 183 us because the numbers have to be moved.

The assembly version keeps the sines and cosines in FP4 to FP7 for the whole frame. Its face loop has two parts, so a face that points away costs six loads and ten operations and never gets as far as the square root.

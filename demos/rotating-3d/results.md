# Rotating solid results

I measured these on the board on 2026-12-27, running each version for 45 seconds. Both use the same drawing code (`cube3d_vid.asm`), so only the math differs.

## The solid

It has 42 corners and 80 faces, and 40 of the faces are drawn in each frame.

| | Software float | MC68882 | |
|---|---:|---:|---|
| frames per second | 2.50 | 5.38 | 2.2x |
| ms per frame | 400 | 186 | |
| frames in the run | 112 in 44.8 s | 241 in 44.8 s | |

The time in each frame, in ms:

| | Software float | MC68882 | |
|---|---:|---:|---|
| rotate and project 42 corners | 95 | 37 | 2.6x |
| shade and fill 80 faces | 300 | 147 | 2.0x |
| filling only | 91 | 91 | same code |
| shading only | 208 | 55 | 3.8x |
| trig, overlay and loop | 4 | 2 | |

Rotation and shading together drop from 303 ms to 92, which is 3.3 times faster. Filling the faces takes 91 ms either way and is now half of each frame, so the frame rate doesn't improve by as much.

Shading gains the most because each visible face needs a square root and a divide.

## The wireframe cube

| | Software float |
|---|---:|
| frames per second | 11.8 |
| ms per frame | 84.3 |

I didn't write a version of this for the card. The math takes about 2 ms and drawing the lines takes 80, so it wouldn't look any different. I wrote the cube to test the video code.

## Why the card's version is in assembly

An add or multiply through the C library is slower with the card than without it. A register-to-register operation takes 17.7 us, and the same operation from C takes 183 us because the numbers have to be moved.

The assembly version keeps the sines and cosines in FP4 to FP7 for the whole frame. Its face loop has two parts, so a face that points away costs six loads and ten operations and never gets as far as the square root.

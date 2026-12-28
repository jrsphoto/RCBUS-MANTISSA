# Rotating 3D: frames a second, both paths

Measured on the board on 2026-12-27, each path run for 45 seconds and the
figures taken from the program's own report. The two programs share
`cube3d_vid.asm` unchanged, so everything per-pixel is identical and what
differs between them is only how the sums are done.

## The flat-shaded solid: 42 vertices, 80 faces, 40 of them drawn

|  | software float | MC68882 | |
|---|---:|---:|---|
| frames a second | 2.50 | **5.38** | 2.2x |
| ms a frame | 400 | **186** | |
| frames in the run | 112 in 44.8 s | 241 in 44.8 s | |

Where each frame goes:

| Per frame, ms | software | MC68882 | |
|---|---:|---:|---|
| rotate and project 42 vertices | 95 | 37 | 2.6x |
| shade and fill 80 faces | 300 | 147 | 2.0x |
| of which, filling them | 91 | 91 | the same code |
| so the shading arithmetic | 208 | 55 | **3.8x** |
| trig, overlay, loop | 4 | 2 | |

Taking the two arithmetic rows together, **303 ms becomes 92: 3.3x**. The
filling is untouched at 91 ms, and it is now half the frame, so the whole
frame improves by less than the arithmetic does. That is the expected shape
of the result and `docs/performance.md` predicted 2.2x on the
frame before any of it was written.

## The wireframe cube: 8 vertices, 12 edges

| | software float |
|---|---:|
| frames a second | 11.8 |
| ms a frame | 84.3 |

No FPU version. Eight corners is about 2 ms of arithmetic against 80 ms of
line drawing, so there is nothing for the card to win back; the cube was
written to prove the buffering and the blitter, and it did.

## What the card is and is not good for here

Nothing in the solid's figures contradicts the per-operation measurements in
`docs/writing-fast-code.md`: through the math library this card's
add is 6.0x slower than software and its multiply 2.9x slower, and a rotation
is mostly adds and multiplies. The 3.3x above comes from not moving the
numbers, not from the arithmetic being quick:

- a register-to-register operation is 17.7 us, against 183 us for the same
  operation with its operands in memory
- so the FPU path is hand assembly with the frame's trig resident in FP4 to
  FP7 for the whole vertex loop, and a working set of four
- the face loop is split in two, so a face pointing away costs six loads and
  ten operations and never pays for the square root

The shading row is the clearest single result: 208 ms to 55. A visible face
needs a square root and a divide, which are the two things this card is
fastest at, 9.2x and 5.2x respectively.

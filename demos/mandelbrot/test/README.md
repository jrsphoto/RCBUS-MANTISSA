# Timing one Mandelbrot step

These two programs measure how long one iteration takes. Run them on the real board. The simulator will run them too, but it leaves out the chip's execution time and makes the card look about 1.7 times faster than it is.

| File | Measures |
|---|---|
| `step_bench.asm`, `step_bench.c` | the time per step with three ways of driving the chip |
| `sw_compare.asm`, `sw_compare.c` | the card against 32-bit software float, and where the card's time goes |
| `points.h` | five points that stay inside the set for more than 25,000 steps |

Use the points in `points.h` for any timing loop. If a point escapes, z goes to infinity, and the chip handles infinity faster than ordinary numbers.

`step_bench` also times the bus by reading and writing control registers outside the normal protocol. That leaves the chip in a bad state, so those two tests run last and call `cl_start` afterwards. When I had them in the middle, the next test reported every point escaping on its first step.

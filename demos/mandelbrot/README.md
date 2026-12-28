# Mandelbrot

This draws the Mandelbrot set at 320x240. The whole set at 60 iterations takes 300.5 seconds with the card and 682.3 seconds in software float. There's more in [results.md](results.md).

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh` | `MANDFPU.COM` | the whole set, using the card |
| `./build.sh swgfx` | `MANDSW.COM` | the same picture in software float |
| `./build.sh deep` | `MANDEEP.COM` | deep zoom, drawn coarse first |
| `./build.sh trace` | `MANDTR.COM` | deep zoom using boundary tracing, 13 minutes 8 seconds |
| `./build.sh sw` | `MANDSWC.COM` | small text-mode version in software float |

The `sim`, `deepsim` and `tracesim` options check a few rows in the simulator.

There's no software version of the deep zoom. It's magnified about two million times, and at that scale neighboring pixels have the same coordinates in 32-bit float, so you'd only get flat blocks.

## Register use

| Register | Contents |
|---|---|
| FP0, FP1 | zr, zi |
| FP2, FP3 | cr, ci |
| FP4 | zr squared, then the magnitude, then the new zr |
| FP5 | zi squared |
| FP6 | 4.0, the escape limit |
| FP7 | distance between pixels |

Each iteration is thirteen commands and one condition test, and no numbers go over the bus inside the loop. The test has to come right after its comparison because the next calculation overwrites the result.

# Mandelbrot

The same picture computed two ways, at 320x240. Full figures are in [results.md](results.md).

| | Card | Software float |
|---|---:|---:|
| Whole set, 60 iterations | 300.5 s | 682.3 s |

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh` | `MANDFPU.COM` | the whole set, on the card |
| `./build.sh swgfx` | `MANDSW.COM` | the same picture in software float |
| `./build.sh deep` | `MANDEEP.COM` | deep zoom, about two million times in, coarse first and then finer |
| `./build.sh trace` | `MANDTR.COM` | the deep zoom by boundary tracing, 13 minutes 8 seconds a frame |
| `./build.sh sw` | `MANDSWC.COM` | small text-mode software version |

`sim`, `deepsim` and `tracesim` check a few rows in the simulator.

The deep zoom is the one software cannot match. At that depth 32-bit float cannot tell one pixel from the next, so it would draw flat blocks.

## How the card's version works

Nothing crosses the bus inside the loop except commands. The whole calculation stays in the chip:

| Register | Holds |
|---|---|
| FP0, FP1 | zr, zi |
| FP2, FP3 | cr, ci |
| FP4 | zr squared, then the magnitude, then the new zr |
| FP5 | zi squared |
| FP6 | 4.0, the escape limit |
| FP7 | the x step from one pixel to the next |

Each pass is thirteen commands and one yes-or-no question to the chip. The escape test has to be asked straight after its comparison, because every later sum overwrites the answer.

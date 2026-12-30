# Demos

The demos need a Xosera video card at port `$A0` and the FPU at `$40`. There's a version of each one that uses software float, for comparison.

| Demo | With the card | Software float | Speedup |
|---|---|---|---|
| [Mandelbrot](mandelbrot/README.md) | `./build.sh` makes `MANDFPU.COM` | `./build.sh swgfx` makes `MANDSW.COM` | 1.84x |
| [Clifford attractor](clifford-attractor/README.md) | `./build.sh` makes `CLIFFPU.COM` | `./build.sh sw` makes `CLIFSW.COM` | 7.3x |
| [Rotating solid](rotating-3d/README.md) | `./build.sh solidfpu` makes `SOLIDFPU.COM` | `./build.sh solid` makes `SOLIDSW.COM` | 1.5x |

The speedups are against the 29 December 2026 build of z88dk with the Z180's hardware multiply turned on. The build scripts turn the multiply on. With z88dk 2.4 the speedups are similar. [performance.md](../docs/performance.md) has the figures for both.

<!-- PHOTOS: one of each demo on screen goes here (images/) -->

Press Escape to stop a demo. It restores the console and prints its timings up to that point.

## Printing from long-running programs

BDOS functions 2 and 9 check the keyboard while they print, and they'll end your program without a message if they see a Ctrl-C. I lost two attractor runs that way and thought the program was crashing. The demos use function 6, which doesn't do that. With E = `$FF`, it also reads a key without waiting, so they use it to check for Escape.

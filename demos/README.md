# Demos

All three draw on a Xosera video card at port `$A0`, with the FPU at `$40`. Each has a version for the card and a version in software float, so the two can be compared.

| Demo | Build for the card | Build in software | Measured |
|---|---|---|---|
| [Mandelbrot](mandelbrot/README.md) | `./build.sh` makes `MANDFPU.COM` | `./build.sh swgfx` makes `MANDSW.COM` | 2.27x |
| [Clifford attractor](clifford-attractor/README.md) | `./build.sh` makes `CLIFFPU.COM` | `./build.sh sw` makes `CLIFSW.COM` | 10.8x |
| [Rotating solid](rotating-3d/README.md) | `./build.sh solidfpu` makes `SOLIDFPU.COM` | `./build.sh solid` makes `SOLIDSW.COM` | 2.2x |

<!-- PHOTOS: one of each demo on screen goes here (images/) -->

**Escape** stops any of them, puts the screen back and prints the figures so far.

## Printing from a program that runs for a long time

Use BDOS function 6 for anything a long run prints. Functions 2 and 9 check the keyboard while they print and end the program without a word if they see a Ctrl-C. That looks exactly like a crash in your own code. Function 6 with E = `$FF` also reads a key without waiting, which is how the demos offer Escape.

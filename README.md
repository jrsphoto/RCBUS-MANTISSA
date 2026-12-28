# MANTISSA: a hardware floating-point card for RCBus

MANTISSA puts a Motorola **MC68882** floating-point chip on an 80-pin RCBus card, for Z180 systems running CP/M under RomWBW. The chip was made to sit beside a 68020 or 68030. Here a single GAL makes it look like 32 ordinary I/O ports.

> ## The PCB layout currently has an error. Do not order boards yet.
>
> The KiCad files in this repository are part way through a change (two resistor packs, RN1 and RN2, being merged into one) and the board has shorts and missing connections. It is being fixed. The Gerbers in `hardware/fabrication` were made from an earlier layout and do not match the current KiCad files. Please wait until this note is gone before having boards made from either.

<!-- PHOTO: assembled card, whole board, goes here (images/card.jpg) -->

## What it does

- Eight 80-bit registers, with add, subtract, multiply, divide, square root, trigonometry, logs and exponentials in hardware
- Works from C: `float` and `double` in z88dk go through the card
- Works from Z180 assembly, which is where it is fastest
- Runs from its own 25 MHz oscillator and holds the Z180 with `/WAIT` until each byte is ready
- Eight switch-selectable base addresses, 32 ports each, normally `$40` to `$5F`
- An empty FPU socket does not hang the machine

## How fast it is

Measured on the real board, against z88dk's `math32` software float, on an 18.432 MHz Z180:

| One operation from C, `float` | Software | This card | |
|---|---:|---:|---|
| square root | 1257 us | 137 us | **9.2x faster** |
| cosine | 1131 us | 144 us | **7.9x faster** |
| divide | 945 us | 182 us | **5.2x faster** |
| multiply | 64 us | 183 us | 2.9x slower |
| add | 31 us | 183 us | 6.0x slower |

Adds and multiplies are slower because moving the numbers over an 8-bit bus costs more than the sum. Code that keeps its numbers inside the chip avoids that:

| Whole program | Card compared with software |
|---|---|
| Clifford attractor, four sines and cosines a point | **10.8x** faster |
| Mandelbrot, 320x240 | **2.27x** faster |
| Rotating lit solid, 80 faces | **2.2x** the frame rate |

[docs/performance.md](docs/performance.md) has the full figures and [docs/writing-fast-code.md](docs/writing-fast-code.md) says how to get the most from it.

## Status

| Part | State |
|---|---|
| First board | Built and working; passes all 28 tests in `fpu_diag` |
| Current PCB layout | **Has an error, being fixed. See the note above** |
| GAL program | Working on the board |
| Driver | Working |
| C math library | Working, except `pow`, `floor`, `ceil` and printing with `%f`, which are not written yet |
| Demos | Three, all run on the board |

## Try it

You need [z88dk](https://github.com/z88dk/z88dk) (2.4 was used here) on Linux or something like it.

```
cd software/examples/hello
./build.sh
```

That makes `build/HELLO.COM`. Copy it to the CP/M machine and run it. With no card you can still run everything, using the [simulator](simulator/README.md).

## Where things are

| Folder | |
|---|---|
| [hardware](hardware/README.md) | KiCad project, schematic PDF, GAL program, fabrication files |
| [software](software/README.md) | driver, C math library, Xosera video library, diagnostic, starter program |
| [demos](demos/README.md) | Mandelbrot, Clifford attractor, rotating solid |
| [simulator](simulator/README.md) | runs the software with no card fitted |
| [docs](docs/README.md) | how the card works, building it, programming it |

## Licence

- Everything outside `hardware` is under the [MIT licence](LICENSE).
- Everything in `hardware` is under the [CERN Open Hardware Licence v2, Permissive](hardware/LICENSE).

## Thanks

- [z88dk](https://github.com/z88dk/z88dk), the compiler, assembler and simulator underneath the software here
- [Xosera](https://github.com/XarkLabs/Xosera) by Xark, and [XOSERA_RCBUS](https://github.com/codesmythe/XOSERA_RCBUS), the video card the demos draw on
- [RomWBW](https://github.com/wwarthen/RomWBW), the firmware the machine runs

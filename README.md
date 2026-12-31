# MANTISSA

A floating-point card for 80-pin RCBus systems, built around the Motorola MC68882. It's meant for a Z180 running CP/M under RomWBW.

![3D view of the MANTISSA card](images/card-3d.png)

*3D view from KiCad, showing the current layout.*

<!-- PHOTO: assembled card, whole board, goes here (images/card.jpg) -->

The 68882 was designed as the math coprocessor for the 68020 and 68030, but it also has a mode that lets it sit on an 8-bit bus as a peripheral. That's how it's used here. A GAL handles the address decoding and bus timing, and the Z180 talks to the chip through 32 I/O ports, normally `$40` to `$5F`. A [DIP switch](https://github.com/jrsphoto/RCBUS-MANTISSA/blob/main/docs/build-guide.md#switches-and-jumpers) moves the address if necessary.

The FPU runs from its own 25 MHz oscillator and uses `/WAIT` to hold the Z180 until it's ready. You can leave the FPU socket empty and the machine will still boot.

C programs built with z88dk can use the card for `float` or `double`. There's also an assembly driver, which you'll want for anything speed-critical.

## Speed

These were timed on the real board with an 18.432 MHz Z180. The software column is z88dk's `math32`, from the 29 December 2026 daily build, using the Z180's hardware multiply.

| `float` operation, from C | Software | Card | |
|---|---:|---:|---|
| cosine | 748 us | 144 us | 5.2x faster |
| square root | 627 us | 137 us | 4.6x faster |
| divide | 242 us | 182 us | 1.3x faster |
| multiply | 59 us | 183 us | 3.1x slower |
| add | 29 us | 183 us | 6.3x slower |

The figures I first published here made the card look better than it should. I'd built the software side without the Z180's multiply, and z88dk's own divide has got a lot faster since version 2.4. The card's times haven't changed.

Yes, adding and multiplying from C is slower with the card. It takes longer to push the numbers across an 8-bit bus than it does to add them in software. The way around it is to load the numbers once and leave them in the FPU's registers for the whole calculation, which is what the demos do:

| Demo | Speedup over software |
|---|---:|
| Clifford attractor | 7.3x |
| Mandelbrot, 320x240 | 1.84x |
| Rotating solid, 80 faces | 1.5x |

There are more measurements in [performance.md](docs/performance.md), and some advice in [writing-fast-code.md](docs/writing-fast-code.md).

## What works so far

The first board works and passes all 28 tests in `fpu_diag`. The driver and all three demos have been run on it.

The files here are for a second, simpler layout that I haven't built yet. It uses the same circuit with one resistor pack instead of two, a smaller clock jumper and no spare header. It passes KiCad's checks. The [hardware page](hardware/README.md) lists the changes.

The C library in this repository still needs `pow`, `floor` and `ceil`. `printf` with `%f` doesn't link yet either, so you have to print scaled integers. The starter program shows how. The [newer library](#the-newer-c-library) has all of these.

## Building a program

You'll need [z88dk](https://github.com/z88dk/z88dk). I used version 2.4 on Linux.

```
cd software/examples/hello
./build.sh
```

Copy `build/HELLO.COM` to the CP/M machine and run it. If you don't have a card, the [simulator](simulator/README.md) will run it on a PC.

This uses the C library in [`software/mathlib`](software/mathlib/README.md). It works with an ordinary z88dk install.

### The newer C library

I'm also adding the card to z88dk itself. That version is quicker, has all of `math.h`, and can print and read floats with `printf` and `scanf`. I've [offered it to the z88dk project](https://github.com/z88dk/z88dk/pull/3488), and until they take it you have to build my copy of the compiler:

```
git clone --recursive -b mc68882-pr https://github.com/jrsphoto/z88dk.git
cd z88dk
./build.sh -s -f -z -p cpm
export PATH=$PWD/bin:$PATH ZCCCFG=$PWD/lib/config/
```

Then a program is just normal C:

```c
#include <stdio.h>
#include <math.h>

float x = 2.0;

int main(void)
{
    printf("%f %f\n", sqrt(x), sin(x));
    return 0;
}
```

```
zcc +cpm -clib=z180 --math-mc68882 prog.c -o PROG -create-app
```

It expects the card at port `$40`. For another address, add `-pragma-define:IO_MC68882_BASE_PORT=0x60` with your own number. If the card doesn't answer, that one result comes back as NaN and the library resets the FPU. `mc68882_timeouts()` tells you how many times that has happened.

These were timed on the same board as the table above:

| `float`, from C | Software | Newer library | |
|---|---:|---:|---|
| tangent | 1749 us | 57 us | 31x faster |
| power | 3081 us | 130 us | 24x faster |
| exponential | 1261 us | 57 us | 22x faster |
| logarithm | 1351 us | 61 us | 22x faster |
| cosine | 808 us | 53 us | 15x faster |
| square root | 624 us | 45 us | 14x faster |
| divide | 238 us | 71 us | 3.4x faster |
| multiply | 55 us | 66 us | 1.2x slower |
| add | 25 us | 66 us | 2.6x slower |

I also tried it in a real program, a satellite tracker that draws its map on a Xosera card. These are from the same source on the same machine, with only the library changed:

| Satellite tracker | `software/mathlib` | Newer library | |
|---|---:|---:|---|
| one orbit solution | 44.7 ms | 16.4 ms | 2.7x faster |
| working out the 90-minute track | 2561 ms | 952 ms | 2.7x faster |
| drawing a whole frame | 215 ms | 132 ms | 1.6x faster |

Which one to use:

| You want | Use |
|---|---|
| ordinary C with `float`, as fast as it will go | the newer library |
| to stay with the z88dk you already have | `software/mathlib` |
| `double` with more digits than `float` | `software/mathlib` |
| the fastest possible inner loop | the [assembly driver](software/README.md) |

It only works with z88dk's `sccz80` compiler, which is the default for CP/M. The [library's own notes](https://github.com/jrsphoto/z88dk/blob/mc68882-pr/libsrc/math/float/mc68882/readme.md) have the full list of timings.

## What's in the repository

| Folder | Contents |
|---|---|
| [hardware](hardware/README.md) | KiCad project, schematic PDF, GAL source and fabrication files |
| [software](software/README.md) | FPU driver, C library, Xosera video library, `fpu_diag` and the starter program |
| [demos](demos/README.md) | the three demos listed above, which need a Xosera video card |
| [simulator](simulator/README.md) | z88dk's Z180 simulator with the FPU and Xosera added |
| [docs](docs/README.md) | build guide, programming guide and an explanation of how the card works |

## License

The `hardware` folder is under [CERN-OHL-P v2](hardware/LICENSE). Everything else is [MIT](LICENSE).

## Credits

The software is built with [z88dk](https://github.com/z88dk/z88dk), and the simulator is a modified copy of its `ticks` program. The demos draw on [Xosera](https://github.com/XarkLabs/Xosera), Xark's FPGA video card, using the [RCBus version](https://github.com/codesmythe/XOSERA_RCBUS) by codesmythe. The machine itself runs [RomWBW](https://github.com/wwarthen/RomWBW).

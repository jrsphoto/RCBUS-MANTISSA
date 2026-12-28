# Rotating solid

A lit, flat-shaded solid with 42 corners and 80 faces, turning in real time.

| | Card | Software float |
|---|---:|---:|
| Frames a second | **5.38** | 2.50 |

Full figures are in [results.md](results.md).

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh solidfpu` | `SOLIDFPU.COM` | the solid, on the card |
| `./build.sh solid` | `SOLIDSW.COM` | the solid in software float |
| `./build.sh` | `CUBESW.COM` | a wireframe cube in software float |
| `./build.sh bench` | `SPANBNCH.COM` | times the drawing on its own |

`fpucheck` and `tri` are checks that run in the simulator.

## Why 80 faces

With a cube there is so little arithmetic that both versions are quick and look the same. With 500 faces both crawl. Around 80 the difference is easy to see. `src/gen_solid.py` makes the shape and writes it for both versions, so they cannot disagree about it.

## How the card's version works

The sines and cosines of the two angles stay in FP4 to FP7 for the whole frame, leaving four registers to work in. Faces pointing away are found early and skipped, before the square root the lighting needs.

It is assembly because a straight C version through the math library would be slower than software: a rotation is mostly adds and multiplies, and those only pay when the numbers stay in the chip.

# Rotating solid

A shaded solid with 42 corners and 80 faces, rotating in real time. It runs at 5.38 frames per second with the card and 2.50 in software float. There's more in [results.md](results.md).

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh solidfpu` | `SOLIDFPU.COM` | the solid, using the card |
| `./build.sh solid` | `SOLIDSW.COM` | the solid in software float |
| `./build.sh` | `CUBESW.COM` | a wireframe cube in software float |
| `./build.sh bench` | `SPANBNCH.COM` | times the drawing code |

The `fpucheck` and `tri` options run checks in the simulator.

I picked 80 faces because a cube is too simple to show a difference, and at 500 faces both versions crawl. `src/gen_solid.py` generates the shape for both programs.

## How it works

The sines and cosines of the two rotation angles stay in FP4 to FP7 for the whole frame, and FP0 to FP3 are used for the calculations. Faces that point away from the viewer are skipped before the square root that the lighting needs.

The card's version is written in assembly. Rotation is mostly adds and multiplies, and in C those would be slower with the card than without it.

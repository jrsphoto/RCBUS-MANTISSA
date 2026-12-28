# Clifford attractor

This plots 200,000 points, calculating each one from the one before:

```
x' = sin(a*y) + c*cos(a*x)
y' = sin(b*x) + d*cos(b*y)
```

With four sines and cosines per point, it suits the FPU better than the other demos. The card calculates 2,061 points per second and software float manages 190, which makes the card 10.8 times faster. There's more in [results.md](results.md).

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh` | `CLIFFPU.COM` | uses the card and draws the picture |
| `./build.sh sw` | `CLIFSW.COM` | software float, with no picture |
| `./build.sh noplot` | `CLIFNP.COM` | uses the card with no picture, to compare with `CLIFSW.COM` |

The `one`, `sim` and `cover` options run checks in the simulator.

## Register use

| Register | Contents |
|---|---|
| FP0, FP1 | x, y |
| FP2 to FP5 | a, b, c, d |
| FP6, FP7 | working values |

The new x and the new y both depend on the old x and y, and two working registers aren't enough to calculate them directly. The program works out the new y first and saves it, which frees the register holding the old y. The only values stored to memory are the two 16-bit screen coordinates for each point.

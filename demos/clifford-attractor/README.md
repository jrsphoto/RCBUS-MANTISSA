# Clifford attractor

A cloud of 200,000 points, each found from the last:

```
x' = sin(a*y) + c*cos(a*x)
y' = sin(b*x) + d*cos(b*y)
```

Four sines and cosines a point make this the kind of work the card is best at: **10.8x faster than software**, 2,061 points a second against 190. Full figures are in [results.md](results.md).

## Programs

| Command | Makes | |
|---|---|---|
| `./build.sh` | `CLIFFPU.COM` | on the card, with the picture |
| `./build.sh sw` | `CLIFSW.COM` | software float, arithmetic only, no picture |
| `./build.sh noplot` | `CLIFNP.COM` | on the card without the picture, for a fair comparison with the software one |

`one`, `sim` and `cover` are checks that run in the simulator.

## How the card's version works

| Register | Holds |
|---|---|
| FP0, FP1 | x, y |
| FP2 to FP5 | a, b, c, d |
| FP6, FP7 | working space |

Both new values need the old x and y, which is one more register than there is. Working out the new y first and setting it aside frees y's own register as a third working one. Nothing is written back to memory except two 16-bit screen coordinates a point.

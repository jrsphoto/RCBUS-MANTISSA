"""How much of the picture does the extra precision change?

The card holds its working values in 80-bit extended registers. Software
float works in 32-bit single throughout. So the two draw the same Mandelbrot
but cannot agree on every pixel: a point sitting close to the boundary can
escape under one precision and not the other.

This computes both, at the exact window and iteration limit the demos use,
and says how many pixels differ and where. The host's longdouble is 64 bits
of mantissa, which is what the 68882's registers carry, so this is the real
comparison and not an approximation of it.

Run: python3 -I src/precision_check.py
"""
import numpy as np

COLS, ROWS, MAXITER = 320, 240, 60
XMIN, XSTEP, YMAX, YSTEP = -2.2, 0.009375, 1.2, 0.01


def render(dtype):
    out = np.zeros((ROWS, COLS), dtype=np.int32)
    four = dtype(4.0)
    for row in range(ROWS):
        ci = dtype(YMAX) - dtype(YSTEP) * dtype(row)
        for col in range(COLS):
            cr = dtype(XMIN) + dtype(XSTEP) * dtype(col)
            zr = zi = zr2 = zi2 = dtype(0.0)
            it = 0
            while it < MAXITER and zr2 + zi2 <= four:
                zi = zr * zi
                zi = zi + zi + ci
                zr = zr2 - zi2 + cr
                zr2 = zr * zr
                zi2 = zi * zi
                it += 1
            out[row, col] = it
    return out


ext = render(np.longdouble)      # the card: 64-bit mantissa
sgl = render(np.float32)         # software float: 24-bit mantissa

d = ext != sgl
n = int(d.sum())
total = ROWS * COLS
print("pixels that differ: %d of %d, %.2f%%" % (n, total, 100.0 * n / total))

# A differing pixel should be one the picture already calls a boundary: next
# to a neighbour with a different count. If differences turned up in the flat
# interior or the flat outside, the arithmetic would be wrong, not just less
# precise.
# Padded by repeating the edge, so a pixel in the outer row or column is
# tested against the neighbours it actually has. Slicing the interior out
# instead leaves the border untestable, and then a perfectly ordinary
# boundary pixel in row 0 gets reported as a fault.
e = np.pad(ext, 1, mode="edge")
edge = ((ext != e[:-2, 1:-1]) | (ext != e[2:, 1:-1]) |
        (ext != e[1:-1, :-2]) | (ext != e[1:-1, 2:]))
off_edge = int((d & ~edge).sum())
print("of those, on a boundary already: %d" % (n - off_edge))
print("in flat areas (would be a real fault): %d" % off_edge)

big = int((np.abs(ext.astype(np.int32) - sgl.astype(np.int32)) > 3).sum())
print("differing by more than 3 iterations: %d" % big)

# The two programs count their own iterations and print the total, so this
# prediction can be checked against what the board actually reported. Getting
# the difference right is a stronger test than getting the pixel count right:
# it says the model agrees with the hardware on which points escape and when,
# not merely on how many disagree.
te, ts = int(ext.sum()), int(sgl.sum())
print()
print("total iterations, 80-bit:  %d" % te)
print("total iterations, 32-bit:  %d" % ts)
print("software does %d fewer, %.3f%%" % (te - ts, 100.0 * (te - ts) / te))
print("the board reported 1308048 and 1306486, a difference of 1562")
print("PASS" if off_edge == 0 else "FAIL: differences away from any boundary")

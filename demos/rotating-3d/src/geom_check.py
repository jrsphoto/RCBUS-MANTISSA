"""Check the cube's geometry on a desktop, before it costs a look at the screen.

The two previous demos were each written whole and then found wrong on the author's
monitor, which cost him photographs and reruns. This computes the same
projection the demo does and answers the questions a picture would: does the
cube stay on screen through a whole rotation, is the perspective the right way
round, and is the edge table actually a cube.

Run: python3 -I src/geom_check.py
"""
import math

NV, DIST, SCALE, CX, CY = 8, 4.0, 200.0, 160, 120
vx = [-1, 1, -1, 1, -1, 1, -1, 1]
vy = [-1, -1, 1, 1, -1, -1, 1, 1]
vz = [-1, -1, -1, -1, 1, 1, 1, 1]

# as written in cube3d_vid.asm
EDGES = [(0, 1), (1, 3), (3, 2), (2, 0), (4, 5), (5, 7), (7, 6), (6, 4),
         (0, 4), (1, 5), (2, 6), (3, 7)]

fail = 0

bad = [e for e in EDGES if bin((e[0] ^ e[1]) & 7).count("1") != 1]
print("edge table: %d edges, %d distinct, %d not a single axis step"
      % (len(EDGES), len(set(map(frozenset, EDGES))), len(bad)))
if bad or len(EDGES) != 12 or len(set(map(frozenset, EDGES))) != 12:
    print("  FAIL: that is not the edge list of a cube"); fail = 1


def project(a, b):
    sa, ca, sb, cb = math.sin(a), math.cos(a), math.sin(b), math.cos(b)
    out = []
    for i in range(NV):
        x, y, z = vx[i], vy[i], vz[i]
        x1 = x * ca + z * sa
        z1 = z * ca - x * sa
        y1 = y * cb - z1 * sb
        z1 = z1 * cb + y * sb
        w = SCALE / (DIST + z1)
        out.append((int(x1 * w) + CX, int(y1 * w) + CY, z1))
    return out


lo = [9999, 9999]
hi = [-9999, -9999]
for k in range(400):
    for px, py, _ in project(k * 0.08, k * 0.05):
        lo[0] = min(lo[0], px); hi[0] = max(hi[0], px)
        lo[1] = min(lo[1], py); hi[1] = max(hi[1], py)
print("over 400 frames: x %d..%d, y %d..%d" % (lo[0], hi[0], lo[1], hi[1]))
if lo[0] < 0 or hi[0] >= 320 or lo[1] < 0 or hi[1] >= 240:
    print("  FAIL: the cube leaves the screen"); fail = 1
elif lo[0] < 8 or hi[0] > 311:
    print("  note: within 8 pixels of the edge, so the clip may fire")

# Perspective. The eye is on the negative z side, so a vertex with a SMALLER
# z after rotation is nearer and must project further from the centre. Get
# this backwards and the cube turns inside out, which is hard to see on a
# wireframe and obvious as soon as faces are shaded.
p = project(0.0, 0.0)
far = abs(p[4][0] - p[5][0])        # z = +1 after no rotation
near = abs(p[0][0] - p[1][0])       # z = -1
print("near face (z=-1) spans %d px, far face (z=+1) spans %d px" % (near, far))
if near <= far:
    print("  FAIL: perspective is inverted"); fail = 1

# And the white edges should be on the near face, or the colouring reads wrong.
print("white edges are 0-1, 1-3, 3-2, 2-0, which are the z=-1 face: "
      + ("the near one, correct" if near > far else "the FAR one"))

print("PASS" if not fail else "FAIL")
raise SystemExit(fail)

"""Check the lit solid on the desktop, before it goes near the board.

Runs the same transform, culling and shading the C does, for four hundred
frames, and asks the questions that would otherwise only be answerable by
looking at the monitor and guessing:

  does the whole object stay on screen, at every angle
  does back-face culling keep roughly half the faces
  does the shading use the whole ramp rather than three steps of it
  and the one that matters most: do the faces that survive culling tile the
  silhouette without holes

That last one is the winding test. A face wound the wrong way is culled
exactly when it should be drawn, and what that looks like on screen is a
hole that moves: easy to mistake for a rasteriser fault, which is where an
afternoon goes.
"""
import math
import re
import sys

DIST, SCALE, CX, CY, NSHADE = 4.0, 380.0, 160, 120, 13
W, H = 320, 240

src = open("solid_data.h").read()


def floats(name):
    m = re.search(r"const float %s\[NVERT\] = \{(.*?)\};" % name, src, re.S)
    return [float(v) for v in re.findall(r"-?\d+\.\d+", m.group(1))]


sx, sy, sz = floats("sx"), floats("sy"), floats("sz")
fm = re.search(r"const unsigned char face\[NFACE\]\[3\] = \{(.*?)\};", src, re.S)
faces = [tuple(int(v) for v in row) for row in
         re.findall(r"\{\s*(\d+),\s*(\d+),\s*(\d+)\s*\}", fm.group(1))]
print("read %d vertices and %d faces" % (len(sx), len(faces)))

# Every face wound anticlockwise seen from outside, tested directly rather
# than by looking for holes. A hole test only catches a single wrong face when
# it happens to be at the front on a frame that gets sampled, and it cannot
# catch all of them being wrong at once: on a convex solid the back faces tile
# the silhouette just as neatly as the front ones, so an inside-out object
# looks solid and is merely lit from the wrong side.
wrong = []
for n, (i, j, k) in enumerate(faces):
    u = [sx[j] - sx[i], sy[j] - sy[i], sz[j] - sz[i]]
    v = [sx[k] - sx[i], sy[k] - sy[i], sz[k] - sz[i]]
    nn = (u[1] * v[2] - u[2] * v[1],
          u[2] * v[0] - u[0] * v[2],
          u[0] * v[1] - u[1] * v[0])
    if sum(nn[t] * sx[i] if t == 0 else nn[t] * (sy[i] if t == 1 else sz[i])
           for t in range(3)) <= 0:
        wrong.append(n)

near_culled = 0
minx = miny = 10 ** 9
maxx = maxy = -10 ** 9
shades = set()
drawn_counts = []
worst_hole = (0, -1)
a = b = 0.0

for frame in range(400):
    ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
    rx, ry, rz, px, py = [], [], [], [], []
    for i in range(len(sx)):
        x, y, z = sx[i], sy[i], sz[i]
        x1 = x * ca + z * sa
        z1 = z * ca - x * sa
        y1 = y * cb - z1 * sb
        z1 = z1 * cb + y * sb
        w = SCALE / (DIST + z1)
        rx.append(x1); ry.append(y1); rz.append(z1)
        px.append(CX + int(x1 * w)); py.append(CY + int(y1 * w))

    vis = []
    for f in faces:
        i, j, k = f
        ux, uy, uz = rx[j] - rx[i], ry[j] - ry[i], rz[j] - rz[i]
        vx, vy, vz = rx[k] - rx[i], ry[k] - ry[i], rz[k] - rz[i]
        nx = uy * vz - uz * vy
        ny = uz * vx - ux * vz
        nz = ux * vy - uy * vx
        if nz >= 0.0:
            continue
        ln = math.sqrt(nx * nx + ny * ny + nz * nz)
        if ln == 0.0:
            continue
        s = 1 + int((-nz / ln) * (NSHADE - 1))
        s = max(1, min(NSHADE, s))
        shades.add(s)
        vis.append((f, s))
    drawn_counts.append(len(vis))

    # The vertex nearest the viewer must belong to at least one face that
    # survives culling, or the whole object is being drawn inside out.
    nearest = min(range(len(rz)), key=lambda t: rz[t])
    if not any(nearest in f for f, _ in vis):
        near_culled += 1

    for i in range(len(px)):
        minx, maxx = min(minx, px[i]), max(maxx, px[i])
        miny, maxy = min(miny, py[i]), max(maxy, py[i])

    # Every fiftieth frame, fill the visible faces and look for holes in the
    # middle of the object. A convex solid's front faces tile its silhouette
    # exactly, so any gap away from the outline is a winding fault.
    if frame % 50 == 0:
        grid = [[0] * W for _ in range(H)]
        for f, s in vis:
            i, j, k = f
            xs = [px[i], px[j], px[k]]
            ys = [py[i], py[j], py[k]]
            area = (xs[1] - xs[0]) * (ys[2] - ys[0]) - (xs[2] - xs[0]) * (ys[1] - ys[0])
            if area == 0:
                continue
            sg = area > 0
            for yy in range(max(0, min(ys)), min(H - 1, max(ys)) + 1):
                for xx in range(max(0, min(xs)), min(W - 1, max(xs)) + 1):
                    d = []
                    for n in range(3):
                        ax, ay = xs[n], ys[n]
                        bx, by = xs[(n + 1) % 3], ys[(n + 1) % 3]
                        d.append((bx - ax) * (yy - ay) - (xx - ax) * (by - ay))
                    if all((v >= 0) == sg or v == 0 for v in d):
                        grid[yy][xx] = 1
        holes = 0
        for yy in range(1, H - 1):
            run = [xx for xx in range(W) if grid[yy][xx]]
            if len(run) > 2:
                for xx in range(min(run), max(run) + 1):
                    if not grid[yy][xx]:
                        holes += 1
        if holes > worst_hole[0]:
            worst_hole = (holes, frame)

    a += 0.08
    b += 0.05
    if a > 6.2831853:
        a -= 6.2831853
    if b > 6.2831853:
        b -= 6.2831853

ok = True
print("\non screen:      x %d..%d, y %d..%d (needs 0..%d and 0..%d)"
      % (minx, maxx, miny, maxy, W - 1, H - 1))
if minx < 0 or maxx > W - 1 or miny < 0 or maxy > H - 1:
    print("  FAIL: the object leaves the screen"); ok = False

print("winding:        %d faces of %d wound the wrong way" % (len(wrong), len(faces)))
if wrong:
    print("  FAIL: faces %s point inwards, so they are culled exactly when"
          "\n        they should be drawn, which looks like a hole that moves"
          % wrong[:8]); ok = False

print("nearest vertex: culled on %d of 400 frames (must be 0)" % near_culled)
if near_culled:
    print("  FAIL: the face closest to the viewer is being thrown away, so"
          "\n        the object is drawn inside out"); ok = False

print("faces drawn:    %d to %d of %d a frame"
      % (min(drawn_counts), max(drawn_counts), len(faces)))
if min(drawn_counts) < len(faces) * 0.3 or max(drawn_counts) > len(faces) * 0.7:
    print("  FAIL: culling is keeping the wrong share"); ok = False

print("shading used:   %d of the %d steps (%d..%d)"
      % (len(shades), NSHADE, min(shades), max(shades)))
if len(shades) < NSHADE - 2:
    print("  FAIL: most of the ramp is never used"); ok = False

print("holes inside:   %d pixels, worst at frame %d"
      % (worst_hole[0], worst_hole[1]))
if worst_hole[0] > 0:
    print("  FAIL: the front faces do not tile the silhouette, so a face is"
          "\n        wound the wrong way and is being culled when it should"
          "\n        be drawn"); ok = False

print("\n%s" % ("PASS" if ok else "FAIL"))
sys.exit(0 if ok else 1)

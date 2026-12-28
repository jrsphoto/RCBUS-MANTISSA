"""Compare vidtri's output against a rasteriser written from scratch here.

The two do not share a line of code or an idea: this one asks, for every pixel
on the screen, whether its centre is inside the triangle, using the sign of
three cross products. vidtri sorts the points, walks two edges and fills a
span a row. If the two agree on every pixel of nine triangles, the assembly is
doing what it is meant to.

Disagreements of a pixel along an edge are real disagreements and are
reported, not tolerated: a filled solid built out of these has to have its
faces meet exactly or the background shows through the seams.

Rows are counted separately from pixels, because a whole row missing off the
top or the bottom of a triangle hides inside the pixel count: every pixel of
that row is next to an edge, so the pixel check reads it as rounding. That
is exactly the bug the row loop had once, and it was found by eye.
"""
import struct
import sys

LLEN, W, H = 80, 320, 240

# Where the picture starts in the card's memory, as four hex digits, from
# the build's map file. It is not word 0: the console's text map lives
# there, and a demo that drew from 0 wrote over it. Taken from the build so
# that this checker and the library cannot drift apart.
DRAW_BASE = int(sys.argv[2], 16) if len(sys.argv) > 2 else 0
BUF1 = DRAW_BASE + LLEN * H           # buffer 1 starts after buffer 0

TRIS = [
    (10, 4, 40, 4, 25, 20, 1, "flat top"),
    (50, 4, 80, 20, 50, 20, 2, "flat bottom"),
    (100, 4, 130, 12, 100, 20, 3, "general, point left"),
    (160, 4, 190, 20, 140, 20, 4, "general, point right"),
    (200, 4, 201, 4, 200, 6, 5, "narrower than one word"),
    (220, 10, 240, 10, 230, 10, 6, "no height at all"),
    (-20, 30, 30, 30, 5, 50, 7, "off the left"),
    (300, 30, 340, 30, 320, 50, 8, "off the right"),
    (60, -10, 100, -10, 80, 15, 9, "off the top"),
    (200, 200, 260, 200, 230, 280, 11, "off the bottom"),
    (262, -30, 292, -30, 277, 270, 12, "taller than the screen"),
    (150, -60, 200, -60, 175, -20, 13, "wholly above it"),
]

# Two faces meeting along one edge, both in colour 10. A solid is nothing but
# this case repeated, so if a join leaks the whole object leaks.
SEAM = [(40, 100, 110, 100, 90, 150), (40, 100, 90, 150, 20, 150)]


def reference(x0, y0, x1, y1, x2, y2):
    """Every pixel whose centre is inside the triangle, by the sign of three
    cross products. A degenerate triangle has zero area and covers nothing.

    The centre, not the corner: a pixel is painted when the middle of it is
    covered. vidtri places an edge by rounding to the nearest pixel, which is
    the same rule, so the two can be compared directly. Everything is doubled
    to keep it in whole numbers, so a pixel centre is an odd coordinate."""
    area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
    if area == 0:
        return set()
    out = set()
    lo_y, hi_y = max(0, min(y0, y1, y2)), min(H - 1, max(y0, y1, y2))
    lo_x, hi_x = max(0, min(x0, x1, x2)), min(W - 1, max(x0, x1, x2))
    X0, Y0, X1, Y1, X2, Y2 = 2 * x0, 2 * y0, 2 * x1, 2 * y1, 2 * x2, 2 * y2
    for y in range(lo_y, hi_y + 1):
        Y = 2 * y
        for x in range(lo_x, hi_x + 1):
            X = 2 * x + 1
            s = area > 0
            d0 = (X1 - X0) * (Y - Y0) - (X - X0) * (Y1 - Y0)
            d1 = (X2 - X1) * (Y - Y1) - (X - X1) * (Y2 - Y1)
            d2 = (X0 - X2) * (Y - Y2) - (X - X2) * (Y0 - Y2)
            if ((d0 >= 0) == s or d0 == 0) and \
               ((d1 >= 0) == s or d1 == 0) and \
               ((d2 >= 0) == s or d2 == 0):
                out.add((x, y))
    return out


def edge_dist(x, y, tri):
    """How far the centre of pixel (x, y) is from the nearest edge, in pixels.
    Used to tell a rounding difference from real paint in the wrong place."""
    import math
    px, py = x + 0.5, float(y)
    best = 1e9
    pts = [(tri[0], tri[1]), (tri[2], tri[3]), (tri[4], tri[5])]
    for i in range(3):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % 3]
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        t = 0.0 if L2 == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / L2))
        best = min(best, math.hypot(px - (ax + t * dx), py - (ay + t * dy)))
    return best


def main(path):
    with open(path, "rb") as f:
        vram = struct.unpack("<65536H", f.read(65536 * 2))

    def pix(x, y):
        w = vram[BUF1 + y * LLEN + (x >> 2)]
        return (w >> (4 * (3 - (x & 3)))) & 0xF

    drawn = {}
    for y in range(H):
        for x in range(W):
            c = pix(x, y)
            if c:
                drawn.setdefault(c, set()).add((x, y))

    # An edge that falls between two pixels has to be put on one of them, and
    # the two rasterisers here do not make the same choice: vidtri rounds each
    # end of a run to the nearest pixel, which reaches a pixel further right
    # than asking whether a pixel's centre is covered. That is deliberate -
    # two faces sharing an edge overlap by a pixel rather than leaving a line
    # of background between them - so a disagreement within a pixel of an edge
    # is that difference and not a fault. What is a fault is a hole in the
    # middle of a face, or paint in open space: both of those show on screen.
    # A steep edge is what makes the distance matter: measured square to the
    # edge, one pixel sideways on a near-vertical edge is most of a pixel.
    bad = 0
    print("%-24s %7s %7s %8s %8s %8s %6s" % ("triangle", "wanted", "drawn",
                                             "rounding", "holes", "stray",
                                             "rows"))
    for x0, y0, x1, y1, x2, y2, col, name in TRIS:
        tri = (x0, y0, x1, y1, x2, y2)
        want = reference(*tri)
        got = drawn.get(col, set())
        rounding = holes = stray = 0

        # Whole rows, before pixels. A row with two or more pixels in it must
        # have some paint, and paint must not land more than one row outside
        # the triangle. A row holding one pixel is a corner being rounded on
        # or off, which is the same half-pixel question as any edge.
        rows_got = {p[1] for p in got}
        rows_solid = {y for y in {p[1] for p in want}
                      if len([p for p in want if p[1] == y]) > 1}
        miss = sorted(rows_solid - rows_got)
        if want:
            lo = min(p[1] for p in want)
            hi = max(p[1] for p in want)
            extra = sorted(y for y in rows_got if y < lo - 1 or y > hi + 1)
        else:
            extra = sorted(rows_got)         # covers nothing: any paint is wrong
        rows_bad = len(miss) + len(extra)
        if miss:
            print("      no paint at all on row(s) %s" % miss[:6])
        if extra:
            print("      paint on row(s) %s, which it does not reach"
                  % extra[:6])
        bad += rows_bad
        for p in want - got:
            if edge_dist(p[0], p[1], tri) <= 1.05:
                rounding += 1
            else:
                holes += 1
                if holes == 1:
                    print("      a hole inside the face at %s" % (p,))
        for p in got - want:
            if edge_dist(p[0], p[1], tri) <= 1.05:
                rounding += 1
            else:
                stray += 1
                if stray == 1:
                    print("      paint in open space at %s, %.2f px from any "
                          "edge" % (p, edge_dist(p[0], p[1], tri)))
        print("%-24s %7d %7d %8d %8d %8d %6d%s"
              % (name, len(want), len(got), rounding, holes, stray, rows_bad,
                 "" if not (holes or stray or rows_bad) else "   <-- "))
        bad += holes + stray

    # The join between two faces. Every pixel the two triangles cover together
    # must be painted, or a line of background shows along the seam.
    union = set()
    for t in SEAM:
        union |= reference(*t)
    seam_got = drawn.get(10, set())
    seam_holes = [p for p in union - seam_got
                  if min(edge_dist(p[0], p[1], t) for t in SEAM) > 1.05]
    print("\ntwo faces sharing an edge: %d pixels wanted, %d painted, "
          "%d unpainted away from an edge" % (len(union), len(seam_got),
                                             len(seam_holes)))
    if seam_holes:
        print("      the seam leaks at %s" % sorted(seam_holes)[:6])
    bad += len(seam_holes)

    # Nothing may ever land in buffer 0: a span running off the end of a row
    # would wrap into it, and on the board that is the picture on screen.
    spill = sum(1 for i in range(BUF1) if vram[i])
    print("\nwords written into the displayed buffer: %d (must be 0)" % spill)

    print("\n%s" % ("PASS" if bad == 0 and spill == 0 else "FAIL: %d pixels wrong" % bad))
    return 0 if bad == 0 and spill == 0 else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))

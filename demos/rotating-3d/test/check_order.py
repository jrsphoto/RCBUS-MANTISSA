#!/usr/bin/env python3
"""Check one assumption the triangle filler leans on.

Inside one half of a triangle - above the middle vertex, or below it - the
two edges being walked never swap sides. If that holds, which edge is the
left one can be worked out once per half instead of compared on every row,
which is 33 clock cycles a row.

The reason it holds is that the two edges meet at one end of the half and a
straight line crossing another only once cannot cross it again, and that
rounding a position to the nearest pixel keeps the order of two positions.
But the filler does not round in floating point, it walks an accumulator in
whole numbers, so the argument is worth checking against the arithmetic the
assembly actually does rather than against the idea of it.

Run: python3 -I test/check_order.py
"""

import random
import sys

SCRW, SCRH = 320, 240


def walk(x_start, dx, dy, k):
    """Where an edge's x sits k rows down, exactly as EDGE_STEP does it.

    acc starts at dy >> 1, gains |dx| a row, and gives up a whole step along
    x every time a whole dy can come out of it.
    """
    run = abs(dx)
    step = 1 if dx >= 0 else -1
    acc = (dy >> 1) + k * run
    return x_start + step * (acc // dy)


def halves(p):
    """The two halves of a sorted triangle, each as (rows, edge A, edge B)."""
    (x0, y0), (x1, y1), (x2, y2) = p
    out = []
    ha = (x0, x2 - x0, y2 - y0)         # the long edge, y0 to y2
    if y1 > y0:
        out.append((range(0, y1 - y0), ha, 0, (x0, x1 - x0, y1 - y0), 0))
    if y2 > y1:
        out.append((range(y1 - y0, y2 - y0 + 1), ha, 0,
                    (x1, x2 - x1, y2 - y1), y1 - y0))
    elif y2 == y1 and y1 > y0:
        # a flat bottom: the last row is drawn with edge B at its start
        out.append((range(y1 - y0, y1 - y0 + 1), ha, 0, (x1, 0, 1), y1 - y0))
    return out


def check(p):
    """True if the order of the two edges holds across every half."""
    for rows, ea, _, eb, kb0 in halves(p):
        order = None
        for k in rows:
            xa = walk(ea[0], ea[1], ea[2], k)
            xb = walk(eb[0], eb[1], eb[2], k - kb0)
            if xa == xb:
                continue
            this = xa < xb
            if order is None:
                order = this
            elif order != this:
                return False
    return True


def main():
    random.seed(20261227)
    bad = []
    tried = 0

    def put(p):
        nonlocal tried
        tried += 1
        q = sorted(p, key=lambda v: v[1])
        if q[0][1] == q[2][1]:
            return                      # no height: nothing is drawn
        if not check(q):
            bad.append(q)

    # every triangle in a small box, so the awkward short ones are all covered
    n = 7
    for ax in range(n):
        for ay in range(n):
            for bx in range(n):
                for by in range(n):
                    for cx in range(n):
                        for cy in range(n):
                            put([(ax, ay), (bx, by), (cx, cy)])

    # long thin ones, where an edge moves many pixels a row
    for _ in range(200000):
        put([(random.randrange(-40, SCRW + 40), random.randrange(-40, SCRH + 40))
             for _ in range(3)])
    for _ in range(200000):
        y = random.randrange(0, SCRH)
        put([(random.randrange(0, SCRW), y),
             (random.randrange(0, SCRW), y + random.randrange(1, 4)),
             (random.randrange(0, SCRW), y + random.randrange(1, 4))])

    print("triangles checked: %d" % tried)
    if bad:
        print("the two edges swapped sides inside one half, %d times" % len(bad))
        for q in bad[:10]:
            print("   ", q)
        return 1
    print("PASS - the order never changed inside a half")
    return 0


sys.exit(main())

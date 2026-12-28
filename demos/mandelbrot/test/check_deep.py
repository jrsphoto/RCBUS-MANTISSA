#!/usr/bin/env python3
"""Check the deep zoom the card drew against the same sums done in Python.

  check_deep.py <vram.bin> <data.inc> [draw_base_hex]

The numbers the kernel used are read back out of the data file rather than
passed in, so what is checked is the picture the program actually rendered
and not a picture of the same name.

What makes this worth running: at this width single precision cannot tell
neighbouring pixels apart, so the same program built with 32-bit loads draws
flat blocks. The check reports what single would have given alongside what
double gave, and a run where those two agree means the view is not deep
enough to be proving anything.
"""
import re
import struct
import sys


def read_inc(path):
    """Pull XSTEP, XMIN, the ci table and the sizes back out of the data."""
    txt = open(path).read()
    out = {}
    for name in ("GCOLS", "GROWS", "MAXITER"):
        m = re.search(r"^%s\s+EQU\s+(\d+)" % name, txt, re.M)
        out[name] = int(m.group(1))

    def grab(label):
        m = re.search(r"^%s:\s+DEFB\s+([^;\n]+)" % label, txt, re.M)
        b = bytes(int(x.strip().rstrip("h"), 16)
                  for x in m.group(1).split(","))
        return struct.unpack("<d", b)[0]

    out["XSTEP"] = grab("XSTEP")
    out["XMIN"] = grab("XMIN")
    ci = []
    for line in txt[txt.index("CI_TAB:"):].splitlines()[1:]:
        m = re.match(r"\s+DEFB\s+([0-9A-Fa-fxh, ]+?)\s*;", line)
        if not m:
            break
        b = bytes(int(x.strip().rstrip("h"), 16)
                  for x in m.group(1).split(","))
        if len(b) != 8:
            break
        ci.append(struct.unpack("<d", b)[0])
    out["CI"] = ci
    return out


def f32(v):
    return struct.unpack("<f", struct.pack("<f", v))[0]


def band(n, maxiter):
    """The colour the kernel writes for an escape at iteration n."""
    if n >= maxiter:
        return 255
    n &= 0xFF
    return 254 if n == 255 else n


def iters(cr, ci, maxiter, single=False):
    if single:
        f = lambda v: struct.unpack("<f", struct.pack("<f", v))[0]
    else:
        f = lambda v: v
    cr, ci = f(cr), f(ci)
    zr = zi = 0.0
    n = 0
    while n < maxiter:
        zr2, zi2 = f(zr * zr), f(zi * zi)
        if f(zr2 + zi2) > 4.0:
            break
        zr, zi = f(f(zr2 - zi2) + cr), f(f(f(zr * zi) * 2.0) + ci)
        n += 1
    return n


def main(a):
    if len(a) < 2:
        sys.exit(__doc__)
    v = open(a[0], "rb").read()
    d = read_inc(a[1])
    base = int(a[2], 16) if len(a) > 2 else 0
    cols, rows, maxiter = d["GCOLS"], d["GROWS"], d["MAXITER"]
    rows = min(rows, len(d["CI"]))

    bad = 0
    checked = 0
    single_same = 0
    single_total = 0
    for r in range(rows):
        off = (base + r * (cols // 2)) * 2
        # The blit sends the left pixel of a pair to the high byte port and
        # the right one to the low byte port, but the simulator dumps each
        # word low byte first, so the left pixel is the SECOND byte in the
        # file. Reading them the other way round only shows up where two
        # neighbouring pixels differ, so a view with large flat areas hides
        # it completely: the first version of this check had the order wrong
        # and passed.
        px = [v[off + w * 2 + h] for w in range(cols // 2) for h in (1, 0)]
        for c in range(cols):
            cr = d["XMIN"] + c * d["XSTEP"]
            want = band(iters(cr, d["CI"][r], maxiter), maxiter)
            if px[c] != want:
                if bad < 6:
                    print("  FAIL: row %d column %d: card gave %d, "
                          "double says %d" % (r, c, px[c], want))
                bad += 1
            checked += 1
        # What single precision would do to this row. The thing that
        # ruins a deep zoom is not a pixel coming out slightly wrong, it is
        # neighbouring pixels landing on the same number and so the same
        # colour, which is what a flat block is. So the test is whether a
        # pixel and the one beside it stay apart, not whether one pixel
        # matches.
        for c in range(0, cols - 1, 4):
            a0 = f32(d["XMIN"] + c * d["XSTEP"])
            a1 = f32(d["XMIN"] + (c + 1) * d["XSTEP"])
            single_total += 1
            if a0 != a1:
                single_same += 1

    print("  %d pixels checked against double done in Python, %d wrong"
          % (checked, bad))
    pc = 100 * single_same // max(1, single_total)
    print("  in single precision %d%% of neighbouring pixels would still be "
          "separate" % pc)
    if pc > 50:
        print("  WARNING: this view is not deep enough to need double, so it "
              "proves nothing")
    else:
        print("  so the same view in single precision is mostly flat blocks, "
              "which is the point")
    print("  PASS" if bad == 0 else "  FAILED")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""The other half of ./build.sh csim.

  check_c.py ops   MODE > xctest_ops.h     make up the shapes to draw
  check_c.py check MODE vram.bin           work out the same picture here and
                                           compare it with the card's memory

Many shapes hang off an edge or miss the screen altogether, because clipping
is where a fill can write outside its page. So the words on either side of
the picture are checked as well as the picture.
"""
import random, struct, sys

W, H, BASE, N = 320, 240, 4800, 300


def shapes(mode):
    r = random.Random(68882 + mode)
    col = lambda: r.randrange(256 if mode == 0 else 16)
    x = lambda: r.randint(-60, W + 60)
    y = lambda: r.randint(-50, H + 50)
    out = [(1, 0, 0, W, 1, col()), (1, 0, 239, W, 1, col()),    # the edges
           (1, 0, 0, 1, H, col()), (1, 319, 0, 1, H, col()),
           (1, 5, 5, 0, 9, col()), (1, 5, 5, -3, 9, col()),     # nothing
           (1, -10, -10, 10, 10, col()), (1, 320, 0, 5, 5, col()),
           (1, -9000, 30, 18000, 2, col()), (2, 7, 9, 7, 9, col())]
    out += [(1, 40 + a * 8, 20 + b * 2, b + 1, 1, col())        # every pair
            for a in range(4) for b in range(8)]                # of ends
    out += [(1, 41 + a * 9, 50 + b * 2, b + 1, 1, col())
            for a in range(4) for b in range(8)]
    while len(out) < N:
        k = r.randrange(4)
        if k == 0:   out.append((0, x(), y(), 0, 0, col()))
        elif k == 1: out.append((1, x(), y(), r.randint(-3, 60), r.randint(-3, 40), col()))
        elif k == 2: out.append((2, x(), y(), x(), y(), col()))
        else:        out.append((3, x(), x(), y(), 0, col()))
    # Shuffled, so pixels and lines land right after fills.
    r.shuffle(out)
    return out


def picture(mode, back, ops):
    img = [[back] * W for _ in range(H)]

    def put(x, y, c):
        if 0 <= x < W and 0 <= y < H:
            img[y][x] = c
    for k, a, b, c, d, col in ops:
        if k == 0:
            put(a, b, col)
        elif k == 1:
            for yy in range(b, b + d):
                for xx in range(max(a, 0), min(a + c, W)):
                    put(xx, yy, col)
        elif k == 3:
            for xx in range(min(a, b), max(a, b) + 1):
                put(xx, c, col)
        else:
            dx, dy = abs(c - a), abs(d - b)
            sx, sy = (1 if c >= a else -1), (1 if d >= b else -1)
            e = dx - dy
            while True:
                put(a, b, col)
                if (a, b) == (c, d):
                    break
                e2 = 2 * e
                if e2 >= -dy: e -= dy; a += sx
                if e2 <= dx:  e += dx; b += sy
    return img


def main():
    mode = int(sys.argv[2])
    ops, half = shapes(mode), N // 2
    b0, b1 = (0x5A, 0) if mode == 0 else (3, 12)
    if sys.argv[1] == "ops":
        print(f"/* made by test/check_c.py */\n#define NOPS {N}")
        print(f"#define BACK0 {b0}\n#define BACK1 {b1}")
        print("static const int ops[] = {")
        for o in ops:
            print("    " + ", ".join(map(str, o)) + ",")
        print("};")
        return
    raw = open(sys.argv[3], "rb").read()
    vram = struct.unpack("<65536H", raw[:131072])
    pages = ([picture(0, b0, ops)] if mode == 0 else
             [picture(1, b0, ops[:half]), picture(1, b1, ops[half:])])
    # What xctest.c draws afterwards: a row and two pixels, all on page 0
    # (with two pages, two flips bring the drawing back there).
    p = pages[0]
    row = [(i * 7) & 255 for i in range(320)]
    p[200] = row if mode == 0 else [n for v in row[:160] for n in (v >> 4, v & 15)]
    p[201][0] = 3
    p[239][1] = 1
    bad, per = 0, 2 if mode == 0 else 4
    for n, img in enumerate(pages):
        for y in range(H):
            for x in range(W):
                w = vram[BASE + n * (W // per) * H + y * (W // per) + x // per]
                got = (w >> (16 // per * (per - 1 - x % per))) & (255 if mode == 0 else 15)
                if got != img[y][x]:
                    bad += 1
                    if bad <= 5:
                        print(f"  page {n} ({x},{y}): {got}, wanted {img[y][x]}")
    end = BASE + len(pages) * (W // per) * H
    stray = [a for a in list(range(1, 4799)) + list(range(end, 60000))
             + list(range(60000 + 2400, 65536)) if vram[a]]
    print(f"  picture: {len(pages) * W * H} pixels, {bad} wrong; "
          f"{len(stray)} words written outside it")
    sys.exit(1 if bad or stray else 0)


main()

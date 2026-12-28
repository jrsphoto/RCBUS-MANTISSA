#!/usr/bin/env python3
"""Check xoshow's running clock against the simulator's own clock.

The clock on the overlay is the part of the test program that a glance at the
screen cannot really judge: a wrong rate looks like a clock, and so does a
wrong wrap. So the simulator is run past one wrap of the card's 16-bit timer
and three things are compared here.

  the total      the program's own 32-bit count of tenths of a millisecond,
                 against the number of ticks the simulated machine ran for.
                 This is what proves the wrap is handled: the card's timer
                 goes round once during the run, and a total that ignored
                 that would be short by 65,536.

  the readout    the text actually in the card's memory, against the figure
                 the program last decided to draw. This is what proves the
                 formatting, including that nothing of a longer reading is
                 left behind a shorter one.

  the lag        that figure against the total, which may be one tenth of a
                 second behind and no more, because the line is redrawn only
                 when the tenth changes.

Nothing here reads a constant out of the library: the addresses come from the
build's map file and the column count out of the program's own memory, for
the same reason the other checkers in this workspace do it that way.

Usage: check_clock.py <ram.bin> <vram.bin> <map> <cycles>
"""
import re
import sys

T_PER_TENTH_MS = 1843   # simulator/xosera.c; the Z180 clock divided down


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    ram = open(sys.argv[1], "rb").read()
    vram = open(sys.argv[2], "rb").read()
    cycles = int(sys.argv[4])

    sym = {}
    for line in open(sys.argv[3]):
        m = re.match(r"^(\S+)\s+=\s+\$([0-9A-Fa-f]+)\s", line)
        if m:
            sym.setdefault(m.group(1), int(m.group(2), 16))

    def need(name):
        if name not in sym:
            sys.exit("no %s in the map file" % name)
        return sym[name]

    def w(addr):
        return ram[addr] | (ram[addr + 1] << 8)

    def l(addr):
        return w(addr) | (w(addr + 2) << 16)

    elapsed = l(need("ELAPSED"))
    shown = l(need("SHOWN"))
    t_first = w(need("T_FIRST"))
    cols = w(need("XO_TEXT_COLS"))
    row, col, length = need("TROW"), need("TCOL"), need("TLEN")
    base = need("XO_TEXT_VRAM")

    bad = []

    # --- the total ---------------------------------------------------------
    # The run started before the clock did: the bands are drawn first. So what
    # the simulated machine ran for is not the answer on its own; the clock's
    # first reading says where counting began, and that is the only unknown.
    ran = cycles // T_PER_TENTH_MS
    began = ran - elapsed
    print("  the machine ran %d tenths of a ms, the clock counted %d"
          % (ran, elapsed))
    print("  counting began at raw $%04X; the program recorded $%04X"
          % (began & 0xFFFF, t_first))
    # No modulo here, and that matters. The obvious way to write this is to
    # compare the two as 16-bit numbers, and a check written that way passes a
    # program whose total silently wraps at 65,536 - which is the one mistake
    # the whole run exists to catch. So the difference is taken as a plain
    # number: it has to be where counting began and nothing 65,536 away from
    # it. That holds as long as the bands are drawn in under 6.55 seconds, and
    # they take about 0.4, but if that ever stops being true this is the line
    # that has to change rather than be given a modulo.
    gap = began - t_first
    if not 0 <= gap <= 1:
        bad.append("the total is out by %d tenths of a ms "
                   "(a whole wrap is 65536)" % gap)
    wraps = ran // 0x10000
    print("  the card's timer went round %d time(s) during the run" % wraps)
    if wraps < 1:
        bad.append("the run did not cross a wrap, so it proves nothing about "
                   "one: raise SIM_STOP in xoshow.z80")

    # --- the readout -------------------------------------------------------
    at = base + row * cols + col
    text = "".join(chr(vram[(at + i) * 2] & 0xFF) for i in range(length))
    print("  the screen says: %r" % text)

    m = re.match(r"^elapsed (\d+):(\d\d)\.(\d)   timer \$([0-9A-F]{4}) *$",
                 text)
    if not m:
        bad.append("the readout does not have the shape it should")
    else:
        mins, secs, tenth, raw = (int(m.group(1)), int(m.group(2)),
                                  int(m.group(3)), int(m.group(4), 16))
        drawn = (mins * 60 + secs) * 10 + tenth
        print("  which is %d tenths of a second; the program last drew %d"
              % (drawn, shown))
        if drawn != shown:
            bad.append("the text and the figure behind it disagree")
        if secs > 59:
            bad.append("%d seconds is not a reading" % secs)
        if raw != w(need("T_DRAWN")):
            bad.append("the raw count on screen is not the one that was read")

        # --- the lag -------------------------------------------------------
        lag = elapsed // 1000 - drawn
        print("  the line is %d tenth(s) of a second behind the total" % lag)
        if not 0 <= lag <= 1:
            bad.append("the line should never be more than one tenth behind")

    for b in bad:
        print("  FAIL: %s" % b)
    print("  PASS" if not bad else "  FAILED")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())

# Simulator

This is z88dk's `ticks` Z180 simulator with the FPU card and the Xosera video card added, so you can run the software without the hardware.

## Building

You'll need a C compiler, make and python3.

1. Download the z88dk source that matches your installed version. For 2.4, get `z88dk-src-2.4.tgz` from the [releases page](https://github.com/z88dk/z88dk/releases/tag/v2.4).
2. Put it in this folder.
3. Run `./build.sh`.

This makes `z88dk-ticks` in the same folder. It doesn't change your installed copy of z88dk.

## Limits

The timing is wrong for anything that uses the FPU, because the simulated chip answers instantly. Programs look 1.3 to 2 times faster than they are, so take timings on the real machine.

The simulated FPU calculates with C doubles, and the real one uses 80 bits. The last digit or so can differ.

It's strict about the FPU's bus protocol, though. If a program reads or writes a register at the wrong time, it's counted as a protocol violation, and the total is printed at the end.

## Files

`mc68882.c` and `xosera.c` simulate the two cards. `patch-mc68882.py` and `patch-xosera.py` add them to the z88dk source. z88dk has its own license and isn't included here.

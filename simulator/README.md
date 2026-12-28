# Simulator

A copy of z88dk's `ticks` Z180 simulator with two cards added: this FPU card and the Xosera video card. It runs the software here without the hardware.

## Building it

1. Download the z88dk source for the version you have installed. For 2.4 that is `z88dk-src-2.4.tgz` from the [z88dk releases page](https://github.com/z88dk/z88dk/releases/tag/v2.4).
2. Put it in this folder.
3. Run `./build.sh`. It needs a C compiler, make and python3.

The result is `z88dk-ticks` in this folder. Your installed z88dk is not touched.

## What it can and cannot tell you

It checks the conversation with the chip strictly. A register read or written out of turn is reported as a protocol violation, so `0 protocol violation(s)` in the output means something.

**Do not trust its timing for the card.** The FPU model answers instantly, so programs look faster than they are, by anything from 1.3x to 2x. Time things on the real machine.

Its arithmetic uses C doubles, where the chip uses 80 bits. The last digit or so can differ.

## Files

`mc68882.c` and `xosera.c` are the two models. `patch-mc68882.py` and `patch-xosera.py` connect them to the z88dk source. z88dk itself is not included here and has its own licence.

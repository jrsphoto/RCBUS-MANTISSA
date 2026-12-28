# Build guide

> **Do not order boards yet.** The current PCB layout has an error and is being fixed. See the [README](../README.md).

## Before you start

You need:

- an RCBus system with an **80-pin** backplane that carries `/WAIT` on pin 65. The card has been run on one machine: an SC722 Z180 board at 18.432 MHz on an SC709 backplane
- a way to program a GAL. An XGecu T56 with `minipro` was used here
- a multimeter. An oscilloscope or logic analyser helps if something goes wrong

## Parts

The full list with footprints is `hardware/fabrication/bom.csv`. The ones worth care:

| Part | Buy | Why |
|---|---|---|
| U1 | MC68882FN25A, or FN33A, in a PLCC-68 through-hole socket | do not clock it faster than its rating |
| U2 | **ATF22V10C-7**, narrow DIP-24, in a socket | the -10 passes with less margin; the -15 is too slow; the QZ version is slower too |
| Y1 | 25 MHz 5 V oscillator, half-size can | pin 4 ground, 5 output, 8 power. Check your part's data sheet for pin 1, which is left open on this board |
| R1 | 20 ohm | cleans up the clock signal |

An MC68881 should work from the documents but has not been tried.

## 1. Program the GAL

```
cd hardware/gal
minipro -p "ATF22V10C(UES)" -w rcbusfpu.jed
```

Pick `ATF22V10C(UES)`, not plain `ATF22V10C`, which leaves out part of the file. The corrected program's fuse checksum is `7AA8`. If yours says `7B2C` you have the old faulty one.

## 2. Free the ports in RomWBW

At startup the standard RomWBW ROM looks for a floppy controller at `$48`, `$50`, `$51` and `$58`. Those are inside this card's range at `$40`. If you have no floppy card, add this line to your RomWBW configuration file and rebuild the ROM:

```
FDENABLE	.SET	FALSE
```

If you do have a floppy card, set the FPU card to another address instead.

## 3. Set the switches and jumpers

SW1 sets the base address. ON means 0.

| Base | 1 (A5) | 2 (A6) | 3 (A7) |
|---|---|---|---|
| `$00` | ON | ON | ON |
| `$20` | OFF | ON | ON |
| **`$40`** | **ON** | **OFF** | **ON** |
| `$60` | OFF | OFF | ON |
| `$80` | ON | ON | OFF |
| `$A0` | OFF | ON | OFF |

`$C0` and `$E0` can be set but not used on a Z180, which keeps its own registers there. `$A0` is where Xosera normally lives. The software here expects `$40` unless you tell it otherwise.

| Jumper | Normal | Other |
|---|---|---|
| JP1, FPU clock | shunt on pins 1-2: the card's oscillator | 5-6: the bus clock |
| JP2, `/WAIT` | shunt fitted | removed: the card cannot hold the bus |

## 4. First power-up, both sockets empty

1. Turn the power off and fit the card with no FPU and no GAL.
2. Turn it on. Check for +5V at each FPU power pin (10, 16, 17, 27, 43, 52, 53, 61) and at GAL pin 24.
3. If you have a scope, look at J2 pin 8. You want a clean 25 MHz square wave.

## 5. Add the GAL

1. Power off, fit the GAL, fit the JP2 shunt, power on. The machine should start normally.
2. From the RomWBW monitor, read port `$40`. The read should return, not hang. If it hangs, check the resistor on the SENSE line before going further.

## 6. Add the FPU

1. Power off. Fit the FPU with its pin 1 mark matching the socket. Power on.
2. Read ports `$40`, `$41` and `$45` from the monitor:

| Port | Should read |
|---|---|
| `$40` | `08` |
| `$41` | `02` |
| `$45` | `38` for an MC68882 (an MC68881 says `18`) |

`08 02` is the chip saying it is idle and ready.

**If the machine will not start with the FPU fitted**, remove the JP2 shunt and try again. If it starts then, suspect the GAL program: check its checksum.

## 7. Run the full test

```
cd software/diagnostics
./build.sh
```

This makes `build/fpu_diag.bin`. It prints nothing itself; it returns its answer in the processor's registers, so run it from the monitor. Load it at `0100` and run it from there.

| Registers afterwards | Means |
|---|---|
| A = `00`, E = `02`, B = `80`, C = `00` | all 28 tests passed |
| A = anything else | a test failed. `./build.sh` lists what each value of A means |

The first board gave the pass result four times out of four.

# Build guide

You need an RCBus system with an 80-pin backplane that carries `/WAIT` on pin 65. I've only run the card on my own machine, which has an SC722 Z180 board at 18.432 MHz on an SC709 backplane.

You also need something that can program a GAL (I used an XGecu T56 with `minipro`) and a multimeter. A scope or logic analyzer helps if something goes wrong.

## Parts

The complete list with footprints is `hardware/fabrication/bom.csv`. A few of the parts need some care:

| Part | What to buy | Notes |
|---|---|---|
| U1 | MC68882FN25A or FN33A, with a PLCC-68 through-hole socket | don't clock it faster than its rating |
| U2 | ATF22V10C-7, narrow DIP-24, with a socket | a -10 passes with less margin; the -15 and the low-power QZ version are too slow |
| Y1 | 25 MHz 5 V oscillator, half-size can | pin 4 is ground, 5 is output, 8 is power. Pin 1 is left open on this board, so check the data sheet to see that your part allows it |
| R1 | 20 ohm | series resistor on the clock line |
| RN1 | 10k bussed resistor pack, 6 pins (five resistors) | pin 1 goes in the square pad |
| J2 | nothing | test points, so leave the holes empty |

An MC68881 ought to work, but I haven't tried one.

## Program the GAL

```
cd hardware/gal
minipro -p "ATF22V10C(UES)" -w rcbusfpu.jed
```

Use the `ATF22V10C(UES)` entry. The one called plain `ATF22V10C` leaves out the last part of the file. The fuse checksum should be `7AA8`. An older version with checksum `7B2C` has a bug that stops writes from working.

## Free the ports in RomWBW

At startup, the RomWBW build for this Z180 board looks for a floppy controller at `$48`, `$50`, `$51` and `$58`, which overlaps the card at `$40`. If you don't have a floppy controller, add this to your RomWBW configuration file and rebuild the ROM:

```
FDENABLE	.SET	FALSE
```

If you do have one, move the FPU card to another address.

## Switches and jumpers

SW1 sets the base address. ON means the address bit is 0.

| Base | 1 (A5) | 2 (A6) | 3 (A7) |
|---|---|---|---|
| `$00` | ON | ON | ON |
| `$20` | OFF | ON | ON |
| `$40` (default) | ON | OFF | ON |
| `$60` | OFF | OFF | ON |
| `$80` | ON | ON | OFF |
| `$A0` | OFF | ON | OFF |

`$A0` is Xosera's usual address. You can set `$C0` and `$E0` too, but a Z180 uses those ports for its own registers.

Fit the JP1 shunt across pins 1 and 2, marked OSC, to use the card's oscillator. Pins 3 and 4, marked BUS, select the bus clock. Fit the JP2 shunt as well, or the card can't hold `/WAIT`.

## First power-up

Leave both sockets empty the first time.

1. With the power off, plug in the card.
2. Turn it on and check for +5V at FPU socket pins 10, 16, 17, 27, 43, 52, 53 and 61, and at GAL pin 24.
3. If you have a scope, look at J2 pin 8. It should be a clean 25 MHz square wave.

## Add the GAL

Turn the power off, fit the GAL and the JP2 shunt, and turn it back on. The machine should boot normally.

Then read port `$40` from the RomWBW monitor. You'll get garbage, which is fine. If the machine hangs, stop and check the pull-up resistor on the SENSE line before you fit the FPU.

## Add the FPU

With the power off, line up pin 1 on the chip with the mark on the socket and press it in. Power up and read these ports from the monitor:

| Port | Value |
|---|---|
| `$40` | `08` |
| `$41` | `02` |
| `$45` | `38` on an MC68882, `18` on an MC68881 |

`08 02` is the chip's idle response.

If the machine won't boot with the FPU fitted, take off the JP2 shunt and try again. If it boots that way, check the GAL's checksum first.

## Run the full test

```
cd software/diagnostics
./build.sh
```

That makes `build/fpu_diag.bin`. It doesn't print anything and leaves its result in the registers, so load it at `0100` from the monitor and run it there.

A pass is A = `00`, E = `02`, B = `80`, C = `00`, meaning all 28 tests were fine. If A is anything else, look it up in `software/diagnostics/build.sh`, which has a description for each code.

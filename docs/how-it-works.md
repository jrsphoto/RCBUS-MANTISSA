# How it works

Motorola designed the MC68882 to work beside a 68020, but gave it a second mode where any processor can treat it as a peripheral on an 8-bit bus. This card uses that mode, and the Z180 sees the chip as 32 I/O ports.

```
   RCBus (80 pins)                       MANTISSA card
 +-----------------+
 | D0-D7           |==============================+
 | A0-A4           |-------------------------+    |
 |                 |      +-----------+      |    |
 | A5-A7           |----->|           |      v    v
 | /IORQ /M1       |----->|    GAL    |    +----------+
 | /RD /WR         |----->| ATF22V10C |--->|          |
 | CLOCK           |----->|           |    | MC68882  |
 |                 |      |  /CS /DS  |    |          |
 | /WAIT           |<-----|  R/W      |<---| /DSACK0  |
 +-----------------+      +-----------+    | SENSE    |
                             ^             +----------+
                             |                  ^
                      SW1 base address     25 MHz oscillator
```

All the logic between the two is in the GAL.

## Address decoding

The low five address lines go straight to the FPU and pick one of its registers. The GAL compares the top three with the switches on SW1:

```
  A7  A6  A5 | A4  A3  A2  A1  A0
  -----------+-------------------
  which card | which FPU register
  (the GAL)  | (straight to the FPU)
```

With the switches set to `0 1 0`, the card answers from `$40` to `$5F`.

The GAL also checks that `/IORQ` is low, so memory accesses are ignored, and that `/M1` is high, because the Z180 pulls both low when it acknowledges an interrupt. If everything matches, `/FPU_CS` goes low on the next clock edge.

I checked this on the first board with a logic analyzer. Reading `$40` or `$5F` selected the card. Reading `$20`, `$3F` or `$60` didn't.

## The strobe

The Z180 has separate read and write lines, and they change at about the same time as everything else in the cycle. The FPU expects a 68000-style bus, where R/W settles first and a data strobe follows. For a write it wants the address stable for at least 35 ns before that strobe.

Two flip-flops in the GAL, S2 and S3, supply the delay. Each adds one Z180 clock, which is 54 ns at 18.432 MHz.

```
  a write, as measured on the first board

  ns         0      55     110                     470  490
  /FPU_CS  __|________________________________________|~~   card selected
  /WR      ~~|_____________________________________|~~~~~   from the Z180
  S2       ________|~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~|_____   one clock later
  S3       _______________|~~~~~~~~~~~~~~~~~~~~~~~~|_____   another clock
  /FPU_DS  ~~~~~~~~~~~~~~~|________________________|~~~~~   strobe to the FPU
  /DSACK0  ~~~~~~~~~~~~~~~~|_____________________________   FPU acknowledges
```

(`~` is high, `_` is low. It isn't to scale, and I didn't measure where S2 and S3 end.)

The FPU also wants its strobe to finish before anything else changes. `/FPU_DS` therefore ends as soon as the Z180's strobe does, while `/FPU_CS` holds on until the next clock edge. R/W is latched and only changes when a new read or write starts.

[bus-timing.md](bus-timing.md) lists the limits, and `hardware/gal/timing-sim.py` checks the design against them for each GAL speed grade. A -7 or -10 part passes. A -15 is too slow.

## /WAIT

The FPU runs on its own 25 MHz clock and pulls `/DSACK0` low when it has finished with a byte. The GAL holds `/WAIT` low until that happens, which stretches the Z180's I/O cycle for as long as the FPU needs.

With no FPU in the socket, `/DSACK0` would never arrive and the Z180 would wait forever. To avoid that, the GAL watches the FPU's SENSE pin, which is tied to ground inside the chip. A pull-up resistor takes the line high when the socket is empty, and the GAL then leaves `/WAIT` alone. A read returns garbage, but it does return, and the driver recognizes it as a missing FPU.

SENSE can't help if there's a chip in the socket that doesn't respond. Pull the JP2 shunt in that case, which disconnects the card from `/WAIT` completely.

## The GAL equations

The source is `hardware/gal/rcbusfpu.pld`.

| Output | Behavior |
|---|---|
| `NCS` | set on a clock edge when `/IORQ`, `/M1` and the switches match |
| `S2`, `S3` | the two delay stages |
| `NDS` | the FPU's strobe, active while S3 is set and the Z180 is still reading or writing |
| `RW` | goes high when a read starts and low when a write starts |
| `NWAIT` | pulled low while the card is selected and unacknowledged, if SENSE says an FPU is there |

Be careful with `NCS` if you edit these. It's declared inverted, so in the other equations `NCS` means selected and `/NCS` means not selected. I got this backwards the first time. Reads happened to work, no write ever reached the chip, and the machine froze at boot as soon as an FPU was fitted.

## The data bus

The FPU has 32 data pins. In 8-bit mode they have to be tied together in four groups of eight, so each bus line drives four pins: D0 on the bus goes to D0, D8, D16 and D24 on the chip. The full list is in [pin-mapping.md](pin-mapping.md).

## Sending a command

Here's what happens when a program adds a double from memory to FP0:

1. It reads the Response register until the chip is free.
2. It writes a 16-bit command word to the Command register.
3. It reads Response again, and the chip asks for 8 bytes.
4. It writes the 8 bytes to the Operand ports, most significant first.

Reading a result works the same way with the bytes going in the other direction. An operation between two of the chip's own registers skips the last two steps, so it's a lot cheaper.

The driver takes care of this. If you want the details, they're in [fpu-protocol.md](fpu-protocol.md).

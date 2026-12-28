# How it works

## The idea

The MC68882 is a maths chip designed to work beside a 68020. Motorola also gave it a mode where any processor can use it as an ordinary peripheral on an 8-bit bus. This card uses that mode. The Z180 sees 32 I/O ports.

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

There are three jobs to do: decide when the Z180 is talking to this card, give the FPU its control signals in the order it needs, and make the Z180 wait until the FPU is ready. One GAL does all three.

## 1. Deciding when the card is being addressed

The card answers to 32 ports. The Z180's address lines split like this:

```
  A7  A6  A5 | A4  A3  A2  A1  A0
  -----------+-------------------
  which card | which FPU register
  (the GAL)  | (straight to the FPU)
```

The GAL compares A7, A6 and A5 with the three switches on SW1. With the switches at `0 1 0` the card answers to `$40` to `$5F`.

It also wants `/IORQ` low, which means this is an I/O access and not memory, and `/M1` high, which rules out the Z180 acknowledging an interrupt. When everything matches, it turns on `/FPU_CS` at the next clock edge.

The result on the first board: `$40` and `$5F` select the card; `$20`, `$3F` and `$60` do not.

## 2. Giving the FPU its signals in the right order

The Z180 has separate read and write signals that go active at about the same moment as everything else. The FPU was designed for a different style of bus. It wants a read/write signal that settles first and a data strobe that comes afterwards, and on a write it needs at least 35 ns between the address and the strobe.

So the GAL delays the strobe with two flip-flops, S2 and S3, each one Z180 clock (54 ns) long:

```
  a write, as measured on the first board

  ns         0      55     110                     470  490
  /FPU_CS  __|________________________________________|~~   card selected
  /WR      ~~|_____________________________________|~~~~~   from the Z180
  S2       ________|~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~|_____   one clock later
  S3       _______________|~~~~~~~~~~~~~~~~~~~~~~~~|_____   another clock
  /FPU_DS  ~~~~~~~~~~~~~~~|________________________|~~~~~   strobe to the FPU
  /DSACK0  ~~~~~~~~~~~~~~~~|_____________________________   FPU: "got it"
```

(`~` is high, `_` is low. Not to scale, and the endings of S2 and S3 were not measured.)

Two details matter at the end of the cycle:

- `/FPU_DS` ends the moment the Z180's own strobe ends, but `/FPU_CS` stays on until the next clock edge. The FPU needs its strobe to finish first.
- `R/W` is remembered. It changes only when a read or a write starts, never when one ends.

These rules come from the FPU's data sheet and are tabled in [bus-timing.md](bus-timing.md). `hardware/gal/timing-sim.py` checks them for each GAL speed grade. Use a `-7` or a `-10`; a `-15` is too slow.

## 3. Making the Z180 wait

The FPU has its own 25 MHz clock and takes as long as it takes. It says it is done by pulling `/DSACK0` low. Until then the GAL holds the bus `/WAIT` line low and the Z180 pauses in the middle of its access. No timing has to be guessed.

That raises a question: what if there is no FPU in the socket? `/DSACK0` would never come and the machine would stop dead. So the GAL also watches the FPU's SENSE pin, which is connected to ground inside the chip. A resistor pulls the line high when the socket is empty, and the GAL then never touches `/WAIT`. The read finishes and returns nonsense, which software can recognise.

This does not cover an FPU that is fitted but not answering. For that there is JP2: pull its shunt and the card cannot reach `/WAIT` at all.

## The GAL equations

In `hardware/gal/rcbusfpu.pld`. In words:

| Output | Means |
|---|---|
| `NCS` | set on a clock edge when `/IORQ`, `/M1` and the switches match |
| `S2`, `S3` | the two delay steps |
| `NDS` | the FPU's strobe: S3, and the Z180's read or write still active |
| `RW` | high once a read starts, low once a write starts, otherwise unchanged |
| `NWAIT` | pulled low while selected, not yet acknowledged, and an FPU is present |

**A trap if you edit them.** `NCS` is declared inverted. Inside other equations `NCS` therefore means "selected" and `/NCS` means "not selected", the opposite of how it reads. The first GAL had this wrong: reads worked by luck, writes never reached the chip, and the machine froze at boot once an FPU was fitted.

## The data bus

The FPU has 32 data pins. In 8-bit mode Motorola requires them to be joined in four groups, so each bus line goes to four FPU pins. D0, for example, goes to the FPU's D0, D8, D16 and D24. [pin-mapping.md](pin-mapping.md) has the full list.

## Talking to the chip

The 32 ports are the FPU's interface registers. To do a sum, a program:

1. reads the **Response** register until the chip is free
2. writes a 16-bit **Command**, for example "load a double and add it to FP0"
3. reads **Response** again; the chip asks for 8 bytes
4. writes them to the **Operand** ports, most significant byte first

Reading an answer back is the same with the bytes going the other way. The driver does all of this. Commands that only involve the chip's own eight registers skip steps 3 and 4, which is why they are so much cheaper. [fpu-protocol.md](fpu-protocol.md) has the details.

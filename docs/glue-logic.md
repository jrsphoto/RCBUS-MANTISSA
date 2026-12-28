# Glue logic - one GAL plus the bring-up extras (rev C, 2026-12-11)

Rev C uses one ATF22V10C GAL (U2, decision D10) for all the glue logic. Section 6 lists every pin of every part. Why each piece exists: `docs/bus-timing.md` (the FPU's requirements) and `docs/design-decisions.md` (D8, D10, D11).

## 1. What the GAL does, in plain terms

The GAL watches the bus and, when the Z180 talks to the FPU, produces four signals in the right order:

1. **Chip select** (`/FPU_CS`): switches on at the first clock edge of an FPU I/O cycle, when /IORQ is low, /M1 is high and A7-A5 match the switch. Switches off at the first clock edge after the cycle ends, so it outlasts the strobe.
2. **Data strobe** (`/FPU_DS`, which also drives the FPU's /AS): starts two clock edges after chip select, which is later than every FPU setup time needs. Ends the moment /RD or /WR ends, so read data stays on the bus until the Z180 has taken it.
3. **Read/write** (`R/W`): goes high when a read strobe starts and low when a write strobe starts, and otherwise holds. It never changes at the end of a cycle.
4. **/WAIT**: pulled low from chip select until the FPU answers on /DSACK0, so the Z180 waits however long the FPU takes. Open drain: it only pulls low or lets go. It is only ever driven while `FPU_SENSE` is low, so an empty FPU socket cannot hold the bus.

With no FPU fitted, RN2 pulls `FPU_SENSE` high and the card never drives /WAIT: the Z180 finishes the cycle and reads a floating bus instead of stopping dead. This does not cover an FPU that is fitted but silent. The FPU withholds /DSACK0 on purpose as flow control, with no stated time limit on operand CIR transfers (User's Manual 10.5), so a timeout in the GAL would fire during normal transfers and corrupt them. Remove the JP2 shunt for that case.

The GAL's clock is the RCBus CLOCK (pin 21, the Z180's PHI). Timing was checked by simulation against the FPU data sheet for ATF22V10C speed grades -7 and -10 (`hardware/gal/timing-sim.py`); use one of those, not -15 or slower.

## 2. GAL program

Source `hardware/gal/rcbusfpu.pld`, compiled with galette to `hardware/gal/rcbusfpu.jed`, the file the T56 programmer writes into the chip. Pin list: `hardware/gal/rcbusfpu.pin`. To rebuild after a change: `galette rcbusfpu.pld` in that folder.

## 3. Address switch (SW1)

Three switches compare A5, A6, A7. ON = that address bit must be 0, OFF = 1. The card answers to 32 ports from the base.

| Base | Ports | SW1-1 (A5) | SW1-2 (A6) | SW1-3 (A7) | Note |
|---|---|---|---|---|---|
| $00 | $00-$1F | ON | ON | ON | |
| $20 | $20-$3F | OFF | ON | ON | |
| **$40** | **$40-$5F** | **ON** | **OFF** | **ON** | **default; turn the RomWBW floppy probe off** |
| $60 | $60-$7F | OFF | OFF | ON | |
| $80 | $80-$9F | ON | ON | OFF | |
| $A0 | $A0-$BF | OFF | ON | OFF | |
| $C0 | $C0-$DF | ON | OFF | OFF | not on Z180 systems (internal registers) |
| $E0 | $E0-$FF | OFF | OFF | OFF | not on Z180 systems (internal registers) |

## 4. Jumpers

- **JP1, FPU clock source** (2x3 header and one shunt, fitted across a row). Row 1-2: the card's oscillator Y1 through R1 (default). Row 3-4: parking, connects nothing. Row 5-6: the RCBus CLOCK, so the FPU runs in step with the Z180 (fallback). 18.432 MHz is inside both grades' ranges, but only just for the faster part: a 25 MHz FPU runs 12.5-25 MHz, a 33 MHz FPU runs 16.7-33.33 MHz (User's Manual 12.5). A 33 MHz part also wants clock rise and fall under 3 ns against 4 ns for a 25 MHz part (User's Manual 12.5, measured 0.8 V to 2.0 V), so check the edge at J2 pin 8 before trusting R1's value.
- **R1, clock series resistor**: 20 ohm between Y1's output and JP1 pin 1. Damps ringing on the clock line. Measured good on the first board, 2026-12-21: 25.000 MHz, clean 0 to 5 V, 2 ns edges 0.8 V to 2.0 V, no ringing. The earlier value of 33 ohm was a round number, never measured.
- **JP2, /WAIT link** (2-pin header with a shunt). Fit the shunt for normal use; remove it to disconnect the card from bus /WAIT if it ever conflicts with another card.

## 5. Bring-up and spare connections

- **J2, test header** (2x5): the signals to watch on a scope or logic analyzer, with grounds beside them.
- **TP1, TP2, test pads**: the GAL's two internal timing stages (TP1 = S3, TP2 = S2), for seeing the strobe delay.
- **J3, spare header** (2x4): the GAL's two unused pins (each with a 10k pull-up in RN2), plus bus /MREQ and A4, +5V and GND. Pin 3 is not connected. A logic fix that needs another signal is then a GAL reprogram and a wire.
- **Prototype area**: a grid of plain 0.1-inch holes with a +5V strip and a GND strip, next to J3.

## 6. Every pin, part by part (wiring checklist)

Same net name = same wire label. NC = leave unconnected.

### U2 ATF22V10C (symbol `rcbus-fpu:ATF22V10C`, in a DIP-24 socket)

| Pin | Symbol pin name | Function | Net |
|---|---|---|---|
| 1 | I/CLK | clock | BUS_CLK |
| 2 | I2 | /IORQ | /IORQ |
| 3 | I3 | /M1 | /M1 |
| 4 | I4 | /RD | /RD |
| 5 | I5 | /WR | /WR |
| 6 | I6 | A7 | A7 |
| 7 | I7 | A6 | A6 |
| 8 | I8 | A5 | A5 |
| 9 | I9 | switch for A7 | SW_A7 |
| 10 | I10 | switch for A6 | SW_A6 |
| 11 | I11 | switch for A5 | SW_A5 |
| 12 | GND | | GND |
| 13 | I13 | /DSACK0 from FPU | /DSACK0 |
| 14 | IO14 | /RESET (input) | /RESET |
| 15 | IO15 | spare 1 | GAL_SP1 |
| 16 | IO16 | spare 2 | GAL_SP2 |
| 17 | IO17 | FPU SENSE, used as an input | FPU_SENSE |
| 18 | IO18 | /WAIT out (open drain) | GAL_WAIT |
| 19 | IO19 | R/W out | FPU_RW |
| 20 | IO20 | timing stage S3 | GAL_S3 |
| 21 | IO21 | timing stage S2 | GAL_S2 |
| 22 | IO22 | /FPU_CS out | /FPU_CS |
| 23 | IO23 | /FPU_DS out | /FPU_DS |
| 24 | VCC | | +5V |

### SW1 3-position DIP switch (KiCad `Switch:SW_DIP_x03`: switch 1 = pins 1-6, switch 2 = pins 2-5, switch 3 = pins 3-4)

| Pin | Net |
|---|---|
| 1 | SW_A5 |
| 2 | SW_A6 |
| 3 | SW_A7 |
| 4, 5, 6 | GND |

### RN1 10k x4 bussed (KiCad `Device:R_Network04`)

| Pin | Net |
|---|---|
| 1 (common) | +5V |
| 2 | SW_A5 |
| 3 | SW_A6 |
| 4 | SW_A7 |
| 5 | /DSACK0 |

### RN2 10k x4 bussed (KiCad `Device:R_Network04`)

| Pin | Net |
|---|---|
| 1 (common) | +5V |
| 2 | GAL_SP1 |
| 3 | GAL_SP2 |
| 4 | FPU_SENSE |
| 5 | NC |

### Y1 oscillator, half-size DIP-8 can (KiCad `Oscillator:CXO_DIP8`)

| Pin | Net |
|---|---|
| 1 | enable or NC: per the part's data sheet (enable: +5V) |
| 4 | GND |
| 5 | OSC_OUT |
| 8 | +5V |

### R1 20 ohm (KiCad `Device:R`)

| Pin | Net |
|---|---|
| 1 | OSC_OUT |
| 2 | OSC_R |

### JP1 clock source, 2x3 header (KiCad `Connector_Generic:Conn_02x03_Odd_Even`)

| Pin | Net | Pin | Net | Shunt on this row |
|---|---|---|---|---|
| 1 | OSC_R | 2 | FPU_CLK | oscillator (default) |
| 3 | NC | 4 | NC | parking |
| 5 | BUS_CLK | 6 | FPU_CLK | RCBus clock |

Fit only one shunt.

### JP2 /WAIT link, 2-pin header with a shunt (KiCad `Connector_Generic:Conn_01x02`; the shunt must be fitted for /WAIT to work)

| Pin | Net |
|---|---|
| 1 | GAL_WAIT |
| 2 | /WAIT |

### J2 test header 2x5 (KiCad `Connector_Generic:Conn_02x05_Odd_Even`)

| Pin | Net | Pin | Net |
|---|---|---|---|
| 1 | /FPU_CS | 2 | GND |
| 3 | /FPU_DS | 4 | FPU_SENSE |
| 5 | FPU_RW | 6 | /DSACK0 |
| 7 | GAL_WAIT | 8 | FPU_CLK |
| 9 | BUS_CLK | 10 | GND |

### TP1, TP2 test pads (KiCad `Connector:TestPoint`)

| Part | Net |
|---|---|
| TP1 | GAL_S3 |
| TP2 | GAL_S2 |

### J3 spare header 2x4 (KiCad `Connector_Generic:Conn_02x04_Odd_Even`)

| Pin | Net |
|---|---|
| 1 | GAL_SP1 |
| 2 | GAL_SP2 |
| 3 | NC |
| 4 | /MREQ |
| 5 | A4 |
| 6 | +5V |
| 7 | GND |
| 8 | GND |

### U1 MC68882 control pins (data, address and power pins are in `docs/pin-mapping.md`)

| Pin | Signal | Net |
|---|---|---|
| 11 | CLK | FPU_CLK |
| 13 | /RESET | /RESET |
| 18 | SIZE | GND |
| 20 | /DS | /FPU_DS |
| 21 | /AS | /FPU_DS |
| 28 | R/W | FPU_RW |
| 29 | /CS | /FPU_CS |
| 31 | /DSACK0 | /DSACK0 |
| 32 | /DSACK1 | NC |
| 4 | SENSE | FPU_SENSE |
| 15 | NC | NC |

### J15 RCBus connector, pins used

| Pin | Net |
|---|---|
| 9 | A7 |
| 10 | A6 |
| 11 | A5 |
| 12-16 | A4, A3, A2, A1, A0 |
| 17, 57 | GND |
| 18, 58 | +5V |
| 19 | /M1 |
| 20 | /RESET |
| 21 | BUS_CLK |
| 23 | /MREQ |
| 24 | /WR |
| 25 | /RD |
| 26 | /IORQ |
| 27-34 | D0-D7 |
| 65 | /WAIT |

All other J15 pins: NC. Pins 41 (/AS) and 44 (R/W) on the 68000-style connector symbol stay unconnected.

### Decoupling

| Part | Between | Placed at |
|---|---|---|
| C1-C6, 100 nF | +5V and GND | FPU VCC pins 10, 16+17, 27, 43, 52+53, 61 |
| C7, 100 nF | +5V and GND | GAL pin 24 |
| C11, 10 uF | +5V and GND | where +5V enters from J15 |

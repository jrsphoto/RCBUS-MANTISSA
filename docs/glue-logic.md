# Glue logic (rev C)

All the glue logic is in one ATF22V10C GAL, U2. The pin lists are in section 6. For the reasons behind the design, see [bus-timing.md](bus-timing.md) and D8 to D12 in [design-decisions.md](design-decisions.md).

This page describes the current board files. The first board has two resistor packs instead of one, an extra header (J3) and a third row on JP1.

## 1. What the GAL does

The GAL generates four signals when the Z180 accesses the FPU:

1. `/FPU_CS`, chip select. It goes low at the first clock edge where /IORQ is low, /M1 is high and A7-A5 match the switch. It goes high again at the first clock edge after the cycle ends, which is after the strobe has finished.
2. `/FPU_DS`, the data strobe, which also drives the FPU's /AS. It starts two clock edges after chip select and ends when /RD or /WR does.
3. `R/W`. It goes high when a read strobe starts and low when a write strobe starts, and holds its state in between.
4. `/WAIT`. It's pulled low from chip select until the FPU answers on /DSACK0. The output is open drain, and it's only enabled while `FPU_SENSE` is low.

With no FPU fitted, RN1 pulls `FPU_SENSE` high and the card never drives /WAIT, so the Z180 finishes the cycle and reads a floating bus. If an FPU is fitted but doesn't respond, remove the JP2 shunt. There's no timeout in the GAL because the FPU can delay /DSACK0 during normal operand transfers and the manual sets no limit on how long (10.5).

The GAL's clock is the RCBus CLOCK (pin 21, the Z180's PHI). I simulated the timing against the FPU data sheet with `hardware/gal/timing-sim.py`. The -7 and -10 speed grades pass. The -15 doesn't.

## 2. GAL program

The source is `hardware/gal/rcbusfpu.pld`, and the file to burn is `rcbusfpu.jed` in the same folder. If you change the source, run `galette rcbusfpu.pld` there to rebuild it. The pinout is in `rcbusfpu.pin`.

## 3. Address switch (SW1)

The three switches are compared with A5, A6 and A7. ON means the address bit must be 0 and OFF means it must be 1. The card uses 32 ports from the base address.

| Base | Ports | SW1-1 (A5) | SW1-2 (A6) | SW1-3 (A7) | Note |
|---|---|---|---|---|---|
| $00 | $00-$1F | ON | ON | ON | |
| $20 | $20-$3F | OFF | ON | ON | |
| $40 | $40-$5F | ON | OFF | ON | default; turn off the RomWBW floppy probe |
| $60 | $60-$7F | OFF | OFF | ON | |
| $80 | $80-$9F | ON | ON | OFF | |
| $A0 | $A0-$BF | OFF | ON | OFF | |
| $C0 | $C0-$DF | ON | OFF | OFF | not on Z180 systems (internal registers) |
| $E0 | $E0-$FF | OFF | OFF | OFF | not on Z180 systems (internal registers) |

## 4. Jumpers

JP1 selects the FPU clock. It's a 2x2 header with one shunt fitted across a row. Pins 1-2, marked OSC, use the card's oscillator, Y1, through R1, and that's the default. Pins 3-4, marked BUS, use the RCBus clock.

A 25 MHz FPU can run from 12.5 to 25 MHz and a 33 MHz part from 16.7 to 33.33 MHz, so an 18.432 MHz bus clock suits either (User's Manual 12.5). The 33 MHz part needs clock edges under 3 ns, where the 25 MHz part allows 4 ns, measured from 0.8 V to 2.0 V. You can check the edges at J2 pin 8.

R1 is a 20 ohm series resistor between Y1 and JP1 pin 1 to damp ringing on the clock line. With it fitted, the first board measured 25.000 MHz with 2 ns edges and no ringing.

JP2 connects the card to bus /WAIT. Leave the shunt fitted unless the card is conflicting with another one or the FPU isn't responding.

## 5. Test points

- J2 brings the main signals out to a 2x5 block of holes for a scope or logic analyzer. The header is left off, but you can solder one in if you want it.
- TP1 and TP2 are the GAL's two delay stages, S3 and S2.

GAL pins 15 and 16 aren't used and aren't connected. The ATF22V10C keeps open pins at a valid level by itself.

## 6. Pin lists

NC means not connected.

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
| 15 | IO15 | unused | NC |
| 16 | IO16 | unused | NC |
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

### RN1 10k x5 bussed, 6 pins (KiCad `Device:R_Network05`)

| Pin | Net |
|---|---|
| 1 (common) | +5V |
| 2 | SW_A7 |
| 3 | SW_A6 |
| 4 | SW_A5 |
| 5 | FPU_SENSE |
| 6 | /DSACK0 |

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
| 1 | OSC_R |
| 2 | OSC_OUT |

### JP1 clock source, 2x2 header (KiCad `Connector_Generic:Conn_02x02_Odd_Even`)

| Pin | Net | Pin | Net | Shunt on this row |
|---|---|---|---|---|
| 1 | OSC_R | 2 | FPU_CLK | oscillator (default), marked OSC |
| 3 | BUS_CLK | 4 | FPU_CLK | RCBus clock, marked BUS |

Fit only one shunt.

### JP2 /WAIT link, 2-pin header with a shunt (KiCad `Connector_Generic:Conn_01x02`; the shunt must be fitted for /WAIT to work)

| Pin | Net |
|---|---|
| 1 | GAL_WAIT |
| 2 | /WAIT |

### J2 test points 2x5, no header fitted (KiCad `Connector_Generic:Conn_02x05_Odd_Even`)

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

### U1 MC68882 control pins (data, address and power pins are in [pin-mapping.md](pin-mapping.md))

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

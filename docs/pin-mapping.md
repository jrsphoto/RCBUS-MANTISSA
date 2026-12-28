# Pin mapping - MC68882 PLCC-68 and RCBus-80 connections (rev C, 2026-12-11)

Rev C: the FPU's control pins go to the GAL (U2) instead of 74HCT gates; data, address and power pins are unchanged from rev B. `docs/glue-logic.md` section 6 lists every pin of every other part.

## A. MC68882 (U1), 8-bit peripheral mode

Pin numbers verified 2026-12-11 against the 68-lead PLCC pin-assignment figure in the Motorola MC68882 technical data (page 45 of `the MC68882 data sheet`, M68000 Family Reference Manual page 5-140). Pin 1 is the centre of the edge marked with the dot; numbers run counter-clockwise viewed from the top.

| U1 pin | Signal | Connects to |
|---|---|---|
| 3, 2, 1, 68 | D0, D1, D2, D3 | RCBus D0, D1, D2, D3 (lane 0) |
| 67, 66, 65, 64 | D4, D5, D6, D7 | RCBus D4, D5, D6, D7 |
| 62, 60, 59, 58 | D8, D9, D10, D11 | RCBus D0, D1, D2, D3 (lane 1, parallel) |
| 57, 56, 55, 54 | D12, D13, D14, D15 | RCBus D4, D5, D6, D7 |
| 50, 49, 48, 47 | D16, D17, D18, D19 | RCBus D0, D1, D2, D3 (lane 2, parallel) |
| 46, 45, 44, 42 | D20, D21, D22, D23 | RCBus D4, D5, D6, D7 |
| 40, 39, 38, 37 | D24, D25, D26, D27 | RCBus D0, D1, D2, D3 (lane 3, parallel) |
| 36, 35, 34, 33 | D28, D29, D30, D31 | RCBus D4, D5, D6, D7 |
| 4 | SENSE | `FPU_SENSE`: U2 (GAL) pin 17, J2 pin 4, pull-up RN2 pin 4 |
| 11 | CLK | FPU_CLK (JP1 pins 2 and 6: Y1 through R1, or the bus clock) |
| 13 | /RESET | RCBus /RESET (J15 pin 20) |
| 18 | SIZE | GND (selects the 8-bit bus) |
| 20 | /DS | `/FPU_DS` from U2 (GAL) pin 23 |
| 21 | /AS | `/FPU_DS` from U2 pin 23 (same net as /DS) |
| 22, 23, 24, 25, 26 | A4, A3, A2, A1, A0 | RCBus A4, A3, A2, A1, A0 (J15 pins 12-16) |
| 28 | R/W | `FPU_RW` from U2 pin 19 |
| 29 | /CS | `/FPU_CS` from U2 pin 22 |
| 31 | /DSACK0 | U2 pin 13, and pull-up RN1 pin 5 |
| 32 | /DSACK1 | not connected (unused in 8-bit mode) |
| 15 | NC | not connected |
| 10, 16, 17, 27, 43, 52, 53, 61 | VCC (8 pins) | +5V |
| 5, 6, 7, 8, 9, 12, 14, 19, 30, 41, 51, 63 | GND (12 pins) | ground |

Decoupling: one 100 nF capacitor as close as possible to each VCC group: pin 10, pins 16+17, pin 27, pin 43, pins 52+53, pin 61 (six capacitors).

Each RCBus data line connects to four U1 pins, one per byte lane (User's Manual 11.1.3). That is required, not optional.

The same data connections grouped by RCBus line, for labelling in the schematic (label every pin in a row with that row's name):

| Net label | J15 pin | U1 pins (FPU signal) |
|---|---|---|
| D0 | 27 | 3 (D0), 62 (D8), 50 (D16), 40 (D24) |
| D1 | 28 | 2 (D1), 60 (D9), 49 (D17), 39 (D25) |
| D2 | 29 | 1 (D2), 59 (D10), 48 (D18), 38 (D26) |
| D3 | 30 | 68 (D3), 58 (D11), 47 (D19), 37 (D27) |
| D4 | 31 | 67 (D4), 57 (D12), 46 (D20), 36 (D28) |
| D5 | 32 | 66 (D5), 56 (D13), 45 (D21), 35 (D29) |
| D6 | 33 | 65 (D6), 55 (D14), 44 (D22), 34 (D30) |
| D7 | 34 | 64 (D7), 54 (D15), 42 (D23), 33 (D31) |

## B. RCBus-80 connector (J15) pins used

| J15 pin | Signal | Direction | Goes to |
|---|---|---|---|
| 9 | A7 | in | U2 pin 6 |
| 10 | A6 | in | U2 pin 7 |
| 11 | A5 | in | U2 pin 8 |
| 12 | A4 | in | U1 A4, and J3 pin 5 |
| 13-16 | A3-A0 | in | U1 A3-A0 |
| 17, 57 | GND | power | ground |
| 18, 58 | +5V | power | +5V |
| 19 | /M1 | in | U2 pin 3 |
| 20 | /RESET | in | U1 /RESET, U2 pin 14 |
| 21 | CLOCK | in | U2 pin 1, JP1 pin 5, J2 pin 9 |
| 23 | /MREQ | in | J3 pin 4 (spare, for future logic) |
| 24 | /WR | in | U2 pin 5 |
| 25 | /RD | in | U2 pin 4 |
| 26 | /IORQ | in | U2 pin 2 |
| 27-34 | D0-D7 | both | U1 data, four pins each (section A) |
| 65 | /WAIT | out, open drain | JP2 to U2 pin 18 |

All other J15 pins are not connected. J15 is a 2x40 right-angle header; row 2 carries /WAIT, GND (57) and +5V (58) for this card. On the 68000-style connector symbol, leave pins 41 (/AS) and 44 (R/W) unconnected.

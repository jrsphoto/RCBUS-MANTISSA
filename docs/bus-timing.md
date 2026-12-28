# FPU bus timing - what the 68882 requires of its strobes

From the MC68882 data sheet, AC Electrical Specifications, Read and Write Cycles (`the MC68882 data sheet`, page 39; M68000 Family Reference Manual page 5-134). All values are minimums in nanoseconds. Use the column for the FPU's speed grade; the board plans a 25 MHz part.

| Num | Requirement | 25 MHz | 33.33 MHz |
|---|---|---|---|
| 6 | address valid before /AS asserts | 5 | 5 |
| 6A | address valid before /DS asserts, read | 5 | 5 |
| 6B | address valid before /DS asserts, write | 35 | 26 |
| 7A | /DS negated before address changes | 5 | 5 |
| 8A | /CS negated before /DS asserts, read | 0 | 0 |
| 8B | /CS asserted before /DS asserts, write | 20 | 15 |
| 9 | /AS negated before /CS negates | 5 | 5 |
| 9A | /DS negated before /CS negates | 5 | 5 |
| 10 | R/W high before /AS asserts, read | 5 | 5 |
| 10A | R/W high before /DS asserts, read | 5 | 5 |
| 10B | R/W low before /DS asserts, write | 25 | 25 |
| 11 | /AS negated before R/W changes | 5 | 5 |
| 11A | /DS negated before R/W changes | 5 | 5 |

What this means for the glue logic:

- At the start of a write, /DS must come at least 35 ns after the address, 25 ns after R/W goes low and 20 ns after /CS. So /DS cannot simply follow /WR: it must be delayed.
- At the end of every cycle, /DS must end at least 5 ns before R/W, /CS or the address changes.
- Rev C (`docs/glue-logic.md`, decision D11) meets every line, checked by `hardware/gal/timing-sim.py`.
- The other half of the analysis is the Z180's own bus timing at 18.432 MHz: which clock edges /IORQ, /RD, /WR and the address change on, and how long the Z180 needs read data held. The simulation uses edges measured on the first board where they were captured and marks the rest as estimates.

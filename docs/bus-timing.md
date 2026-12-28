# FPU bus timing

These are the read and write limits from the AC Electrical Specifications in the MC68882 data sheet (page 5-134 of the M68000 Family Reference Manual). They're all minimums, in nanoseconds. Use the column for your FPU's speed grade.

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

At the start of a write, /DS can't go low until 35 ns after the address is valid, 25 ns after R/W goes low and 20 ns after /CS. The Z180 changes all of these at nearly the same time, so the GAL has to delay /DS.

At the end of a cycle, /DS has to go high at least 5 ns before R/W, /CS or the address changes.

`hardware/gal/timing-sim.py` checks the GAL design against this table. It uses edge times measured on the first board where I had them, and estimates for the rest, which are marked in the source. [glue-logic.md](glue-logic.md) describes the logic.

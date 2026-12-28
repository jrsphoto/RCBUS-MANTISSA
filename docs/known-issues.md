# Known issues

The labels are the ones used in code comments.

## Open

| | |
|---|---|
| **PCB** | The current layout has an error: merging RN1 and RN2 into one pack is unfinished and leaves shorts and missing connections. Do not order boards yet |
| **C library** | `pow`, `floor`, `ceil` and `printf("%f")` are not written. See [programming.md](programming.md) |
| **H5, H10** | Two timing margins have not been measured with a scope: how early `/WAIT` arrives, and how long the address stays put after the strobe. Simulation says the second is 7 to 10 ns where 5 is needed. The card works |
| **H12** | Each data line drives four FPU pins, up to 80 pF. No trouble seen, but the signal edges have not been looked at |
| **Write cycles** | A write measured 490 ns, longer than expected: `/WAIT` was released late. It may be another card on the bus. It costs speed, not correctness |
| **F10** | The simulator rounds toward zero when storing an integer. The chip rounds to nearest. Results can differ by one |

## Worth knowing

**F8. The chip shows "busy" in its own way.** While working, the MC68882 answers `$0900`: the "come again" bit is clear, and so is the PF bit. Wait for PF. Waiting on "come again" does not work on this chip.

**F13. You cannot save time by reading only half of the Response register.** PF is in the lower byte.

**F14. Commands cannot be sent back to back.** Each needs a read of the Response register in between. Leaving it out gives wrong answers later.

**F7, F12. Simulated times for the card are too short.** Measure on the real machine.

**F9. `z88dk-ticks -b z180` misplaces larger programs.** It loads anything over a few thousand bytes about 4 KB away from where it should be. The demos leave the option off.

**F11. `z88dk-ticks -w` skips the memory dump.** Use `-counter` to allow a longer run.

**X1. Xosera takes the high byte first**, at the even port. Writing the odd port is what completes the access.

**X2. Drawing at the start of Xosera's memory destroys the console's text.** Start pictures at `XO_DRAW_BASE`. `software/xosera/build.sh fix` makes `XOFIX.COM`, which repairs the screen.

## Fixed

| | |
|---|---|
| **GAL** | An inverted term stopped all writes and could freeze the machine at boot. Fixed 2026-12-26 |
| **F1** | Two response codes in the driver were wrong for an MC68882 |
| **F2, F3, F4** | Save and restore, the remaining number formats, and a settable base address, all now in the driver |
| **F5** | Condition tests always answered "false": the driver read past the answer |
| **F6** | The chip gives its saved state highest word first; the driver stored it backwards |
| **F15** | A check on the deep zoom compared each pixel with its neighbour |

F5 and F6 passed in simulation and failed on the board. The simulator has been corrected, and would now catch both.

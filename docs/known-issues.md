# Known issues

The labels match the ones in the code comments.

## Open

| | |
|---|---|
| PCB | The current layout passes KiCad's checks but hasn't been built yet. The [hardware page](../hardware/README.md) says how it differs from the board I tested |
| C libraries | `pow`, `floor`, `ceil` and `printf("%f")` are missing. There are workarounds in [programming.md](programming.md) |
| Xosera C library | It's new and not well tested. So far it has only run its own test, example and speed programs, on one machine |
| X3 | A lookup table used by `XO_SPAN` and `XO_SPAN_D` can land at an address where it's read wrongly, and runs would then have wrong ends. The demo builds I checked aren't affected, and the C library doesn't use it. Look up `XO_SP_MTAB` in the map file: the last two digits of its address must be `F0` or lower |
| H5, H10 | Two timing margins still need checking with a scope: how early `/WAIT` arrives, and how long the address holds after the strobe. The simulated address hold is 7 to 10 ns and the FPU needs 5 |
| F17 | Now and then the FPU reports a protocol violation and one operation gets no answer. It happened twice in a 21 hour run on my board. The software resets the FPU and carries on, so you lose that one result. I don't know the cause yet. Bus timing is the main suspect, together with H10 |
| H12 | Each data line drives four FPU pins, which could be up to 80 pF. It hasn't caused trouble, but I haven't looked at the edges |
| Write cycles | One write measured 490 ns because `/WAIT` was released late. Another card on the bus may be holding it. Writes still work |
| F10 | The simulator truncates when it stores a float as an integer, and the real chip rounds to nearest. Results can differ by one |

## Traps

- F8: While it's busy, the MC68882 answers `$0900`, with both the come-again and PF bits clear. Wait for PF to be set. A loop that waits on come-again will never wait at all.
- F13: You have to read both bytes of the Response register, because PF is in the lower one.
- F14: Read the Response register between commands. If you skip it, a later operation returns the wrong answer.
- F7, F12: The simulator makes the card look faster than it is. Take timings on real hardware.
- F9: `z88dk-ticks -b z180` loads programs bigger than a few thousand bytes about 4 KB away from the right address. The demos don't use that option.
- F11: `z88dk-ticks -w` skips the memory dump without telling you. Use `-counter` for long runs.
- X1: Xosera registers take the high byte first, at the even port. The access happens when you write the odd port.
- X2: The console keeps its text at the start of Xosera's memory. Draw from `XO_DRAW_BASE` onwards. If a program has already overwritten the text, `software/xosera/build.sh fix` builds `XOFIX.COM`, which restores it.

- `XO_XR_RD` doesn't wait for the card, so it can return the previous word when it reads palette memory. It's fine for registers. `xo_xr_read` in the C library does wait.
- Sending a file with `XM R` over one with the same name once left my machine not answering until I reset it. Erase the old one first.

## Fixed

| | |
|---|---|
| GAL | An inverted term blocked all writes and could freeze the machine at boot. Fixed 2026-12-26 |
| F1 | Two response codes in the driver were wrong for an MC68882 |
| F2, F3, F4 | Save and restore, more number formats and the settable base address were added to the driver |
| F5 | Condition tests always came back false because the driver read past the answer |
| F6 | Saved FPU state was stored in the wrong order, so restoring it failed |
| F15 | A deep zoom check compared pixels with their neighbors |

F5 and F6 only showed up on the real board. I've since corrected the simulator so that it catches both.

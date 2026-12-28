# Design decisions

Why the card and its software are the way they are. The labels are the ones used in code comments.

## Hardware

**D8. An 80-pin card, so it can use `/WAIT`.** The FPU and the Z180 run on separate clocks. `/WAIT` lets the FPU hold the Z180 until each byte is ready, so transfers are right whatever the timing. A 40-pin card would have to rely on fixed delays being long enough, and faults from marginal timing are very hard to find.

**D10. One GAL for all the logic.** An earlier design used four 74HCT chips. The FPU needs its strobe delayed and shaped against the clock, which takes flip-flops, and a GAL has them. It is one chip in place of four, and the timing can be corrected by reprogramming it. The cost is that builders need a GAL programmer.

**D11. 32 ports, eight base addresses, read/write remembered in the GAL.** An earlier plan took read/write from an address line and used 64 ports. With the GAL that is not needed. This entry covers the timing in [how-it-works.md](how-it-works.md).

**D12. An empty socket must not hang the machine.** The GAL holds `/WAIT` only when the FPU's SENSE pin shows a chip is present. A timeout was considered and rejected: the FPU makes the processor wait on purpose during normal transfers, with no stated limit, so a timeout would sometimes cut in and return wrong data. That is worse than stopping.

## Driver

**D1. A library, not part of the ROM.** Calls into RomWBW's HBIOS switch memory banks, which suits disks. FPU operations are short and there are many of them, and the call would cost more than the work.

**D3. Built around keeping numbers in the chip.** Moving numbers costs more than calculating. So the driver offers operations between the chip's own registers, not only complete "add these two" calls.

**D4. A fast path for ordinary commands.** `FPU_SEQ_RR` knows what the chip will answer and checks for just that. Anything unexpected falls back to the full, careful version. 120 T-states a command in the simulator against 334.

**D5. The base address is set at run time.** `FPU_SET_BASE` rewrites the port number inside each instruction once, so nothing is slower afterwards. The driver must therefore be in RAM.

**D13. Look before writing.** `FPU_INIT` reads the chip's state first and sends an abort only if something is unfinished. The MC68881 accepts an abort at any time. For the MC68882 Motorola calls it undefined.

**D14. A lock, not long interrupt blackouts.** Interrupts are off only while the bytes of one number move. A one-byte lock stops two parts of a program using the chip at once.

## C library

**D2. A z88dk math backend.** Ordinary C `float` and `double` code compiles straight to calls that use the card. No compiler changes.

**D15. 32-bit first.** Single precision is a format the chip and the compiler share, so nothing needs converting.

**D16. `double` is stored in Microsoft format.** z88dk's compiler has no IEEE 64-bit mode; its only 64-bit format is Microsoft's, MBF64. The compiler writes constants that way and passes arguments that way, so memory has to hold it. The library converts on the way to the chip and back. The chip's format holds three bits fewer, so the last three bits of an MBF64 value are dropped.

## Demos

**D7. Compared with software floating point, not fixed point.** Hand-tuned fixed point is a different thing, and for a shallow Mandelbrot it competes well with the card.

**D17. The deep zoom draws coarse first.** A whole recognisable picture appears in about a sixtieth of the time and then sharpens. No point is computed twice.

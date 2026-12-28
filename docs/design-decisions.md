# Design decisions

The numbers match the labels in the code comments. A few are missing because later decisions replaced them.

## Hardware

### D8: 80-pin connector

The FPU and the Z180 run from separate clocks, so the FPU needs a way to hold the Z180 until it's ready. `/WAIT` does that, and on RCBus it's on pin 65, which a 40-pin card doesn't have. A 40-pin version would depend on a fixed number of wait states always being enough, and I didn't want to go looking for marginal timing faults.

### D10: a GAL for the glue logic

The first design used four 74HCT chips. It couldn't meet the FPU's timing, because the strobe has to be delayed by clocked logic. A GAL has the flip-flops for that and can be reprogrammed if the timing is wrong. The downside is that you need a programmer to build the card.

### D11: 32 ports with a latched R/W

An earlier version took R/W from an address line and used up 64 ports. Latching it in the GAL cut that to 32 and left room for eight base addresses. The timing is explained in [how-it-works.md](how-it-works.md).

### D12: SENSE controls /WAIT

If the FPU socket is empty, nothing ever answers, and a card that simply held `/WAIT` would lock up the machine. The GAL only drives `/WAIT` when the SENSE pin shows there's a chip fitted.

I also considered a timeout. The FPU deliberately delays its answer during some normal transfers, though, and the manual gives no upper limit, so a timeout could cut off a good transfer and return bad data.

## Driver

### D1: a library instead of a ROM driver

RomWBW drivers are called through HBIOS, which switches memory banks on each call. The switching would take longer than most FPU operations. The driver is linked into each program and goes straight to the ports.

### D3: register operations

Moving numbers takes longer than calculating with them. The driver has entry points for working directly on FP0 to FP7, so a loop can keep its values in the chip.

### D4: a fast path

`FPU_SEQ_RR` checks for the one response it expects and falls back to the full decoder for anything else. In the simulator that's 120 T-states per command, down from 334.

### D5: base address set at run time

`FPU_SET_BASE` patches the port number into each I/O instruction, so there's no cost afterwards. It does mean the driver has to run from RAM.

### D13: read before aborting

`FPU_INIT` reads the Response register first and only sends an abort if there's an unfinished operation. An MC68881 accepts an abort at any time, but on an MC68882 the result is undefined unless an operation is open.

### D14: a lock

Interrupts are disabled only while the bytes of an operand are being moved. A one-byte lock covers the rest of the operation, which could otherwise keep interrupts off for up to 71 ms.

## C libraries

### D2: a z88dk math backend

C code using `float` or `double` compiles to calls into the library, with no changes to the compiler.

### D15: 32-bit came first

The compiler and the FPU both use IEEE single precision, so no conversion is needed.

### D16: doubles are stored as MBF64

The only 64-bit format in z88dk's sccz80 compiler is Microsoft's MBF64. The compiler writes constants and passes arguments in that format, so the library has to keep values in it and convert them on the way to and from the FPU. MBF64 has three more mantissa bits than an IEEE double, and those are dropped.

## Demos

### D7: compared with software floating point

A hand-tuned fixed-point Mandelbrot can keep up with the card at low zoom, but that would be comparing two different kinds of arithmetic.

### D17: the deep zoom draws coarse first

You get a complete rough picture in about a sixtieth of the total time, and later passes fill in the detail. Points from the earlier passes are reused.

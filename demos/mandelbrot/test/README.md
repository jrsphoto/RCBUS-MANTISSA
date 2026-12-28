# What one Mandelbrot step costs

Two programs, both meant for the board. The simulator will run them, but its
model of the MC68882 charges nothing for the chip's own time, so a card
figure from it is about 1.7x optimistic. See F12 in the open issues.

| File | What it answers |
|---|---|
| `step_bench.asm` + `step_bench.c` | the card's cost a step, three ways of driving the chip, with the chip reinitialised before each |
| `sw_compare.asm` + `sw_compare.c` | the card against software 32-bit float, and where the card's time goes |
| `points.h` | five points that stay inside the set past 25,000 steps |

Two things to keep in mind when adding to these.

**A point that escapes makes the card look faster than it is.** Once z is
infinity the chip answers quickly, so a timing loop has to use a point that
stays inside the set. `points.h` says which do and why.

**A test that leaves the chip mid-dialogue poisons every test after it.**
`step_bench` prices the bus by reading and writing the control registers
outside the protocol, and that is why those two runs come last and call
`cl_start` afterwards. An earlier version had them in the middle, and the
loop that followed reported every point escaping on its first step.

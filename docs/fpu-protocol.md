# FPU protocol

This is how the Z180 talks to the MC68882 through its coprocessor interface registers (CIRs). Section and table numbers refer to the User's Manual.

Registers are given as offsets from the card's base address. At the default base of `$40`, offset `$0A` is port `$4A`. The full list is in [io-map.md](io-map.md).

A program writes a 16-bit command word to the Command register (`$0A`, `$0B`), then reads the Response register (`$00`, `$01`) to find out what the FPU wants next.

## A. Response register

Read the upper byte at `$00` first, then the lower byte at `$01`. Always read both, because the PF bit is in the lower one.

| Bits | Field |
|---|---|
| 15 | `CA`, come again |
| 14 | `PC`, pass the program counter |
| 13 | `DR`, direction; 0 is toward the FPU |
| 12-11 | primitive code |
| 10-8 | valid `<ea>` class |
| 7-0 | length in bytes |

The `<ea>` class depends on the operand size, so the upper byte is different for a 4-byte and an 8-byte transfer. This table is from Table 7-7 and sections 7.4.2 and 7.5.1.

| Response word | Upper byte | Meaning and required Z180 action |
| :--- | :---: | :--- |
| `0x0802` | `0x08` | Null, idle (`CA=0`, `PF=1`): the FPU is idle. Wait for this one. |
| `0x0800` | `0x08` | Null, running (`CA=0`, `PF=0`): executing, but no service is wanted. |
| `0x0900` | `0x09` | Null (`CA=0`, `IA=1`): still running, and interrupts may be serviced. |
| `0x8900` | `0x89` | Null, come again (`CA=1`, `IA=1`): a command was written while the FPU was still busy and has been held. Keep polling. |
| `0x1504` / `0x1608` / `0x160C` | `0x15` / `0x16` | Transfer data TO the FPU, MC68882 (`CA=0`, `DR=0`): single, double, extended. Write that many bytes to the Operand CIR, MSB first. The MC68882 uses `CA=0` for single, double and extended (7.5.1.2). |
| `0x9504` / `0x9608` / `0x960C` | `0x95` / `0x96` | Transfer data TO the FPU, MC68881 (`CA=1`, `DR=0`): the same request with come-again set. An MC68882 answers in this form for the integer formats. |
| `0x3104` / `0x3208` / `0x320C` | `0x31` / `0x32` | Transfer data FROM the FPU, MC68882 (`CA=0`, `DR=1`): read that many bytes from the Operand CIR, MSB first. |
| `0xB104` / `0xB208` / `0xB20C` | `0xB1` / `0xB2` | Transfer data FROM the FPU, MC68881 (`CA=1`, `DR=1`). |
| `0x1C0B`, `0x1C31`-`0x1C36`, `0x5C30` | `0x1C` / `0x5C` | Take pre-instruction exception: `0x0B` F-line emulator, `0x31`-`0x36` the floating-point vectors (inexact, divide by zero, underflow, operand error, overflow, signalling NaN), `0x5C30` branch or set on unordered. |
| `0x1D0D`, `0x1D31`-`0x1D36` | `0x1D` | Take mid-instruction exception: `0x0D` is coprocessor protocol violation, meaning the driver accessed a register the FPU wasn't expecting. |
| `0x810C` / `0xA10C` | `0x81` / `0xA1` | Transfer multiple coprocessor registers (FMOVEM), memory to FPCP and FPCP to memory. Not a single-operand transfer. |
| `0x8C00`-`0x8C07` | `0x8C` | Transfer single main processor register D0-D7. Only for `<ea>` = data register direct, which this card never uses. |

The MC68881 and MC68882 forms of a transfer request differ only in the `CA` bit. If you mask off bit 15 before comparing the upper byte, the code will accept either chip.

## B. Byte order

The FPU is big-endian. The most significant byte goes to `$10`, the next to `$11`, then `$12` and `$13`, and then back to `$10` (10.1.3). An 8-byte double goes out like this:

| Byte | 7 (sign, exponent) | 6 | 5 | 4 | 3 | 2 | 1 | 0 |
|---|---|---|---|---|---|---|---|---|
| Offset | `$10` | `$11` | `$12` | `$13` | `$10` | `$11` | `$12` | `$13` |

One and two-byte operands use only the first one or two ports. The simulator reports a protocol violation if a byte goes to the wrong one.

The driver keeps doubles in memory in little-endian order, so it starts at the last byte and works backwards. That puts the bytes in the right order without a separate swap.

## C. Command words

The layout is from section 7.5.1, and the simulator decodes every command word the driver sends the same way.

| Bits | Field | Values |
| :--- | :--- | :--- |
| 15-13 | opclass | `000` register to register, `010` external operand to register, `011` register to external operand |
| 12-10 | source | for opclass `000` the source register; for `010` and `011` the format of the external operand |
| 9-7 | destination | the FPU register `FP0`-`FP7` |
| 6-0 | opmode | the operation |

In other words, a command word is `(opclass << 13) | (source << 10) | (register << 7) | opmode`. For example, `FMOVE.D <ea>, FP0` is
`010` + `101` + `000` + `$00` = `0x5400`, and `fmul.x fp4,fp4` is
`000` + `100` + `100` + `$23` = `0x1223`.

These are the source formats:

| Specifier | Format | Bytes | Note |
| :---: | :--- | :---: | :--- |
| `000` | long word integer | 4 | converted by the FPU in both directions |
| `001` | single precision | 4 | |
| `010` | extended precision | 12 | sign and 15-bit exponent, 16 unused bits, then a 64-bit mantissa with an explicit integer bit |
| `011` | packed decimal | 12 | needs BCD conversion; the driver rejects it |
| `100` | word integer | 2 | |
| `101` | double precision | 8 | |
| `110` | byte integer | 1 | |
| `111` | no external operand | 0 | `FMOVECR`, which takes its value from the FPU's own ROM |

The FPU converts everything to 80-bit extended as it's loaded, so the Z180 doesn't need any conversion code for integers or single precision.

### Commands for doubles in memory

To load a double and operate on it, start with `0x5400` and OR in the destination register shifted left by 7, plus the opmode. The last two rows load constants from the FPU's ROM.

| Operation | Command Word (`FP0` dest) | Action |
| :--- | :---: | :--- |
| `FMOVE.D <ea>, FP0` | `0x5400` | Load 64-bit IEEE double into `FP0` |
| `FMOVE.D <ea>, FP1` | `0x5480` | Load 64-bit IEEE double into `FP1` |
| `FMOVE.D FP0, <ea>` | `0x7400` | Store `FP0` out as 64-bit IEEE double |
| `FMOVE.D FP1, <ea>` | `0x7480` | Store `FP1` out as 64-bit IEEE double |
| `FSQRT.D <ea>, FP0` | `0x5404` | `FP0 = sqrt(x)` |
| `FLOGN.D <ea>, FP0` | `0x5414` | `FP0 = ln(x)` |
| `FLOG10.D <ea>, FP0` | `0x5415` | `FP0 = log10(x)` |
| `FETOX.D <ea>, FP0` | `0x5410` | `FP0 = e^x` |
| `FSIN.D <ea>, FP0` | `0x540E` | `FP0 = sin(x)` (radians) |
| `FCOS.D <ea>, FP0` | `0x541D` | `FP0 = cos(x)` (radians) |
| `FTAN.D <ea>, FP0` | `0x540F` | `FP0 = tan(x)` (radians) |
| `FATAN.D <ea>, FP0` | `0x540A` | `FP0 = atan(x)` (radians) |
| `FSINCOS.D <ea>, FP1:FP0` | `0x5431` | `FP0 = sin(x)` and `FP1 = cos(x)` |
| `FADD.D <ea>, FP0` | `0x5422` | `FP0 = FP0 + x` |
| `FSUB.D <ea>, FP0` | `0x5428` | `FP0 = FP0 - x` |
| `FMUL.D <ea>, FP0` | `0x5423` | `FP0 = FP0 * x` |
| `FDIV.D <ea>, FP0` | `0x5420` | `FP0 = FP0 / x` |
| `FMOVECR #0x00, FP0` | `0x5C00` | Load pi into `FP0` |
| `FMOVECR #0x0C, FP0` | `0x5C0C` | Load e into `FP0` |

## D. Condition tests

The Condition register (`$0E`, `$0F`) is for testing the result of a comparison (7.2.7).

1. Wait for the FPU to be idle.
2. Write the predicate to the Condition register, upper byte first. The predicate is six bits, so the upper byte is always zero.
3. Read the Response register. The answer is in `TF`, bit 0 of the lower byte.

There are two sets of 16 predicates. `$00` to `$0F` are what the manual calls IEEE aware (4.4.2), and `$10` to `$1F` are IEEE nonaware (4.4.1). They test the same things, but the nonaware set signals `BSUN` if one of the operands was a NaN. The aware set never does, so use that one unless you want the exception.

| Code | Aware (`$0x`) | Nonaware (`$1x`) | True when |
| :---: | :--- | :--- | :--- |
| `$x0` | `F` | `SF` | never |
| `$x1` | `EQ` | `SEQ` | `Z` |
| `$x2` | `OGT` | `GT` | not (`NAN` or `Z` or `N`) |
| `$x3` | `OGE` | `GE` | `Z` or not (`NAN` or `N`) |
| `$x4` | `OLT` | `LT` | `N` and not (`NAN` or `Z`) |
| `$x5` | `OLE` | `LE` | `Z` or (`N` and not `NAN`) |
| `$x6` | `OGL` | `GL` | not (`NAN` or `Z`) |
| `$x7` | `OR` | `GLE` | not `NAN` |
| `$x8` | `UN` | `NGLE` | `NAN` |
| `$x9` | `UEQ` | `NGL` | `NAN` or `Z` |
| `$xA` | `UGT` | `NLE` | `NAN` or not (`N` or `Z`) |
| `$xB` | `UGE` | `NLT` | `NAN` or `Z` or not `N` |
| `$xC` | `ULT` | `NGE` | `NAN` or (`N` and not `Z`) |
| `$xD` | `ULE` | `NGT` | `NAN` or `Z` or `N` |
| `$xE` | `NE` | `SNE` | not `Z` |
| `$xF` | `T` | `ST` | always |

`N`, `Z` and `NAN` are bits 27, 26 and 24 of the FPSR. Every operation that produces a floating-point result changes them, so do the test straight after the comparison.

`FCMP` sets them from destination minus source. `fcmp.x fp6,fp4` followed by `OGT` asks whether `fp4` is greater than `fp6`.

This driver leaves the `BSUN` exception disabled in the FPCR, so a `BSUN` sets a bit in the FPSR and the FPU carries on. If it were enabled, the FPU would answer `0x5C30`, which is listed in section A.

## E. Differences from the MC68881

Code written for an MC68881 can fail on an MC68882 in the first three of these cases (7.2.2, 7.2.10 and 7.5.1). The fourth applies to both chips.

### Passing the program counter

If any arithmetic exception is enabled in the FPCR, the first response to a general instruction has `PC` set. The Z180 then has to write a program counter value to the Instruction Address register at `$18` before doing anything else. An MC68881 lets you skip this, but an MC68882 reports a protocol violation. The driver keeps all the exceptions disabled, so `PC` is never set.

### Aborting

You can write to the `AB` bit of the Control register from the time a command is written until its last register access. At any other time the result is undefined on an MC68882. An MC68881 accepts an abort whenever it gets one, so don't copy startup code from an MC68881 driver that sends an abort to reset the chip.

### Delay after an operand

Wait at least three FPU clocks after the last operand transfer before reading the Response register for a new instruction, or you may get false protocol violations (7.5.1). That's 120 ns at 25 MHz. A Z180 at 18.432 MHz can't get there that quickly, so the driver doesn't add a delay.

### Operand lengths

Apart from byte and word operands, lengths are always a multiple of four bytes (10.1.3). A double takes two passes over the four Operand ports and an extended takes three.

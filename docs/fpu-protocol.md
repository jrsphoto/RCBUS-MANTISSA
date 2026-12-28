# Z180 Coprocessor Interface Register (CIR) Protocol

> Registers are named by their offset from the card's base, which is what the hardware fixes. The base is one of eight settings on SW1 and is $40 on the author's machine, so base + `$0A` is port `$4A` there: see `docs/io-map.md`. The driver takes the base at run time through `FPU_SET_BASE`, so nothing below assumes a particular one.

In non-68000 peripheral mode, the Z180 communicates with the MC68882 by writing a 16-bit command word to the **Command CIR** (base + `$0A`, `$0B`) and stepping through the **Response CIR** (base + `$00`, `$01`) handshake primitives.

## A. Key Response CIR Primitives (read from base + `$00` MSB, base + `$01` LSB)

When polling the Response CIR, inspect the upper byte (base + `$00`) first, then read the lower byte (base + `$01`) to complete the 16-bit handshake. Whether the lower byte may be left unread is open: see F1.

Checked against the User's Manual Table 7-7 and sections 7.4.2 and 7.5.1 on
2026-12-13. The primitive is a 16-bit word: bit 15 `CA` (come again), bit 14
`PC` (pass program counter), bit 13 `DR` (direction, 0 = to the FPU), bits
12-11 the primitive code, bits 10-8 the valid `<ea>` class, bits 7-0 the
length in bytes. The `<ea>` class changes with operand size, because operands
above four bytes are memory only, so the upper byte differs between a long
and a double and it is not enough to match on one upper byte and three
lengths.

| Response word | Upper byte | Meaning and required Z180 action |
| :--- | :---: | :--- |
| **`0x0802`** | `0x08` | **Null, idle (`CA=0`, `PF=1`):** nothing is executing and nothing is expected. This is the one to wait for. |
| **`0x0800`** | `0x08` | **Null, running (`CA=0`, `PF=0`):** executing, but no service is wanted. |
| **`0x0900`** | `0x09` | **Null (`CA=0`, `IA=1`):** as above, and pending interrupts may be serviced. Not an idle indication: `PF=0`. |
| **`0x8900`** | `0x89` | **Null, come again (`CA=1`, `IA=1`):** a command was written while the FPU was still busy and has been held. Keep polling. |
| **`0x1504` / `0x1608` / `0x160C`** | `0x15` / `0x16` | **Transfer data TO the FPU, MC68882** (`CA=0`, `DR=0`): single, double, extended. Write that many bytes to the Operand CIR, MSB first. The MC68882 uses `CA=0` for single, double and extended (7.5.1.2). |
| **`0x9504` / `0x9608` / `0x960C`** | `0x95` / `0x96` | **Transfer data TO the FPU, MC68881** (`CA=1`, `DR=0`): the same request with come-again set. An MC68882 answers in this form for the integer formats. |
| **`0x3104` / `0x3208` / `0x320C`** | `0x31` / `0x32` | **Transfer data FROM the FPU, MC68882** (`CA=0`, `DR=1`): read that many bytes from the Operand CIR, MSB first. |
| **`0xB104` / `0xB208` / `0xB20C`** | `0xB1` / `0xB2` | **Transfer data FROM the FPU, MC68881** (`CA=1`, `DR=1`). |
| **`0x1C0B`, `0x1C31`-`0x1C36`, `0x5C30`** | `0x1C` / `0x5C` | **Take pre-instruction exception:** `0x0B` F-line emulator, `0x31`-`0x36` the floating-point vectors (inexact, divide by zero, underflow, operand error, overflow, signalling NaN), `0x5C30` branch or set on unordered. |
| **`0x1D0D`, `0x1D31`-`0x1D36`** | `0x1D` | **Take mid-instruction exception:** `0x0D` is **coprocessor protocol violation**, which is how the FPU reports that the driver accessed a CIR it was not expecting. |
| **`0x810C` / `0xA10C`** | `0x81` / `0xA1` | **Transfer multiple coprocessor registers** (FMOVEM), memory to FPCP and FPCP to memory. Not a single-operand transfer. |
| **`0x8C00`-`0x8C07`** | `0x8C` | **Transfer single main processor register** D0-D7. Only for `<ea>` = data register direct, which this card never uses. |

The `CA` bit is the only difference between the MC68881 and MC68882 forms of a
transfer request, so masking bit 15 off before comparing the upper byte accepts
either chip.

---

## B. Endianness & Byte Streaming Over the `Operand CIR` (base + `$10` to `$13`)

- **MC68882 Byte Order:** Big-endian, most significant byte to base + `$10` and least to base + `$13`. In an 8-bit interface every byte of the 32-bit register is addressed separately (10.1.3), so the bytes of an operand go to `$10`, `$11`, `$12`, `$13` and then round again. For a 64-bit IEEE-754 `double` (8 bytes), write:
  1. Byte 7 (sign and the upper 7 bits of the exponent) → base + `$10`
  2. Byte 6 → base + `$11`
  3. Byte 5 → base + `$12`
  4. Byte 4 → base + `$13`
  5. Byte 3 → base + `$10`
  6. Byte 2 → base + `$11`
  7. Byte 1 → base + `$12`
  8. Byte 0 (LSB of the mantissa) → base + `$13`
- An operand of one or two bytes uses only the first one or two of the four ports. The device model treats a byte sent to the wrong one of the four as a protocol violation, so the driver's order is checked rather than merely intended.
- **Z80 / Z180 Little-Endian RAM Layout:** Standard C compilers on Z80/Z180 (`z88dk`, `SDCC`, `Hi-Tech C`) store 64-bit `double` values in RAM in little-endian order (`[ptr+0]` = LSB, `[ptr+7]` = MSB).
- **Zero-Overhead Byte Swap:** Point `HL` to `ptr + 7` and stream bytes down to `ptr + 0` (decrementing `HL` after each byte). The Z180 sends the exact big-endian sequence the MC68882 expects without any extra byte-swapping instructions.

---

## C. Common 16-Bit MC68882 Command Words (`Command CIR` @ base + `$0A`, `$0B`)

### The general layout

Verified against the User's Manual 7.5.1 and checked field by field against
the device model, which decodes every command word the driver sends
(open issue F3):

| Bits | Field | Values |
| :--- | :--- | :--- |
| 15-13 | opclass | `000` register to register, `010` external operand to register, `011` register to external operand |
| 12-10 | source | for opclass `000` the source register; for `010` and `011` the format of the external operand |
| 9-7 | destination | the FPU register `FP0`-`FP7` |
| 6-0 | opmode | the operation |

So a command word is `opclass | (source << 10) | (register << 7) | opmode`,
and nothing else goes into it. `FMOVE.D <ea>, FP0` is
`010` + `101` + `000` + `$00` = `0x5400`, and `fmul.x fp4,fp4` is
`000` + `100` + `100` + `$23` = `0x1223`.

The source specifier and the operand length that goes with it:

| Specifier | Format | Bytes | Note |
| :---: | :--- | :---: | :--- |
| `000` | long word integer | 4 | the FPU converts on the way in and out |
| `001` | single precision | 4 | |
| `010` | extended precision | 12 | sign and 15-bit exponent, 16 bits of nothing, then a 64-bit mantissa with an explicit integer bit |
| `011` | packed decimal | 12 | needs BCD conversion; the driver rejects it |
| `100` | word integer | 2 | |
| `101` | double precision | 8 | |
| `110` | byte integer | 1 | |
| `111` | no external operand | 0 | `FMOVECR`, which takes its value from the FPU's own ROM |

Because the FPU converts, an integer or a single-precision value can be
loaded with no conversion code on the Z180 at all: the register always ends
up holding the same 80-bit extended value.

### The double memory-operand form

Format for memory-to-register (`R/M = 1`) with 64-bit IEEE double source (`Source Specifier = 101` = `5`):
`0101 0100 0000 0000` (`0x5400`) OR'd with `(Dest_FPn << 7)` OR'd with `Opcode`:

| Operation | Command Word (`FP0` dest) | Action |
| :--- | :---: | :--- |
| **`FMOVE.D <ea>, FP0`** | `0x5400` | Load 64-bit IEEE double into `FP0` |
| **`FMOVE.D <ea>, FP1`** | `0x5480` | Load 64-bit IEEE double into `FP1` |
| **`FMOVE.D FP0, <ea>`** | `0x7400` | Store `FP0` out as 64-bit IEEE double |
| **`FMOVE.D FP1, <ea>`** | `0x7480` | Store `FP1` out as 64-bit IEEE double |
| **`FSQRT.D <ea>, FP0`** | `0x5404` | `FP0 = sqrt(x)` |
| **`FLOGN.D <ea>, FP0`** | `0x5414` | `FP0 = ln(x)` |
| **`FLOG10.D <ea>, FP0`** | `0x5415` | `FP0 = log10(x)` |
| **`FETOX.D <ea>, FP0`** | `0x5410` | `FP0 = e^x` |
| **`FSIN.D <ea>, FP0`** | `0x540E` | `FP0 = sin(x)` (radians) |
| **`FCOS.D <ea>, FP0`** | `0x541D` | `FP0 = cos(x)` (radians) |
| **`FTAN.D <ea>, FP0`** | `0x540F` | `FP0 = tan(x)` (radians) |
| **`FATAN.D <ea>, FP0`** | `0x540A` | `FP0 = atan(x)` (radians) |
| **`FSINCOS.D <ea>, FP1:FP0`** | `0x5431` | Simultaneously computes `FP0 = sin(x)` and `FP1 = cos(x)` |
| **`FADD.D <ea>, FP0`** | `0x5422` | `FP0 = FP0 + x` |
| **`FSUB.D <ea>, FP0`** | `0x5428` | `FP0 = FP0 - x` |
| **`FMUL.D <ea>, FP0`** | `0x5423` | `FP0 = FP0 * x` |
| **`FDIV.D <ea>, FP0`** | `0x5420` | `FP0 = FP0 / x` |
| **`FMOVECR #0x00, FP0`** | `0x5C00` | Load ROM constant $\pi$ (`3.1415926535897932385...`) into `FP0` |
| **`FMOVECR #0x0C, FP0`** | `0x5C0C` | Load ROM constant $e$ (`2.7182818284590452354...`) into `FP0` |

---

## D. The Condition CIR (base + `$0E`, `$0F`)

How the Z180 asks the FPU a yes-or-no question about a comparison
(User's Manual 7.2.7). Verified against the device model, which evaluates
all 32 predicates, on 2026-12-23.

1. Wait for the FPU to be idle.
2. Write the predicate to the Condition CIR, upper byte then lower. The
   predicate is six bits, so the upper byte is always zero.
3. Read the Response CIR. The FPU answers a null primitive with the answer in
   **`TF`, bit 0 of the lower byte**. There is no operand traffic and the FPU
   is left idle.

The predicates. `$00`-`$0F` are the IEEE aware tests (User's Manual 4.4.2)
and `$10`-`$1F` the IEEE nonaware ones (4.4.1); the two sets share these
expressions exactly and differ only in that the nonaware set signals `BSUN`
on an unordered comparison. The names read backwards until you see why: code
that is aware of IEEE unordered results wants a defined answer and no
exception, and code that is not aware of them wants to be told. Where no NaN
can arise both sets give the same answer, and the aware set is the better
default because it cannot signal at
all.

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

`N`, `Z` and `NAN` are bits 27, 26 and 24 of the FPSR, its condition code
byte. **Every operation that produces a floating-point result writes that
byte**, not only `FCMP` and `FTST`. So a conditional test has to come
immediately after the comparison it belongs to; arithmetic in between reads
the wrong codes. For `FCMP` the codes come from destination minus source, so
`fcmp.x fp6,fp4` followed by `OGT` asks whether `fp4` is greater than `fp6`.

`BSUN` with the FPCR exception enables clear, which is what this driver
relies on, sets a bit in the FPSR and carries on. With the enable set the FPU
would answer the pre-instruction exception `0x5C30` instead, which is in
section A's table.

---

## E. MC68882 rules the MC68881 does not have

From the User's Manual sections 7.2.2, 7.2.10 and 7.5.1. These are the places
where code written against the MC68881 will fail on an MC68882.

- **Pass the program counter when asked.** If any arithmetic exception is
  enabled in the FPCR, the first primitive of a general instruction has `PC`
  set, and the main processor must write a program counter value to the
  Instruction Address CIR at base + `$18` as the first thing it does. The
  MC68881 lets this be ignored; the MC68882 answers a protocol violation.
  With all FPCR exception enables clear, `PC` is never set and the register
  is never needed. Keeping traps disabled is the simpler of the two options,
  and the one this driver relies on.

- **Abort only inside the abort window.** A write to the `AB` bit of the
  Control CIR is recognised from the write of a command to the last CIR
  access that command needs. Outside that window the MC68882 calls the result
  undefined, where the MC68881 treats any write to the Control CIR as an
  abort and resets its bus interface. A driver that writes an abort to put a
  freshly powered FPU into a known state is relying on MC68881 behaviour.

- **Leave three FPU clocks after the last operand transfer.** The main
  processor must not read the Response CIR to start a new instruction less
  than three FPU clocks after the previous instruction's last operand
  transfer, or spurious protocol violations can occur (7.5.1). At 25 MHz that
  is 120 ns; a Z180 at 18.432 MHz cannot write a command and read a response
  that fast, so this is satisfied with room to spare.

- **Operands are a multiple of four bytes.** Except for byte and word
  immediates, the FPCP never asks for a length that is not a multiple of
  four (10.1.3). A double is two passes over the four Operand CIR ports; an
  extended is three.

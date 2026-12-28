# Programming guide

## Which way to use the card

```
  Is it mostly sqrt, sin, cos, log, exp or divide?
      yes --> write C, use the math library
      no  --> is it a loop doing many sums on a few numbers?
                 yes --> write that loop in assembly, keep the numbers in FP0-FP7
                 no  --> software float is probably faster
```

[Writing fast code](writing-fast-code.md) has the measurements behind that.

## From C

Copy `software/examples/hello`. It has a source file and a build script that work, and the script shows the options z88dk needs.

Pick one library for the whole program:

| | `float` | `double` |
|---|---|---|
| File | `mathlib/mc68882_f32.asm` | `mathlib/mc68882_f64.asm` |
| Digits | about 7 | about 16 |
| One sum or multiply | 183 us (measured) | 394 us (simulated; expect more) |

They cannot be mixed: both supply the same names.

Declare and call these:

```c
extern int fpu_start(void);   /* once, before any maths. 0 = the card answered */
extern int fpu_errno(void);   /* last error, 0 = none. Reading it clears it */
```

A maths operation that fails gives zero, because C has nowhere to report an error. Call `fpu_errno()` after a calculation that matters.

### What works

`+ - * /`, all comparisons, conversion to and from integers, and:

`sqrt sin cos tan asin acos atan sinh cosh tanh exp exp2 exp10 log log2 log10 fabs`

### What does not, yet

| | What happens | Do this instead |
|---|---|---|
| `printf("%f")` | does not link | print a scaled whole number: `printf("%ld", (long)(x * 1000.0))` |
| `pow` | does not link | `exp(y * log(x))` when x is above zero |
| `floor`, `ceil` | do not link | convert to `long` and back, which rounds toward zero |

## From assembly

Include `software/driver/mc68882.z80`, call `FPU_INIT` once, then use the entry points. Each one has a comment saying what it takes and returns.

| Entry | Does |
|---|---|
| `FPU_INIT` | find the FPU and get it ready |
| `FPU_SET_BASE` | use a base address other than `$40` |
| `FPU_LOAD_FPN`, `FPU_STORE_FPN` | move a number in or out of any register, in any format but packed decimal |
| `FPU_OP_RR` | one operation between two registers |
| `FPU_SEQ_RR` | a list of them, the quickest way |
| `FPU_TEST_COND` | ask a question about the last result |
| `FPU_ADD`, `FPU_SIN`, `FPU_SQRT` and so on | one complete operation on doubles in memory |
| `FPU_LOAD_PI`, `FPU_LOAD_E` | constants from inside the chip |
| `FPU_SAVE`, `FPU_RESTORE` | the chip's internal state. Not FP0 to FP7: save those yourself |

Three things to know:

- **Errors** come back with carry set and a code in A. `ERR_NO_DEVICE` (2) means nothing answered.
- **IX and IY** are kept. Everything else may change.
- **Doubles** are ordinary little-endian IEEE in memory. The driver turns them round for the chip.

The Mandelbrot in `demos/mandelbrot/src/mandel_kernel.inc` is a good loop to learn from.

## Interrupts

The driver has a lock. An interrupt routine that calls it while the main program is part way through gets `ERR_BUSY` back. It should give up, not wait: the main program cannot finish while the interrupt routine is running.

## Trying it without a card

See the [simulator](../simulator/README.md).

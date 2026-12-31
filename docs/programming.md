# Programming guide

The card helps most with square roots, trig, logs, exponentials and division. A C program that uses a lot of those gets faster just by linking the library. For loops that are mostly adds and multiplies, you'll need assembly that keeps its values in FP0 to FP7, because moving them back and forth costs more than the arithmetic. [Writing fast code](writing-fast-code.md) has the numbers.

## C

Start by copying `software/examples/hello`. Its build script has the z88dk options you need.

There are two libraries, and a program can only use one of them because they define the same names:

| | `float` | `double` |
|---|---|---|
| File | `mathlib/mc68882_f32.asm` | `mathlib/mc68882_f64.asm` |
| Precision | about 7 digits | about 16 digits |
| Time for an add or multiply | 183 us, measured | 394 us, simulated (the real figure will be higher) |

Your program has to declare these two functions:

```c
extern int fpu_start(void);   /* call once before any math; 0 means the card answered */
extern int fpu_errno(void);   /* last error, 0 if none; reading it clears it */
```

If a math operation fails, it returns zero, since C has no way to report the error from `a + b`. Call `fpu_errno()` after anything important.

Arithmetic, comparisons and integer conversions all work, along with these functions:

`sqrt sin cos tan asin acos atan sinh cosh tanh exp exp2 exp10 log log2 log10 fabs`

The ones below aren't written yet and will give you a link error:

| Missing | Workaround |
|---|---|
| `printf("%f")` | print a scaled integer, e.g. `printf("%ld", (long)(x * 1000.0))` |
| `pow` | `exp(y * log(x))`, if x is greater than zero |
| `floor`, `ceil` | convert to `long` and back, which rounds toward zero |

## Assembly

Include `software/driver/mc68882.z80` and call `FPU_INIT` once. Each entry point has a comment describing its inputs and outputs. These are the main ones:

| Entry | Use |
|---|---|
| `FPU_INIT` | finds the FPU and gets it ready |
| `FPU_SET_BASE` | changes the base address from `$40` |
| `FPU_LOAD_FPN`, `FPU_STORE_FPN` | move a number to or from any register, in any format except packed decimal |
| `FPU_OP_RR` | runs one register-to-register operation |
| `FPU_SEQ_RR` | runs a list of them, which is the fastest way |
| `FPU_TEST_COND` | tests the result of a comparison |
| `FPU_ADD`, `FPU_SIN`, `FPU_SQRT` etc. | complete operations on doubles in memory |
| `FPU_LOAD_PI`, `FPU_LOAD_E` | load constants from the chip's ROM |
| `FPU_SAVE`, `FPU_RESTORE` | save the chip's internal state. This doesn't include FP0 to FP7 |

Errors come back with carry set and a code in A. Code 2, `ERR_NO_DEVICE`, means nothing answered. IX and IY are preserved, and you should assume the other registers aren't.

If an operation gets no answer, or an unexpected one, the driver calls `FPU_RESET` before it returns the error. The next operation works again, but FP0 to FP7 hold NaN after a reset, so start the calculation over.

Doubles are stored in memory as normal little-endian IEEE values, and the driver reverses the bytes for the chip.

For an example of a tight loop, look at `demos/mandelbrot/src/mandel_kernel.inc`.

## Drawing on Xosera from C

> The Xosera C library is new and not well tested. It passes its own tests and runs its example on my machine, but that's one machine, and no other programs have used it yet.

It covers pixels, lines, filled boxes, whole rows, palettes, page flipping and a text layer. It doesn't need the FPU card. `software/xosera/xosera.h` lists every call.

```c
#include <stdio.h>
#include "xosera.h"

int main(void)
{
    if (xo_init()) {                    /* 0 means the card answered */
        printf("No Xosera card\n");
        return 1;
    }
    xo_mode(XO_MODE_4BPP2);             /* 320x240, 16 colors, two pages */
    xo_rect(100, 80, 120, 60, 4);
    xo_line(0, 0, 319, 239, 15);
    xo_text_at(1, 2);
    xo_text("Hello");
    getchar();
    xo_exit();                          /* puts the console back */
    return 0;
}
```

To build it, with `XO` set to the path of `software/xosera`:

```
zcc +cpm -create-app -I$XO -Ca-I$XO prog.c $XO/xosera_c.asm -o PROG
```

Always finish with `xo_exit()`, or the console stays hidden. If you need the picture size, call `xo_width()` and `xo_height()` before that, because both return 0 afterwards. Anything you draw off the edge of the screen is left out.

`software/xosera/build.sh c` builds a longer example, `XCDEMO.COM`.

These are times per call, measured on my 18.432 MHz Z180 in the 16-color mode:

| | C | Assembly |
|---|---:|---:|
| one pixel | 51 us | 35 us |
| horizontal run, 40 wide | 182 us | 60 us, or 27 us with `XO_SPAN_D` |
| filled box, 40x40 | 180 us | 1,204 us, drawn as 40 runs |
| whole row, 320 wide | 346 us | 333 us |
| clear the screen | 1,145 us | 1,107 us |
| 40 characters of text | 464 us | 516 us |

C is fine for boxes, rows, clearing and text. For thousands of single pixels or short runs, write that loop in assembly. `software/xosera/build.sh bench` builds the program that measured these.

## Interrupts

The driver uses a lock so that two pieces of code can't be partway through an operation at once. If an interrupt handler calls the driver while the main program has the lock, it gets `ERR_BUSY`. The handler has to give up at that point, because the main program can't release the lock until the handler returns.

## Running without a card

The [simulator](../simulator/README.md) runs all of this on a PC.

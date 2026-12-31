# C math libraries

These let C programs do their math on the MC68882 card. The code is assembly, but you use it from C. It plugs in underneath the z88dk compiler, so ordinary `+ - * /` and `math.h` functions like `sqrt` and `cos` run on the card.

There's a [newer library](../../README.md#the-newer-c-library) for `float` that is quicker and has all of `math.h`, but you have to build the compiler to use it. This one works with an ordinary z88dk install.

| File | Contents |
|---|---|
| `mc68882_f32.asm` | the library for `float` |
| `mc68882_f64.asm` | the library for `double` |
| `mc68882.h` | declares `fpu_start()` and `fpu_errno()` |
| `build.sh` | builds and tests the libraries |
| `test/` | the test and timing programs |

A program can use one library or the other, not both.

## Using it

```c
#include <stdio.h>
#include <math.h>
#include "mc68882.h"

float x, y;

void main(void)
{
    if (fpu_start()) {
        printf("No FPU answered\n");
        return;
    }
    x = 2.0;
    y = sqrt(x) / 3.0;
    printf("%ld millionths\n", (long)(y * 1000000.0));
    printf("errors: %d\n", fpu_errno());
}
```

Set `SW` to the path of the `software` folder. To build with `float`:

```
zcc +cpm -create-app -Cc-fp-mode=ieee -pragma-define:CLIB_32BIT_FLOATS=1 \
    -Cc-D__MATH_MATH32 -Ca-D__MATH_MATH32 -D__MATH_MATH32 \
    -I$SW/mathlib -Ca-I$SW/driver prog.c $SW/mathlib/mc68882_f32.asm -o PROG
```

For `double`, change `float` to `double` in the program and build with:

```
zcc +cpm -create-app -Cc-fp-mode=mbf64 -pragma-define:CLIB_64BIT_FLOATS=1 \
    -I$SW/mathlib -Ca-I$SW/driver prog.c $SW/mathlib/mc68882_f64.asm -o PROG
```

`fpu_start()` looks for the card at port 40h, its default address.

`fpu_errno()` is 0 if every operation since you last called it worked. If one didn't, its result is zero but the ones after it are fine, so check at the end of a calculation and do it again if you get anything else.

`pow`, `floor`, `ceil` and `printf("%f")` aren't written yet. The [programming guide](../../docs/programming.md) has workarounds for them and the full list of functions that work. [`examples/hello`](../examples/hello) is a ready-made program to copy.

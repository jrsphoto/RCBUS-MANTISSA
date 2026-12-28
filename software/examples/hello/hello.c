/* hello.c - the smallest useful program for the MC68882 card.
 *
 * Start here for a program of your own: copy this folder, change this file,
 * run ./build.sh. It uses `float` or `double` depending on how it is built,
 * with no change to the source.
 *
 * Results are printed as scaled whole numbers because printf("%f") does not
 * link against this library yet.
 */
#include <stdio.h>
#include <math.h>

#ifdef USE_DOUBLE
typedef double real;
#else
typedef float real;
#endif

extern int fpu_start(void);     /* call once, first. 0 means the card answered */
extern int fpu_errno(void);     /* last driver error, 0 if none; clears it */

real x, y;

void main(void)
{
    if (fpu_start()) {
        printf("No FPU answered at port 40h\n");
        return;
    }

    x = 2.0;
    y = sqrt(x) * cos(x) / 3.0;                 /* -0.196173 */
    printf("sqrt(2) * cos(2) / 3 = %ld millionths\n", (long)(y * 1000000.0));

    printf("errors: %d\n", fpu_errno());
}

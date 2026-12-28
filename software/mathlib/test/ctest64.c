/* A C program that uses double and nothing else out of the ordinary, to prove
   the backend links and that the compiler's own constants come through it
   correctly. Printing is in integers on purpose: %f with doubles needs more
   of the C library than this stage has built, and what is being checked here
   is the arithmetic, not the formatting. */
#include <stdio.h>

extern int fpu_start(void);
extern int fpu_errno(void);
extern double sqrt(double);

double a, b, c;

void main(void)
{
    long n;

    if (fpu_start()) {
        printf("no FPU answered at $40\n");
        return;
    }

    a = 2.5;
    b = 0.1;
    c = a + b;                  /* 2.6 */
    n = (long)(c * 1000000.0);
    printf("2.5 + 0.1 = %ld millionths\n", n);

    c = a / b;                  /* 25 */
    n = (long)(c * 1000000.0);
    printf("2.5 / 0.1 = %ld millionths\n", n);

    c = sqrt(2.0);              /* 1.4142135623730951 */
    n = (long)(c * 1000000000.0);
    printf("sqrt 2    = %ld billionths\n", n);

    printf("errno %d\n", fpu_errno());
}

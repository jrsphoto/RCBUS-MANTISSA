/* clifford_sw.c - the same attractor as clifford_fpu.z80, in software float.
 *
 * Same parameters, same recurrence, same timer. It computes the points and
 * does not plot them, because the point of the comparison is the arithmetic:
 * four transcendentals, four multiplies and two adds per point. The FPU path
 * is measured the same way, with its plotting compiled out, so the two
 * numbers are of the same thing.
 *
 * Written the way somebody would actually write it in C. The FPU version is
 * hand assembly because keeping the whole recurrence in FP0 to FP7 is the
 * entire point of it, and no compiler calling convention will do that.
 *
 * Far fewer points than the FPU version, because at this speed 200,000 would
 * run for a quarter of an hour. Points per second is a rate, so the counts
 * do not have to match.
 */
#include <stdio.h>
#include <math.h>

extern unsigned int xtimer(void);       /* Xosera XM_TIMER, 0.1 ms a tick */
extern int chkesc(void);                /* 1 once Escape has been pressed */

#define NPOINTS 4000
#define A (-1.4)
#define B ( 1.6)
#define C ( 1.0)
#define D ( 0.7)

main()
{
    float x, y, xn, yn;
    int i, chunk;
    unsigned long ticks;
    unsigned int t0, t1;

    x = 0.0;
    y = 0.0;
    ticks = 0;
    printf("\r\nClifford attractor in software float.\r\n");
    printf("A dot every hundred points:\r\n");

    /* Timed a hundred points at a time: the card's timer is 16 bits of
       0.1 ms and rolls over every 6.55 seconds, which is less than this
       takes for even a few hundred points. */
    for (chunk = 0; chunk < NPOINTS / 100; chunk++) {
        t0 = xtimer();
        for (i = 0; i < 100; i++) {
            xn = sin(A * y) + C * cos(A * x);
            yn = sin(B * x) + D * cos(B * y);
            x = xn;
            y = yn;
        }
        t1 = xtimer();
        ticks += (unsigned int)(t1 - t0);
        printf(".");
        if (chkesc()) {
            printf("\r\nStopped with Escape.");
            break;
        }
    }

    printf("\r\npoints:     %lu\r\n", (unsigned long)(chunk * 100));
    printf("time:       %lu.%lu seconds\r\n", ticks / 10000, (ticks / 1000) % 10);
}

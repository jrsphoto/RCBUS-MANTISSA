/* mandel_sw.c - the same image as mandel_fpu.z80, in z88dk software float.
 *
 * Same coordinates, same 60-iteration limit, same character ramp, same timer,
 * and the iteration is counted the same way, so the two numbers compare
 * directly. Written the way somebody would actually write it in C, which is
 * the comparison that matters: the FPU version is hand assembly because
 * keeping the pixel in FP0 to FP7 is the whole point and no compiler calling
 * convention can do it.
 */
#include <stdio.h>

extern unsigned int xtimer(void);       /* Xosera XM_TIMER, 0.1 ms a tick */
extern int chkesc(void);                /* 1 once Escape has been pressed */

#define COLS    78
#define ROWS    30
#define MAXITER 60

char ramp[] = " .:-=+*#%@";

main()
{
    float cr, ci, zr, zi, zr2, zi2;
    int row, col, it, ix;
    unsigned long iters;
    unsigned long ticks;
    unsigned int t0, t1;
    char buf[COLS + 1];

    iters = 0;
    ticks = 0;
    printf("\r\nMandelbrot in software float, 78x30, 60 iterations\r\n\r\n");

    ci = -1.2;
    for (row = 0; row < ROWS; row++) {
        cr = -2.2;
        t0 = xtimer();
        for (col = 0; col < COLS; col++) {
            zr = 0.0;
            zi = 0.0;
            for (it = 0; it < MAXITER; it++) {
                zr2 = zr * zr;
                zi2 = zi * zi;
                if (zr2 + zi2 > 4.0) break;
                zi = zr * zi;
                zi = zi + zi + ci;
                zr = zr2 - zi2 + cr;
                iters++;
            }
            ix = it / 6;
            if (ix > 9) ix = 9;
            buf[col] = ramp[ix];
            cr = cr + 0.038461538;
        }
        t1 = xtimer();
        ticks = ticks + (unsigned long)(t1 - t0);
        buf[COLS] = 0;
        printf("%s\r\n", buf);
        ci = ci + 0.08;
        if (chkesc()) {
            printf("Stopped with Escape after %d rows.\r\n", row + 1);
            break;
        }
    }
    printf("\r\niterations: %lu\r\n", iters);
    printf("time:       %lu.%lu seconds\r\n", ticks / 10000, (ticks / 1000) % 10);
}

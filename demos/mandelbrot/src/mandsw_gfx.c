/* mandsw_gfx.c - the same 320x240 Mandelbrot in software float.
 *
 * The partner to mandel_gfx.z80. Same window, same iteration limit, same
 * palette, same picture, drawn through the same video calls. The only
 * difference is where the arithmetic happens, which is the whole point: any
 * difference in the time is the FPU and nothing else.
 *
 * Written in C because that is what the comparison is against. Someone
 * choosing between this card and software float writes C, and the FPU path
 * is hand assembly only because the iteration has to stay in FP0 to FP7,
 * which no compiler calling convention will do.
 *
 * Build with ./build.sh swgfx.
 */

#include <stdio.h>

#define COLS    320
#define ROWS    240
#define MAXITER 60

#define XMIN    (-2.2)
#define XSTEP   0.009375        /* 3.0 / 320 */
#define YMAX    1.2
#define YSTEP   0.01            /* 2.4 / 240 */

extern int  vidon(void);
extern void vidrow(unsigned char *buf) __z88dk_fastcall;
extern void vidoff(void);
extern unsigned int xtimer(void);       /* XM_TIMER, 0.1 ms a tick */
extern int  chkesc(void);               /* 1 once Escape is pressed */
extern void pch(int c) __z88dk_fastcall;
extern int  waitkey(void);               /* waits, without the Ctrl-C abort */

unsigned char buf[COLS];

void main(void)
{
    float ci, cr, zr, zi, zr2, zi2;
    unsigned int t0, t1;
    unsigned long ticks = 0, iters = 0;
    int row, col, it, done = 0;

    printf("Mandelbrot in software float, 320x240, %d iterations.\r\n", MAXITER);

    if (vidon()) {
        printf("No Xosera card at $A0.\r\n");
        return;
    }
    printf("A dot every sixteen rows:\r\n");

    ci = YMAX;
    for (row = 0; row < ROWS; row++) {
        t0 = xtimer();
        cr = XMIN;
        for (col = 0; col < COLS; col++) {
            zr = 0.0;
            zi = 0.0;
            zr2 = 0.0;
            zi2 = 0.0;
            it = 0;
            while (it < MAXITER && zr2 + zi2 <= 4.0) {
                zi = zr * zi;
                zi = zi + zi + ci;
                zr = zr2 - zi2 + cr;
                zr2 = zr * zr;
                zi2 = zi * zi;
                it++;
            }
            iters += (unsigned long)it;
            buf[col] = (unsigned char)it;
            cr = cr + XSTEP;
        }
        t1 = xtimer();
        ticks += (unsigned long)(unsigned int)(t1 - t0);
        vidrow(buf);
        ci = ci - YSTEP;

        if ((row & 15) == 15)
            pch('.');
        if (chkesc()) {
            done = row + 1;
            break;
        }
    }

    if (done)
        printf("\r\nStopped with Escape after %d rows.\r\n", done);
    printf("iterations: %lu\r\n", iters);
    printf("time:       %lu.%lu seconds\r\n", ticks / 10000, (ticks / 1000) % 10);
    printf("\r\nPress a key to put the console back.\r\n");
    waitkey();

    vidoff();
}

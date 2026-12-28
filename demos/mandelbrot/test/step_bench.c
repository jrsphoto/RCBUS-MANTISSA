/* One Mandelbrot step on the card, three ways, with the chip reinitialised
   before each so no measurement can contaminate the next. */
#include <stdio.h>
#include "points.h"

extern int cl_start(void);
extern unsigned int cl_run(unsigned int n) __z88dk_fastcall;
extern void cl_way(unsigned int w) __z88dk_fastcall;
extern void cl_point(unsigned char *p) __z88dk_fastcall;
extern unsigned char *cl_zr(void);
extern unsigned char *cl_zi(void);
extern unsigned int mb_now(void);
extern void cl_outs(unsigned int n) __z88dk_fastcall;
extern void cl_ins(unsigned int n) __z88dk_fastcall;
#define N 4000

unsigned char ref[16];
char *NAME[3] = {"waits for every word", "no wait, test every step",
                 "no wait, test every 4th"};

void main(void)
{
    unsigned int t0, t1, w, i, esc;
    unsigned char *p;
    int same;

    for (w = 0; w < 3; w++) {
        if (cl_start()) { printf("no FPU answered\n"); return; }
        cl_point(PTS[0]);
        cl_way(w);
        t0 = mb_now(); esc = cl_run(N); t1 = mb_now();
        same = 1;
        p = cl_zr();
        for (i = 0; i < 8; i++) {
            if (w == 0) ref[i] = p[i]; else if (ref[i] != p[i]) same = 0;
        }
        p = cl_zi();
        for (i = 0; i < 8; i++) {
            if (w == 0) ref[8+i] = p[i]; else if (ref[8+i] != p[i]) same = 0;
        }
        printf("%-25s %5u tenths, %4lu us a step, escaped %u, %s\n",
               NAME[w], (unsigned int)(t1 - t0),
               ((unsigned long)(unsigned int)(t1 - t0) * 100UL) / N, esc,
               w == 0 ? "reference" : (same ? "same answer" : "DIFFERS"));
    }

    /* The two directions of the bus, priced on their own. Last, because
       both ignore the protocol and leave the chip needing a reset. */
    cl_start();
    t0 = mb_now(); cl_ins(2000);  t1 = mb_now();
    printf("40000 response reads  %5u tenths, %4lu ns each\n",
           (unsigned int)(t1 - t0),
           ((unsigned long)(unsigned int)(t1 - t0) * 2500UL) / 1000UL);
    cl_start();
    t0 = mb_now(); cl_outs(2000); t1 = mb_now();
    printf("40000 command writes  %5u tenths, %4lu ns each\n",
           (unsigned int)(t1 - t0),
           ((unsigned long)(unsigned int)(t1 - t0) * 2500UL) / 1000UL);
    cl_start();
}

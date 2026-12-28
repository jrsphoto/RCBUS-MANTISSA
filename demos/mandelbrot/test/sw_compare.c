/* What one Mandelbrot step costs on this machine, measured on the board, and
   where the card's share of it goes. Software 32-bit float against the card
   at 64 bits with every value kept in FP0 to FP7. The Xosera timer counts
   tenths of a millisecond. */
#include <stdio.h>
#include "points.h"

extern unsigned int mb_now(void);
extern unsigned int mb_fpu_iters(unsigned int n) __z88dk_fastcall;
extern unsigned int mb_fpu_iters_c(unsigned int n) __z88dk_fastcall;
extern int mb_fpu_ok(void);
extern unsigned int mb_polls_lo(void);
extern unsigned int mb_polls_hi(void);
extern unsigned int mb_words_lo(void);
extern unsigned int mb_words_hi(void);
extern unsigned int mb_ports(unsigned int n) __z88dk_fastcall;
extern unsigned int mb_nulls(unsigned int n) __z88dk_fastcall;
extern unsigned int mb_run(unsigned int n) __z88dk_fastcall;
extern void mb_mode(unsigned int m) __z88dk_fastcall;
extern unsigned char *mb_zr(void);
extern unsigned char *mb_zi(void);
extern void mb_point(unsigned char *p) __z88dk_fastcall;

#define N  8000
#define NC 1000
float zr, zi, cr, ci, zr2, zi2, t;

unsigned int sw_iters(unsigned int n)
{
    unsigned int i;
    zr = 0.0; zi = 0.0;
    cr = -0.2; ci = 0.1;
    for (i = 0; i < n; i++) {
        t   = zr * zi;
        zr2 = zr * zr;
        zi2 = zi * zi;
        if (zr2 + zi2 > 4.0) break;
        zr  = zr2 - zi2 + cr;
        zi  = t + t + ci;
    }
    return i;
}

void report(char *what, unsigned int t0, unsigned int t1, unsigned int did)
{
    unsigned long el;
    el = (unsigned long)(unsigned int)(t1 - t0);
    printf("%-22s %5u steps in %5lu tenths", what, did, el);
    if (did) printf(", %4lu us a step\n", (el * 100UL) / (unsigned long)did);
    else printf("\n");
}

void main(void)
{
    unsigned int t0, t1, did;
    unsigned long polls, words;

    if (mb_fpu_ok()) { printf("no FPU answered at $40\n"); return; }
    mb_point(PTS[0]);        /* both loops must see the same orbit */

    t0 = mb_now(); did = sw_iters(N);     t1 = mb_now();
    report("software 32-bit", t0, t1, did);
    t0 = mb_now(); did = mb_fpu_iters(N); t1 = mb_now();
    report("card, 64-bit, FP0-7", t0, t1, did);

    t0 = mb_now(); did = mb_fpu_iters_c(NC); t1 = mb_now();
    report("card, counted", t0, t1, did);
    polls = ((unsigned long)mb_polls_hi() << 16) | mb_polls_lo();
    words = ((unsigned long)mb_words_hi() << 16) | mb_words_lo();
    printf("  %lu words sent, %lu reads of the response\n", words, polls);
    if (words) printf("  %lu reads a word x10 (10 means it never waited)\n",
                      (polls * 10UL) / words);


    /* Can the chip take the next command while still working on the last?
       Five points, 2000 steps each, both ways, every byte compared. The
       iteration is chaotic, so one command lost anywhere in 24,000 sends the
       answer somewhere else entirely: matching all sixteen bytes is a strong
       test, not a lucky one. */
    {
        unsigned char a[16], *p;
        int i, k, allsame = 1;
        unsigned int tp = 0, tf = 0;

        for (k = 0; k < NPTS; k++) {
            mb_point(PTS[k]);
            mb_mode(0);
            t0 = mb_now(); mb_run(2000); t1 = mb_now(); tp += (t1 - t0);
            p = mb_zr(); for (i = 0; i < 8; i++) a[i] = p[i];
            p = mb_zi(); for (i = 0; i < 8; i++) a[8 + i] = p[i];

            mb_mode(1);
            t0 = mb_now(); mb_run(2000); t1 = mb_now(); tf += (t1 - t0);
            p = mb_zr();
            for (i = 0; i < 8; i++) if (a[i] != p[i]) allsame = 0;
            p = mb_zi();
            for (i = 0; i < 8; i++) if (a[8 + i] != p[i]) allsame = 0;
            printf("  point %d: %s\n", k, allsame ? "same" : "DIFFERS");
        }
        /* The same loop as the headline figure, same count, same point, so
           the two can be compared at all. */
        mb_point(PTS[0]);
        t0 = mb_now(); mb_fpu_iters(2000); t1 = mb_now();
        printf("2000 via fpu_iters:  %u tenths, %lu us a step\n",
               (unsigned int)(t1 - t0),
               ((unsigned long)(unsigned int)(t1 - t0) * 100UL) / 2000UL);

        /* The escape test on its own: mode 2 is mode 0 plus the test. */
        mb_mode(2);
        t0 = mb_now(); mb_run(2000); t1 = mb_now();
        printf("2000 with the test:  %u tenths, %lu us a step\n",
               (unsigned int)(t1 - t0),
               ((unsigned long)(unsigned int)(t1 - t0) * 100UL) / 2000UL);
        mb_mode(3);
        t0 = mb_now(); mb_run(2000); t1 = mb_now();
        printf("2000 no wait, test/4:%u tenths, %lu us a step\n",
               (unsigned int)(t1 - t0),
               ((unsigned long)(unsigned int)(t1 - t0) * 100UL) / 2000UL);
        mb_mode(0);
        printf("%d steps waiting:    %u tenths, %lu us a step\n",
               NPTS * 2000, tp, ((unsigned long)tp * 100UL) / (NPTS * 2000UL));
        printf("%d steps no waiting: %u tenths, %lu us a step\n",
               NPTS * 2000, tf, ((unsigned long)tf * 100UL) / (NPTS * 2000UL));
        printf("every byte the same: %s\n", allsame ? "YES" : "NO");
    }

    /* The cheapest operation the chip has, sent the same way. */
    t0 = mb_now(); mb_nulls(4000); t1 = mb_now();
    printf("4000 fmove fp0,fp0:   %u tenths\n", (unsigned int)(t1 - t0));

    /* LAST, and on purpose. This reads the Response CIR 40,000 times with no
       regard for the protocol, purely to price a bus access. Doing that
       leaves the chip part way through a dialogue nobody is holding up its
       end of, and everything measured after it comes back wrong: the first
       version of this program had it in the middle, and the loop that
       followed reported every pixel escaping on step one. */
    t0 = mb_now(); mb_ports(2000); t1 = mb_now();
    printf("40000 response reads: %u tenths\n", (unsigned int)(t1 - t0));
    mb_fpu_ok();                      /* put the chip back in a known state */
}

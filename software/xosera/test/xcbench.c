/* xcbench.c - the C library against the assembly one: ./build.sh bench.
 *
 * Each job is done twice, by a C loop calling xosera.h and by an assembly
 * loop in xcbench.asm calling xosera.z80. Both run in the 16-color mode, on
 * the card's own 0.1 ms timer. Every figure includes its loop. The jobs are
 * repeated until a tenth of a millisecond is a small part of the total.
 */
#include <stdio.h>
#include "xosera.h"

extern void a_pixels(void);
extern void a_runs(void);
extern void a_fastruns(void);
extern void a_box(void);
extern void a_rows(const unsigned char *buf) __z88dk_fastcall;
extern void a_clear(void);
extern void a_text(const char *s) __z88dk_fastcall;

#define TESTS 7
static const char *name[TESTS] = {
    "pixel", "run, 40 wide", "same, best asm", "box, 40x40",
    "row, 320 wide", "clear screen", "text, 40 chars"
};
static const unsigned int count[TESTS] = {4000, 5000, 5000, 400, 1200, 400, 400};
static unsigned int tc[TESTS], ta[TESTS];
static unsigned char buf[212];
static const char msg[] = "The quick brown fox jumps over the dogs.";

static void c_job(int n)
{
    int i, x, y;
    switch (n) {
    case 0:
        for (i = 0; i < 4; i++)
            for (y = 0; y < 5; y++)
                for (x = 0; x < 200; x++) xo_pixel(x, y, 7);
        break;
    case 1:
    case 2:
        for (i = 0; i < 25; i++)
            for (y = 0; y < 200; y++) xo_hline(21, 60, y, 7);
        break;
    case 3: for (i = 0; i < 400; i++) xo_rect(21, 60, 40, 40, 7); break;
    case 4:
        for (i = 0; i < 5; i++)
            for (y = 0; y < 240; y++) xo_row(y, buf);
        break;
    case 5: for (i = 0; i < 400; i++) { xo_clear(0); xo_wait(); } break;
    case 6: for (i = 0; i < 400; i++) { xo_text_at(5, 0); xo_text(msg); } break;
    }
    xo_wait();
}

static void a_job(int n)
{
    int i;
    switch (n) {
    case 0: for (i = 0; i < 4; i++) a_pixels(); break;
    case 1: for (i = 0; i < 5; i++) a_runs(); break;
    case 2: for (i = 0; i < 5; i++) a_fastruns(); break;
    case 3: for (i = 0; i < 400; i++) a_box(); break;
    case 4: for (i = 0; i < 5; i++) a_rows(buf); break;
    case 5: for (i = 0; i < 400; i++) a_clear(); break;
    case 6: for (i = 0; i < 400; i++) a_text(msg); break;
    }
    xo_wait();
}

/* t is in units of 0.1 ms, so t * 1000 / count is tenths of a us each. */
static void figure(unsigned int t, unsigned int n)
{
    unsigned long v = (unsigned long)t * 1000 / n;
    printf(" %6lu.%lu", v / 10, v % 10);
}

int main(void)
{
    int n;
    unsigned int t;

    if (xo_init()) {
        printf("No Xosera card\n");
        return 1;
    }
    xo_mode(XO_MODE_4BPP2);
    for (n = 0; n < TESTS; n++) {
        t = xo_timer(); c_job(n); tc[n] = xo_timer() - t;
        t = xo_timer(); a_job(n); ta[n] = xo_timer() - t;
    }
    xo_exit();

    printf("microseconds each      C  assembly\n");
    for (n = 0; n < TESTS; n++) {
        printf("%-15s", name[n]);
        figure(tc[n], count[n]);
        figure(ta[n], count[n]);
        printf("\n");
    }
    return 0;
}

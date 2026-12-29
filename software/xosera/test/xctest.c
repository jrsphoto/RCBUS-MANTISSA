/* xctest.c - test of the C library under the simulator: ./build.sh csim.
 *
 * Draws the shapes listed in xctest_ops.h, which test/check_c.py makes up,
 * and leaves them in the card's memory. check_c.py then works out the same
 * picture its own way and compares every pixel. The checks that need no
 * picture are made here: each prints a line only if it fails.
 *
 * Built with -DREAL (./build.sh creal MODE) it runs on the machine. It then
 * leaves the console's settings and memory alone, checks they come back,
 * and prints a sum of the picture read back from the card, which must be
 * the figure the same build prints in the simulator.
 */
#include <stdio.h>
#include <stdlib.h>
#include "xosera.h"
#include "xctest_ops.h"

static int fails;

static void want(int n, unsigned int got, unsigned int wanted)
{
    if (got != wanted) {
        printf("FAIL %d: got %04x, wanted %04x\n", n, got, wanted);
        fails++;
    }
}

static const unsigned char regs[14] = {
    0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16,
    0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e
};
static unsigned char buf[320];
static unsigned int pal[3], before[14];

static void draw(int from, int to)
{
    const int *p;
    int i;
    for (i = from; i < to; i++) {
        p = ops + i * 6;
        switch (p[0]) {
        case 0: xo_pixel(p[1], p[2], p[5]); break;
        case 1: xo_rect(p[1], p[2], p[3], p[4], p[5]); break;
        case 2: xo_line(p[1], p[2], p[3], p[4], p[5]); break;
        case 3: xo_hline(p[1], p[2], p[3], p[5]); break;
        }
    }
}

int main(void)
{
    int i;
    unsigned int t, sum = 0;

    /* before xo_init and xo_mode, drawing must do nothing and not hang */
    xo_pixel(1, 1, 1);
    xo_rect(0, 0, 10, 10, 1);
    xo_text("x");
    xo_flip();
    xo_exit();

#ifdef REAL
    for (i = 0; i < 14; i++) before[i] = xo_xr_read(regs[i]);
#else
    want(1, xo_vram_read(0), 0);
    /* a console to come back to */
    for (i = 0; i < 14; i++) xo_xr_write(regs[i], before[i] = 0x1100 + i);
    xo_vram_write(0, 0x1234);
    xo_vram_write(4799, 0x5678);
#endif

    want(2, xo_init(), 0);
    want(3, xo_init(), 0);              /* twice is harmless */
    want(4, xo_mode(7), XO_ERR_MODE);
    want(5, xo_mode(256), XO_ERR_MODE);
#ifdef NOBLIT
    xo_blitter = 0;
#else
    want(6, xo_blitter, 1);
#endif
    want(7, xo_mode(MODE), 0);
    want(8, xo_width(), 320);
    want(9, xo_height(), 240);
    want(10, xo_get_pixel(319, 239), 0);
    want(11, xo_get_pixel(320, 0), 0xffff);
    want(12, xo_get_pixel(0, -1), 0xffff);

    /* read back at every position in a word, straight after a fill */
    xo_clear(5);
    want(13, xo_get_pixel(319, 239), 5);
    for (i = 0; i < 4; i++) xo_pixel(100 + i, 7, 9 + i);
    for (i = 0; i < 4; i++) want(14, xo_get_pixel(100 + i, 7), 9 + i);
    want(15, xo_get_pixel(99, 7), 5);
    want(16, xo_get_pixel(104, 7), 5);

    /* the picture proper, half on each page if there are two */
    xo_clear(BACK0);
    draw(0, NOPS / 2);
#if MODE == 1
    xo_flip();                          /* shows 0, draws on 1 */
    want(17, xo_xr_read(0x12), 4800);
    xo_clear(BACK1);
    draw(NOPS / 2, NOPS);
    xo_flip();
    want(18, xo_xr_read(0x12), 4800 + 19200);
#else
    draw(NOPS / 2, NOPS);
#endif
    for (i = 0; i < 320; i++) buf[i] = i * 7;
    xo_row(200, buf);
    xo_row(240, buf);
    xo_row(-1, buf);

    /* text: straight after a pixel, joined up, clipped, off screen */
    xo_text_color(14, 2);
    xo_text_at(3, 10);
    xo_text("AB");
    xo_pixel(-5, 0, 1);
    xo_pixel(0, 201, 3);
    xo_text("CD");
    xo_text_at(4, 78);
    xo_text("wxyz");
    xo_text("more");
    xo_text_at(30, 0);
    xo_text("no");
    xo_text_at(-1, 0);
    xo_text("no");
    xo_text_at(2, 80);
    xo_text("no");
    want(20, xo_vram_read(60000 + 3 * 80 + 10), 0x2e41);
    want(21, xo_vram_read(60000 + 3 * 80 + 13), 0x2e44);
    want(22, xo_vram_read(60000 + 3 * 80 + 14), 0x0020);
    want(23, xo_vram_read(60000 + 4 * 80 + 79), 0x2e78);
    want(24, xo_vram_read(60000 + 5 * 80), 0x0020);
#ifndef REAL
    want(25, xo_vram_read(60000 + 30 * 80), 0);
    want(26, xo_vram_read(60000 - 80), 0);
#endif

    pal[0] = XO_RGB(1, 2, 3); pal[1] = 0x0456; pal[2] = 0x0789;
    xo_palette(254, 3, pal);            /* the third falls off the end */
    want(30, xo_xr_read(0x80fe), 0x0123);
    want(31, xo_xr_read(0x80ff), 0x0456);
    want(32, xo_xr_read(0x8000), 0);
    want(33, xo_xr_read(0x8100), 0);

    t = xo_timer();
    xo_vblank();
    xo_vblank();
    t = xo_timer() - t;                 /* one to two frames of 16.7 ms */
    want(34, t > 160 && t < 350, 1);

    xo_text_off();
    want(35, xo_xr_read(0x18), 0x80);
    xo_text_on();
    want(36, xo_xr_read(0x18), 0);
    xo_text_clear();
    want(37, xo_vram_read(60000 + 3 * 80 + 10), 0x0020);

#ifndef REAL
    /* an 8x8 font: 60 rows, all of them blank whatever was there before */
    for (t = 50495; t <= 50496 + 4800; t++) xo_vram_write(t, 0x1234);
    want(63, xo_text_setup(50496, 0x0c07), 0);
    want(64, xo_xr_read(0x19), 0x0c07);
    for (i = 0, t = 50496; t < 50496 + 4800; t++)
        if (xo_vram_read(t) != 0x0020) i++;
    want(65, i, 0);
    want(66, xo_vram_read(50495), 0x1234);          /* and nothing outside */
    want(67, xo_vram_read(50496 + 4800), 0x1234);
    xo_text_at(59, 79);
    xo_text("Z");
    want(68, xo_vram_read(50496 + 4799), 0x2e5a);
    xo_text_at(60, 0);
    xo_text("no");
    want(69, xo_vram_read(50496 + 4800), 0x1234);
    for (t = 50495; t <= 50496 + 4800; t++) xo_vram_write(t, 0);
    xo_text_on();                       /* back to the usual 30 rows */
    want(70, xo_xr_read(0x19), 0x000f);
#endif

    xo_pixel(1, 239, 1);                /* leaves the write mask narrow */
    xo_exit();
    want(39, inp(0xa1) & 15, 15);   /* and xo_exit must widen it */
    for (i = 0; i < 14; i++) want(40 + i, xo_xr_read(regs[i]), before[i]);
    want(60, xo_xr_read(0x80fe), 0x0eee);   /* the power-up color */
#ifndef REAL
    want(61, xo_vram_read(0), 0x1234);
    want(62, xo_vram_read(4799), 0x5678);
#endif

#ifdef REAL
    /* order matters to this sum, so two words swapped would show */
    for (t = 4800; t < 4800 + 38400u; t++) {
        sum += xo_vram_read(t);
        sum = (sum << 1) | (sum >> 15);
    }
    printf("picture sum %04x\n", sum);
#endif

    printf("checks done, %d failed\n", fails);
    return 0;
}

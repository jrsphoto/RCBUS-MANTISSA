/* xcdemo.c - the C library's example. ./build.sh c makes XCDEMO.COM.
 *
 * Two screens: a 256-color picture, then boxes bouncing in the 16-color
 * mode with its two pages. Any key moves on. At the end the console comes
 * back and the times are printed on it.
 */
#include <stdio.h>
#include "xosera.h"

#define BOXES 6
#define SIZE  40

static unsigned char row[424];
static unsigned int colors[256];
static int bx[BOXES], by[BOXES], dx[BOXES], dy[BOXES];
static char line[48];
static unsigned int t_rows, t_pixels, t_lines, t_rects, frames, fps10;

#ifdef SIM
/* The simulator has no keyboard: each screen ends by itself. */
static int presses;
static int key(void) { return ++presses > 20; }
#else
static int key(void) { return getk(); }
#endif

/* Blue to red to yellow and back, with no sudden jumps. */
static void set_colors(void)
{
    int i, v;
    for (i = 0; i < 256; i++) {
        v = i & 63;
        if (i & 64) v = 63 - v;
        v >>= 2;
        colors[i] = (i & 128) ? XO_RGB(15, v, 0) : XO_RGB(v, 0, 15 - v);
    }
    colors[0] = 0;
    xo_palette(0, 256, colors);
}

/* Black, then bright colors for the boxes, then white. */
static const unsigned int sixteen[16] = {
    0x000, 0x00a, 0x0a0, 0x0aa, 0xa00, 0xa0a, 0xa50, 0xaaa,
    0x555, 0xf33, 0xf90, 0xfe2, 0x3d4, 0x39f, 0xb5f, 0xfff
};

static void picture(void)
{
    int x, y, w = xo_width();
    unsigned int t;

    set_colors();

    t = xo_timer();
    for (y = 0; y < 240; y++) {
        for (x = 0; x < w; x++) row[x] = x + y;
        xo_row(y, row);
    }
    t_rows = xo_timer() - t;

    xo_rect(20, 60, w - 40, 120, 0);

    t = xo_timer();
    for (x = 0; x < 100; x++) xo_line(w / 2, 120, 24 + x * 2, 64, x + 100);
    t_lines = xo_timer() - t;

    t = xo_timer();
    for (x = 0; x < 1000; x++) xo_pixel(24 + x % 200, 130 + x / 25, x);
    t_pixels = xo_timer() - t;

    xo_text_color(15, 0);
    xo_text_at(1, 2);
    xo_text(" Xosera from C: 256 colors ");
    xo_text_at(28, 2);
    xo_text(" Press a key ");
}

static void animation(void)
{
    int i, right = xo_width() - SIZE, bottom = 240 - SIZE;
    unsigned int t, now;

    xo_text_color(15, 0);
    xo_text_at(1, 2);
    xo_text("Xosera from C: two pages");
    xo_text_at(28, 2);
    xo_text("Press a key");

    for (i = 0; i < BOXES; i++) {
        bx[i] = 10 + i * 40;
        by[i] = 10 + i * 25;
        dx[i] = 1 + i % 3;
        dy[i] = 3 - i % 3;
    }

    t = xo_timer();
    frames = 0;
    while (!key()) {
        xo_clear(0);
        for (i = 0; i < BOXES; i++) {
            bx[i] += dx[i];
            by[i] += dy[i];
            if (bx[i] < 0 || bx[i] > right)  { dx[i] = -dx[i]; bx[i] += 2 * dx[i]; }
            if (by[i] < 0 || by[i] > bottom) { dy[i] = -dy[i]; by[i] += 2 * dy[i]; }
            xo_rect(bx[i], by[i], SIZE, SIZE, 9 + i);
            xo_hline(bx[i], bx[i] + SIZE - 1, by[i], 15);
        }
        xo_vblank();
        xo_flip();
        if (++frames == 100) {          /* 100 frames in tenths of a ms */
            now = xo_timer();
            t = now - t;
            fps10 = (unsigned int)(10000000L / t);
            sprintf(line, "%u.%u frames a second ", fps10 / 10, fps10 % 10);
            xo_text_at(2, 2);
            xo_text(line);
            t = now;
            frames = 0;
        }
    }
}

static void show(const char *what, unsigned int t)
{
    printf("%s %u.%u ms\n", what, t / 10, t % 10);
}

int main(void)
{
    int i, err;
    unsigned int t;

    err = xo_init();
    if (err) {
        printf("No Xosera card (error %d)\n", err);
        return 1;
    }

    xo_mode(XO_MODE_8BPP);
    picture();
    while (!key()) ;

#ifdef SIM
    presses = 0;
#endif
    xo_mode(XO_MODE_4BPP2);
    xo_palette(0, 16, sixteen);
    t = xo_timer();
    for (i = 0; i < 1000; i++) xo_rect(i % 280, 60, SIZE, SIZE, i);
    t_rects = xo_timer() - t;
    xo_clear(0);
    animation();
#ifndef SIM
    xo_exit();
#endif

    show("240 computed rows", t_rows);
    show("100 lines        ", t_lines);
    show("1000 pixels      ", t_pixels);
    show("1000 filled boxes", t_rects);
    if (fps10) printf("animation         %u.%u frames a second\n", fps10 / 10, fps10 % 10);
    return 0;
}

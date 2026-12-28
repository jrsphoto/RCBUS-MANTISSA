/* cube_sw.c - a wireframe cube, rotated in software float.
 *
 * Step 2 of this demo: prove the double buffering, the blitter clear and the
 * line drawing before any of the FPU work goes in. It is deliberately the
 * least interesting version. Eight vertices is too small a workload to show
 * the card off, which is why the demo does not end here.
 *
 * The card's timer counts tenths of a millisecond, which is the unit it
 * counts in and not one anyone reads, so both the overlay and the summary on
 * the console convert: frames a second and milliseconds a frame. Escape stops
 * it.
 */

#include <stdio.h>
#include <math.h>

extern int  vidinit(void);
extern void vidframe(int *verts) __z88dk_fastcall;
extern void vidstat(int *p) __z88dk_fastcall;   /* fps x 10, then ms */
extern void vidend(void);
extern void vidtitle(char *s) __z88dk_fastcall;
extern unsigned int xtimer(void);
extern int  chkesc(void);
extern void pch(int c) __z88dk_fastcall;

#define NVERT 8
#define DIST  4.0               /* eye distance, in cube half-widths */
#define SCALE 200.0             /* pixels per unit at the screen plane. Checked
                                   over a full rotation: the cube stays inside
                                   320x240 with a few pixels to spare, so the
                                   per-pixel clip in cube3d_vid.asm never has
                                   to fire. It is there for the lit solid
                                   later, which will be bigger. */
#define CX    160
#define CY    120

/* The eight corners, numbered so bit 0 is x, bit 1 is y, bit 2 is z. The
   edge table in cube3d_vid.asm relies on that numbering. */
const float vx[NVERT] = { -1.0,  1.0, -1.0,  1.0, -1.0,  1.0, -1.0,  1.0 };
const float vy[NVERT] = { -1.0, -1.0,  1.0,  1.0, -1.0, -1.0,  1.0,  1.0 };
const float vz[NVERT] = { -1.0, -1.0, -1.0, -1.0,  1.0,  1.0,  1.0,  1.0 };

int verts[NVERT * 2];
int stat[2];

void main(void)
{
    float a = 0.0, b = 0.0;
    float sa, ca, sb, cb;
    float x, y, z, x1, y1, z1, w;
    unsigned int t0, t1, dt;
    unsigned long frames = 0, ticks = 0;
    int i;

    printf("Rotating cube, software float, 320x240 4bpp.\r\n");
    vidtitle("Rotating cube    320x240 4bpp    software float");
    if (vidinit()) {
        printf("No Xosera card at $A0.\r\n");
        return;
    }
    printf("Escape stops it.\r\n");

    for (;;) {
        t0 = xtimer();

        sa = sin(a); ca = cos(a);
        sb = sin(b); cb = cos(b);

        for (i = 0; i < NVERT; i++) {
            /* rotate about y, then about x */
            x = vx[i]; y = vy[i]; z = vz[i];
            x1 = x * ca + z * sa;
            z1 = z * ca - x * sa;
            y1 = y * cb - z1 * sb;
            z1 = z1 * cb + y * sb;
            /* perspective: w is the divide the card does well */
            w = SCALE / (DIST + z1);
            verts[i * 2]     = (int)(x1 * w) + CX;
            verts[i * 2 + 1] = (int)(y1 * w) + CY;
        }

        vidframe(verts);

        t1 = xtimer();
        dt = (unsigned int)(t1 - t0);
        ticks += (unsigned long)dt;
        frames++;
        /* The overlay wants units a person reads, and this side has the
           arithmetic to work them out. dt is tenths of a millisecond. */
        if (dt) {
            stat[0] = (int)(100000L / (long)dt);   /* frames a second x 10 */
            stat[1] = (int)(dt / 10);              /* milliseconds a frame */
            vidstat(stat);
        }

        a = a + 0.08;
        b = b + 0.05;
        if (a > 6.2831853) a = a - 6.2831853;
        if (b > 6.2831853) b = b - 6.2831853;

        if ((frames & 15) == 15) pch('.');
        if (chkesc()) break;
    }

    vidend();
    printf("\r\nframes:     %lu\r\n", frames);
    printf("time:       %lu.%lu seconds\r\n", ticks / 10000, (ticks / 1000) % 10);
    if (frames) {
        printf("that is:    %lu.%lu frames a second\r\n",
               (100000L * frames / ticks) / 10,
               (100000L * frames / ticks) % 10);
        printf("            %lu ms a frame\r\n", ticks / frames / 10);
    }
}

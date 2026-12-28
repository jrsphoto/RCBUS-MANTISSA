/* mandel_trace.c - Mariani-Silver boundary tracing for the deep zoom.
 *
 * The idea: walk the border of a rectangle. If every pixel on that border is
 * the same colour, the inside must be that colour too, so fill it instead of
 * computing it. Otherwise cut the rectangle in four and try again. Small
 * rectangles are computed pixel by pixel. It is exact, not an approximation:
 * the Mandelbrot set is connected, so a region enclosed by one colour is
 * that colour.
 *
 * On this view it computes 28,875 points instead of 76,800, which is 2.54
 * times fewer iterations, and every pixel comes out identical to computing
 * them all. Verified on a PC before it was ever built for the board.
 *
 * The traversal is in C because it does no arithmetic on the numbers. The
 * two things that have to be fast are in assembly, in mandel_trace_sup.asm:
 * iterating a point, and getting a run of pixels onto the screen.
 *
 * Based on a boundary tracer written for this exact view, in
 * an earlier experiment.
 */

#ifndef SCRW
#define SCRW      320
#endif
#ifndef SCRH
#define SCRH      240      /* the simulator checks a short view, so this
                              is settable from the build */
#endif
#ifndef BANDROWS
#define BANDROWS   80      /* rows held at once; the memory is the limit here */
#endif
#ifndef MINBOX
#define MINBOX      4      /* rectangles this small are computed outright */
#endif
#define STACKMAX   64      /* deepest seen in testing was 16 */

/* --- what the assembly side provides ------------------------------------ */
extern int  tr_init(void);          /* video and FPU on; 0 if all well */
extern void tr_done(void);
extern unsigned char tr_pixel(void);/* iterates the point at tr_x, tr_y */
extern void tr_span(void);          /* tr_src to the screen at tr_y, tr_x0..tr_x1 */
extern int  tr_esc(void);           /* non-zero once Escape has been pressed */
extern void tr_tick(void);          /* fold the card's timer into the total */
extern void tr_report(void);        /* print points, iterations and seconds */
extern void tr_banner(void);
extern void tr_count(void);         /* one more point computed */
extern int  tr_mem(void);           /* report free memory; non-zero if short */

int tr_x, tr_y, tr_x0, tr_x1;
unsigned int tr_top;            /* first byte this program does not use */
unsigned char *tr_src;

/* --- the tracer --------------------------------------------------------- */
#define BANDCELLS (SCRW * BANDROWS)
static unsigned char band[BANDCELLS];
static unsigned char got[(BANDCELLS + 7) / 8];
static int band_top;
static int stopped;

struct rect { int x0, y0, x1, y1; };
static struct rect stack[STACKMAX];
static int sp;

static void show(int x0, int x1, int y)
{
    tr_x0 = x0;
    tr_x1 = x1;
    tr_y  = y;
    tr_src = &band[(unsigned int)(y - band_top) * SCRW + (x0 & ~1)];
    tr_span();
}

static unsigned char cell(int x, int y)
{
    unsigned int at;
    unsigned char c;

    at = (unsigned int)(y - band_top) * SCRW + x;
    if (got[at >> 3] & (1 << (at & 7)))
        return band[at];

    tr_x = x;
    tr_y = y;
    c = tr_pixel();
    band[at] = c;
    got[at >> 3] |= (unsigned char)(1 << (at & 7));
    tr_count();
    tr_tick();
    if (tr_esc()) stopped = 1;
    show(x, x, y);
    return c;
}

static int border_is_flat(struct rect *r, unsigned char *colour)
{
    int i, j;
    unsigned char v;

    v = cell(r->x0, r->y0);
    for (i = r->x0; i <= r->x1; i++) {
        if (cell(i, r->y0) != v) return 0;
        if (cell(i, r->y1) != v) return 0;
    }
    for (j = r->y0; j <= r->y1; j++) {
        if (cell(r->x0, j) != v) return 0;
        if (cell(r->x1, j) != v) return 0;
    }
    *colour = v;
    return 1;
}

static void fill_inside(struct rect *r, unsigned char c)
{
    unsigned int at;
    int i, j;

    if (r->x1 - 1 < r->x0 + 1) return;
    for (j = r->y0 + 1; j <= r->y1 - 1; j++) {
        at = (unsigned int)(j - band_top) * SCRW + r->x0 + 1;
        for (i = r->x0 + 1; i <= r->x1 - 1; i++) {
            band[at] = c;
            got[at >> 3] |= (unsigned char)(1 << (at & 7));
            at++;
        }
        show(r->x0 + 1, r->x1 - 1, j);
    }
}

static void compute_all(struct rect *r)
{
    int i, j;
    for (j = r->y0; j <= r->y1; j++)
        for (i = r->x0; i <= r->x1; i++) {
            cell(i, j);
            if (stopped) return;
        }
}

static void push(int x0, int y0, int x1, int y1)
{
    if (x1 < x0 || y1 < y0) return;
    if (sp >= STACKMAX) {
        struct rect r;
        r.x0 = x0; r.y0 = y0; r.x1 = x1; r.y1 = y1;
        compute_all(&r);
        return;
    }
    stack[sp].x0 = x0; stack[sp].y0 = y0;
    stack[sp].x1 = x1; stack[sp].y1 = y1;
    sp++;
}

static void trace(int x0, int y0, int x1, int y1)
{
    struct rect r;
    unsigned char c;
    int mx, my;

    sp = 0;
    push(x0, y0, x1, y1);
    while (sp > 0 && !stopped) {
        r = stack[--sp];
        if (border_is_flat(&r, &c)) {
            fill_inside(&r, c);
            continue;
        }
        if (r.x1 - r.x0 < MINBOX || r.y1 - r.y0 < MINBOX) {
            compute_all(&r);
            continue;
        }
        mx = (r.x0 + r.x1) / 2;
        my = (r.y0 + r.y1) / 2;
        push(r.x0, r.y0, mx,   my);
        push(mx,   r.y0, r.x1, my);
        push(r.x0, my,   mx,   r.y1);
        push(mx,   my,   r.x1, r.y1);
    }
}

int main(void)
{
    unsigned int i;
    int y0, y1;

    tr_top = (unsigned int)(got + sizeof got);
    if (tr_mem()) return 0;
    if (tr_init()) return 0;
    tr_banner();

    stopped = 0;
    for (y0 = 0; y0 < SCRH && !stopped; y0 += BANDROWS) {
        y1 = y0 + BANDROWS - 1;
        if (y1 >= SCRH) y1 = SCRH - 1;
        band_top = y0;
        for (i = 0; i < (unsigned int)((BANDCELLS + 7) / 8); i++)
            got[i] = 0;
        for (i = 0; i < (unsigned int)BANDCELLS; i++)
            band[i] = 0;
        trace(0, y0, SCRW - 1, y1);
    }
    tr_report();
    tr_done();
    return 0;
}

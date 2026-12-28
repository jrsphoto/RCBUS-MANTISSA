/* xosera.c - a model of the XOSERA_RCBUS card for z88dk-ticks.
 *
 * Enough of Xosera to test the Z80 access layer: the sixteen main
 * registers with their even/odd byte halves, 64K words of VRAM, the
 * extended register and memory space reached through XM_XDATA, the
 * auto-incrementing read and write addresses, the timer and the blanking
 * flags, the blitter, and the pixel-address registers. There is no copper,
 * no audio and no display.
 *
 * What it is for is the byte protocol, which is the part a Z80 driver can
 * get wrong in ways that are invisible until there is a board on the
 * bench: the even port is the high byte, the odd port commits, and for
 * XM_DATA and XM_XDATA the even byte goes into a latch that the odd byte
 * write then uses. A driver that writes those two bytes in the wrong
 * order, or writes an odd byte without a matching even byte, is counted as
 * a protocol violation here and reported at exit.
 *
 * Every rule below was read out of the Xosera sources rather than guessed:
 *   rtl/reg_interface.sv   the write and read paths, the latches, the
 *                          increments, the timer's low-byte latch, and the
 *                          pixel address and nibble mask computation
 *   rtl/blitter_slim.sv    the blit registers, the logic op D = (S AND NOT
 *                          ANDC) XOR XOR, the nibble shifter, the first and
 *                          last word masks and the transparency test
 *   rtl/bus_interface.sv   bytesel 0 = even, 1 = odd
 *   REFERENCE.md           the register summary and side effects
 * The timing is the one part that is invented: see the note at xo_time().
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern long long st;                    /* ticks' T-state counter */

int c_xosera_base = -1;                 /* -1 until -xosera is given */
int c_xosera_trace = 0;

/* Register numbers. */
#define XM_SYS_CTRL  0x0
#define XM_INT_CTRL  0x1
#define XM_TIMER     0x2
#define XM_RD_XADDR  0x3
#define XM_WR_XADDR  0x4
#define XM_XDATA     0x5
#define XM_RD_INCR   0x6
#define XM_RD_ADDR   0x7
#define XM_WR_INCR   0x8
#define XM_WR_ADDR   0x9
#define XM_DATA      0xA
#define XM_DATA_2    0xB
#define XM_PIXEL_X   0xC
#define XM_PIXEL_Y   0xD
#define XM_UART      0xE
#define XM_FEATURE   0xF

static const char *regname[16] = {
    "SYS_CTRL", "INT_CTRL", "TIMER",   "RD_XADDR",
    "WR_XADDR", "XDATA",    "RD_INCR", "RD_ADDR",
    "WR_INCR",  "WR_ADDR",  "DATA",    "DATA_2",
    "PIXEL_X",  "PIXEL_Y",  "UART",    "FEATURE"
};

static unsigned short vram[65536];
static unsigned short xr_reg[128];      /* 0x0000-0x007F control registers,
                                           which includes the blit set at
                                           0x0040-0x004B */
static unsigned short xr_tile[0x1400];  /* 0x4000-0x53FF */
static unsigned short xr_color[0x200];  /* 0x8000-0x81FF both palettes */
static unsigned short xr_copper[0x600]; /* 0xC000-0xC5FF */

static unsigned short rd_addr, wr_addr, rd_incr, wr_incr;
static unsigned short rd_xaddr, wr_xaddr;
static unsigned short int_ctrl;
static unsigned char  data_even;        /* the XM_DATA/DATA_2 high-byte latch */
static unsigned char  xdata_even;       /* the XM_XDATA one */
static unsigned char  data_even_set;    /* has it been written since the last
                                           commit? a stale latch is a bug */
static unsigned char  xdata_even_set;
static unsigned char  timer_low;        /* latched when the high byte is read */
static unsigned char  wr_mask = 0xF;    /* SYS_CTRL[3:0], all nibbles writable */
static unsigned char  sys_opts;         /* SYS_CTRL[9:8], the pixel mask
                                           options: bit 0 = 8-bit mask,
                                           bit 1 = do not set the mask */
static unsigned short pixel_x, pixel_y; /* XM_PIXEL_X / XM_PIXEL_Y */
static unsigned short pixel_base;       /* latched from PIXEL_X by a write to
                                           the high byte of SYS_CTRL */
static unsigned short pixel_width;      /* and from PIXEL_Y, in words a row */
static unsigned long  blit_queue_until; /* T-state the QUEUE frees at */
static unsigned long  blit_until;       /* T-state the blitter finishes at */
static unsigned long  blit_count;       /* blits performed */
static unsigned short blit_dst_lo;      /* the range the running blit writes, */
static unsigned short blit_dst_hi;      /* so a read of it too early is caught */

static unsigned long viol_count, stale_count, ro_count, wo_count;
static unsigned long vram_writes, xr_writes;

#define TRACE(...) do { if (c_xosera_trace) { \
        fprintf(stderr, "  [xosera] "); fprintf(stderr, __VA_ARGS__); \
        fprintf(stderr, "\n"); } } while (0)

#define VIOL(...) do { viol_count++; \
        fprintf(stderr, "  [xosera] PROTOCOL VIOLATION: "); \
        fprintf(stderr, __VA_ARGS__); fprintf(stderr, "\n"); } while (0)

void xosera_reset(void)
{
    memset(vram, 0, sizeof vram);
    memset(xr_reg, 0, sizeof xr_reg);
    memset(xr_tile, 0, sizeof xr_tile);
    memset(xr_color, 0, sizeof xr_color);
    memset(xr_copper, 0, sizeof xr_copper);
    rd_addr = wr_addr = rd_xaddr = wr_xaddr = 0;
    rd_incr = wr_incr = 0;
    int_ctrl = 0;
    data_even = xdata_even = 0;
    data_even_set = xdata_even_set = 0;
    timer_low = 0;
    wr_mask = 0xF;
    pixel_x = pixel_y = pixel_base = pixel_width = 0;
    blit_queue_until = 0;
    blit_until = 0;
    blit_count = 0;
    sys_opts = 0;
    viol_count = stale_count = ro_count = wo_count = 0;
    vram_writes = xr_writes = 0;
}

/* The one invented part. ticks counts T-states but knows nothing of the
 * Z180's clock, so a rate has to be assumed: 18.432 MHz, the author's machine.
 * At that rate Xosera's tenth-millisecond timer ticks every 1843 T-states,
 * a 60 Hz frame is 307,200 and a 525-line frame makes vertical blank the
 * last 45 lines, about 26,300. These are close enough that a wait for
 * vertical blank ends after roughly the right time and the timer counts up
 * at roughly the right rate. They are not a model of the video signal and
 * nothing here should be used to judge whether a demo makes its frame. */
#define T_PER_TENTH_MS  1843
#define T_PER_FRAME     307200
#define T_VBLANK_START  (T_PER_FRAME - 26300)
#define T_PER_LINE      585
#define T_HBLANK_START  468

/* Reading what a blit is still writing. See blit_run(). */
static void blit_read_check(unsigned short a)
{
    if (st >= blit_until) return;
    if (blit_dst_hi >= blit_dst_lo) {
        if (a < blit_dst_lo || a >= blit_dst_hi) return;
    } else {                            /* the range wrapped past $FFFF */
        if (a < blit_dst_lo && a >= blit_dst_hi) return;
    }
    VIOL("VRAM[$%04X] read while the blitter is still writing it: wait for "
         "SYS_CTRL bit 13 (BUSY), not bit 14 (FULL), before reading back "
         "what a blit drew", a);
}

static unsigned short xo_timer(void)
{
    return (unsigned short)((st / T_PER_TENTH_MS) & 0xFFFF);
}

static unsigned char xo_status_hi(void)
{
    unsigned char s = 0;
    if ((st % T_PER_FRAME) >= T_VBLANK_START) s |= 0x04;    /* VBLANK */
    if ((st % T_PER_LINE)  >= T_HBLANK_START) s |= 0x08;    /* HBLANK */
    /* FULL and BUSY clear at DIFFERENT times, and a model that cleared them
     * together would hide the mistake that cost the hardware probe its first
     * run: FULL goes as soon as the blitter takes the operation off the one
     * deep queue, with every word still to write, while BUSY stays until the
     * last word lands. Code that waits on FULL and then reads what the blit
     * wrote gets the far end of the buffer as it was. */
    if (st < blit_queue_until) s |= 0x40;   /* BLIT_FULL */
    if (st < blit_until)       s |= 0x20;   /* BLIT_BUSY */
    return s;                           /* memory is instant, so no MEM_WAIT */
}

/* XR address space. Returns NULL for a hole, which is not a bus error on
 * the real card but is always a driver mistake. */
static unsigned short *xr_slot(unsigned short a)
{
    if (a < 0x0080)                       return &xr_reg[a];
    if (a >= 0x4000 && a < 0x5400)        return &xr_tile[a - 0x4000];
    if (a >= 0x8000 && a < 0x8200)        return &xr_color[a - 0x8000];
    if (a >= 0xC000 && a < 0xC600)        return &xr_copper[a - 0xC000];
    return NULL;
}

/* The blit registers, by XR address. */
#define XR_BLIT_CTRL    0x40
#define XR_BLIT_ANDC    0x41
#define XR_BLIT_XOR     0x42
#define XR_BLIT_MOD_S   0x43
#define XR_BLIT_SRC_S   0x44
#define XR_BLIT_MOD_D   0x45
#define XR_BLIT_DST_D   0x46
#define XR_BLIT_SHIFT   0x47
#define XR_BLIT_LINES   0x48
#define XR_BLIT_WORDS   0x49

/* The nibble shifter from blitter_slim.sv: shift the word right by 0 to 3
 * nibbles, bringing in the low nibbles of the previous word at the top. */
static unsigned short blit_shifter(int amount, unsigned short data,
                                   unsigned short prev)
{
    switch (amount & 3) {
    case 0:  return data;
    case 1:  return (unsigned short)((prev << 12) | (data >> 4));
    case 2:  return (unsigned short)((prev <<  8) | (data >> 8));
    default: return (unsigned short)((prev <<  4) | (data >> 12));
    }
}

/* Run one queued blit to completion.
 *
 * The card does this over many clocks while the Z80 gets on with something
 * else; here it happens at once and the finish time is booked in blit_until
 * so that code which fails to wait is still caught. Writing WORDS is what
 * starts it, which is why this hangs off that register and not off CTRL.
 *
 * D = (S AND NOT ANDC) XOR XOR, written under the first or last word's
 * nibble mask and the transparency test, exactly as blitter_slim.sv has it.
 */
static void blit_run(void)
{
    unsigned short ctrl  = xr_reg[XR_BLIT_CTRL];
    unsigned short andc  = xr_reg[XR_BLIT_ANDC];
    unsigned short xorv  = xr_reg[XR_BLIT_XOR];
    unsigned short mod_s = xr_reg[XR_BLIT_MOD_S];
    unsigned short src_s = xr_reg[XR_BLIT_SRC_S];
    unsigned short mod_d = xr_reg[XR_BLIT_MOD_D];
    unsigned short dst_d = xr_reg[XR_BLIT_DST_D];
    unsigned short shift = xr_reg[XR_BLIT_SHIFT];
    int lines = xr_reg[XR_BLIT_LINES] + 1;
    int words = xr_reg[XR_BLIT_WORDS] + 1;

    int s_const   = ctrl & 0x0001;
    int transp    = (ctrl >> 4) & 1;
    int transp_8b = (ctrl >> 5) & 1;
    unsigned char tval = (unsigned char)(ctrl >> 8);
    int f_mask = (shift >> 12) & 0xF;
    int l_mask = (shift >> 8)  & 0xF;
    int amount = shift & 3;

    int line, w;
    unsigned short sa = src_s, da = dst_d, prev = 0;
    unsigned long written = 0;

    for (line = 0; line < lines; line++) {
        prev = 0;
        for (w = 0; w < words; w++) {
            unsigned short raw = s_const ? src_s : vram[sa];
            unsigned short val_s = s_const ? raw
                                           : blit_shifter(amount, raw, prev);
            unsigned short d = (unsigned short)((val_s & ~andc) ^ xorv);
            int mask = 0xF;
            int i;
            if (w == 0)          mask &= f_mask;
            if (w == words - 1)  mask &= l_mask;
            if (transp) {
                unsigned short pre = (unsigned short)(val_s & ~andc);
                for (i = 0; i < 4; i++) {
                    int eq;
                    if (transp_8b)
                        eq = (((pre >> ((i / 2) * 8)) & 0xFF) == tval);
                    else
                        eq = (((pre >> (i * 4)) & 0xF)
                              == ((tval >> ((i & 1) ? 4 : 0)) & 0xF));
                    if (eq) mask &= ~(1 << i);
                }
            }
            for (i = 0; i < 4; i++) {
                unsigned short nib = (unsigned short)(0xF << (i * 4));
                if (mask & (1 << i))
                    vram[da] = (unsigned short)((vram[da] & ~nib) | (d & nib));
            }
            if (!s_const) { prev = (unsigned short)(raw & 0x0FFF); sa++; }
            da++;
            written++;
        }
        if (!s_const) sa = (unsigned short)(sa + mod_s);
        da = (unsigned short)(da + mod_d);
    }
    blit_count++;
    /* Xosera's VRAM gives the blitter about one word per two 25 MHz clocks.
     * Scaled to the Z180's T-states, that is close to one word per T-state
     * and a half. Rounded up, because a blit that is modelled as finishing
     * too early lets code through that would still be waiting on the card. */
    /* The queue frees early, the blitter finishes late. */
    blit_queue_until = st + 8;
    blit_until = st + written * 2 + 8;
    /* The writes above all happened at once, so this model cannot show a
     * half-finished buffer. What it can do is notice a read of the region
     * while the card would still be writing it, which is the mistake itself
     * rather than its symptom. Without this the model has no teeth here: it
     * would hand back the finished data and the code would look correct
     * right up until it ran on a board. */
    blit_dst_lo = dst_d;
    blit_dst_hi = da;
    TRACE("blit: %lu words to $%04X%s", written, dst_d,
          s_const ? " (S constant)" : "");
}

/* Apply SYS_CTRL's nibble write mask, as the card does on a VRAM write. */
static unsigned short apply_mask(unsigned short old, unsigned short new_)
{
    unsigned short out = 0;
    int i;
    for (i = 0; i < 4; i++) {
        unsigned short nib = 0xF << (i * 4);
        out |= ((wr_mask >> i) & 1) ? (new_ & nib) : (old & nib);
    }
    return out;
}

int xosera_out(int port, int value)
{
    int off, reg, odd;
    unsigned char b = (unsigned char)value;

    if (c_xosera_base < 0) return -1;
    /* A Z80 OUT (n),A puts A on the top half of the address bus and IN/OUT
     * (C) puts B there. An RCBus card decodes only A7-A0, so does this. */
    off = (port & 0xff) - c_xosera_base;
    if (off < 0 || off > 31) return -1;
    reg = off >> 1;
    odd = off & 1;

    switch (reg) {
    case XM_SYS_CTRL:
        if (!odd) { sys_opts = b & 0x03;
                    /* Any write to the high byte also latches the pixel
                     * address setup from whatever PIXEL_X and PIXEL_Y hold,
                     * which is how the base and the row width get set: load
                     * those two, then write here. It is easy to miss, and a
                     * driver that forgets it addresses from base 0. */
                    pixel_base  = pixel_x;
                    pixel_width = pixel_y;
                    TRACE("SYS_CTRL options <- $%02X, pixel base $%04X "
                          "width %u", sys_opts, pixel_base, pixel_width); }
        else      { wr_mask = b & 0x0F;
                    TRACE("SYS_CTRL write mask <- $%X", wr_mask); }
        break;

    case XM_INT_CTRL:
        if (!odd) int_ctrl = (unsigned short)((int_ctrl & 0x00FF) | (b << 8));
        else      int_ctrl = (unsigned short)((int_ctrl & 0xFF00) | b);
        break;

    case XM_TIMER:
        if (odd) TRACE("interval timer <- %u", b);
        break;

    case XM_RD_XADDR:
        if (!odd) rd_xaddr = (unsigned short)((rd_xaddr & 0x00FF) | (b << 8));
        else      rd_xaddr = (unsigned short)((rd_xaddr & 0xFF00) | b);
        break;
    case XM_WR_XADDR:
        if (!odd) wr_xaddr = (unsigned short)((wr_xaddr & 0x00FF) | (b << 8));
        else    { wr_xaddr = (unsigned short)((wr_xaddr & 0xFF00) | b);
                  TRACE("XR write address <- $%04X", wr_xaddr); }
        break;

    case XM_XDATA:
        if (!odd) { xdata_even = b; xdata_even_set = 1; }
        else {
            unsigned short *p;
            unsigned short w = (unsigned short)((xdata_even << 8) | b);
            if (!xdata_even_set) {
                stale_count++;
                VIOL("XDATA low byte written with no high byte since the "
                     "last write: the card would commit $%02X%02X", xdata_even, b);
            }
            p = xr_slot(wr_xaddr);
            if (!p) VIOL("XR write to $%04X, which is not a register or memory",
                         wr_xaddr);
            else    *p = w;
            TRACE("XR[$%04X] <- $%04X", wr_xaddr, w);
            if (wr_xaddr >= XR_BLIT_CTRL && wr_xaddr <= 0x4B) {
                if (st < blit_queue_until)
                    VIOL("blit register $%04X written while the queue is "
                         "full: the operation still running would be "
                         "corrupted. Poll SYS_CTRL bit 14 first.", wr_xaddr);
                if (wr_xaddr == XR_BLIT_WORDS) blit_run();
            }
            wr_xaddr++;
            xdata_even_set = 0;
            xr_writes++;
        }
        break;

    case XM_RD_INCR:
        if (!odd) rd_incr = (unsigned short)((rd_incr & 0x00FF) | (b << 8));
        else      rd_incr = (unsigned short)((rd_incr & 0xFF00) | b);
        break;
    case XM_RD_ADDR:
        if (!odd) rd_addr = (unsigned short)((rd_addr & 0x00FF) | (b << 8));
        else    { rd_addr = (unsigned short)((rd_addr & 0xFF00) | b);
                  TRACE("VRAM read address <- $%04X", rd_addr); }
        break;
    case XM_WR_INCR:
        if (!odd) wr_incr = (unsigned short)((wr_incr & 0x00FF) | (b << 8));
        else      wr_incr = (unsigned short)((wr_incr & 0xFF00) | b);
        break;
    case XM_WR_ADDR:
        if (!odd) wr_addr = (unsigned short)((wr_addr & 0x00FF) | (b << 8));
        else    { wr_addr = (unsigned short)((wr_addr & 0xFF00) | b);
                  TRACE("VRAM write address <- $%04X", wr_addr); }
        break;

    case XM_DATA:
    case XM_DATA_2:
        if (!odd) { data_even = b; data_even_set = 1; }
        else {
            unsigned short w = (unsigned short)((data_even << 8) | b);
            if (!data_even_set) {
                stale_count++;
                VIOL("%s low byte written with no high byte since the last "
                     "write: the card would commit $%02X%02X to VRAM[$%04X]",
                     regname[reg], data_even, b, wr_addr);
            }
            vram[wr_addr] = apply_mask(vram[wr_addr], w);
            TRACE("VRAM[$%04X] <- $%04X", wr_addr, vram[wr_addr]);
            wr_addr = (unsigned short)(wr_addr + wr_incr);
            data_even_set = 0;
            vram_writes++;
        }
        break;

    case XM_PIXEL_X:
    case XM_PIXEL_Y:
        /* Two 16-bit coordinates. Writing the low byte of PIXEL_Y is what
         * sets the write address and, unless SYS_CTRL says otherwise, the
         * nibble write mask: address = base + (y * width) + (x >> 2), from
         * reg_interface.sv. The >> 2 is four pixels a word, so these are
         * 4bpp coordinates; at 8bpp the caller doubles x itself. */
        if (reg == XM_PIXEL_X) {
            if (!odd) pixel_x = (unsigned short)((pixel_x & 0x00FF) | (b << 8));
            else      pixel_x = (unsigned short)((pixel_x & 0xFF00) | b);
        } else {
            if (!odd) pixel_y = (unsigned short)((pixel_y & 0x00FF) | (b << 8));
            else {
                pixel_y = (unsigned short)((pixel_y & 0xFF00) | b);
                wr_addr = (unsigned short)(pixel_base
                            + (unsigned short)(pixel_y * pixel_width)
                            + (unsigned short)((short)pixel_x >> 2));
                if (!(sys_opts & 0x02)) {          /* unless PIX_NO_MASK */
                    static const unsigned char m4[4] = { 0x8, 0x4, 0x2, 0x1 };
                    static const unsigned char m8[4] = { 0xC, 0x6, 0x3, 0x1 };
                    wr_mask = (sys_opts & 0x01) ? m8[pixel_x & 3]
                                                : m4[pixel_x & 3];
                }
                TRACE("PIXEL (%d,%d) -> wr_addr $%04X mask $%X",
                      (short)pixel_x, (short)pixel_y, wr_addr, wr_mask);
            }
        }
        break;

    case XM_UART:
        break;

    case XM_FEATURE:
        ro_count++;
        VIOL("write to FEATURE, which is read only");
        break;
    }
    return 0;
}

int xosera_in(int port)
{
    int off, reg, odd, v = 0;

    if (c_xosera_base < 0) return -1;
    off = (port & 0xff) - c_xosera_base;        /* see xosera_out */
    if (off < 0 || off > 31) return -1;
    reg = off >> 1;
    odd = off & 1;

    switch (reg) {
    case XM_SYS_CTRL:
        v = odd ? wr_mask : xo_status_hi();
        break;

    case XM_INT_CTRL:
        v = odd ? (int_ctrl & 0xFF) : (int_ctrl >> 8);
        break;

    case XM_TIMER: {
        /* Reading the high byte latches the low one, so a 16-bit read of a
         * free-running counter cannot tear. A driver that reads only the
         * low byte gets whatever the last high-byte read left behind. */
        unsigned short t = xo_timer();
        if (!odd) { timer_low = (unsigned char)(t & 0xFF); v = t >> 8; }
        else      v = timer_low;
        break;
    }

    case XM_RD_XADDR: v = odd ? (rd_xaddr & 0xFF) : (rd_xaddr >> 8); break;
    case XM_WR_XADDR: v = odd ? (wr_xaddr & 0xFF) : (wr_xaddr >> 8); break;

    case XM_XDATA: {
        unsigned short *p = xr_slot(rd_xaddr);
        unsigned short w = p ? *p : 0;
        if (!p) VIOL("XR read from $%04X, which is not a register or memory",
                     rd_xaddr);
        v = odd ? (w & 0xFF) : (w >> 8);
        if (odd) { TRACE("XR[$%04X] -> $%04X", rd_xaddr, w); rd_xaddr++; }
        break;
    }

    case XM_RD_INCR: v = odd ? (rd_incr & 0xFF) : (rd_incr >> 8); break;
    case XM_RD_ADDR: v = odd ? (rd_addr & 0xFF) : (rd_addr >> 8); break;
    case XM_WR_INCR: v = odd ? (wr_incr & 0xFF) : (wr_incr >> 8); break;
    case XM_WR_ADDR: v = odd ? (wr_addr & 0xFF) : (wr_addr >> 8); break;

    case XM_DATA:
    case XM_DATA_2: {
        unsigned short w = vram[rd_addr];
        v = odd ? (w & 0xFF) : (w >> 8);
        if (!odd) blit_read_check(rd_addr);
        if (odd) {
            TRACE("VRAM[$%04X] -> $%04X", rd_addr, w);
            rd_addr = (unsigned short)(rd_addr + rd_incr);
        }
        break;
    }

    case XM_PIXEL_X:
    case XM_PIXEL_Y:
        wo_count++;
        VIOL("read from %s, which is write only", regname[reg]);
        v = 0;
        break;

    case XM_UART:
        v = 0;
        break;

    case XM_FEATURE:
        /* MONRES, bits 0-3, is 0: this model stands in for a 640x480
         * bitstream. XO_MODE_SET and XO_TEXT_ON both read it to work out
         * how wide the display is, so changing it here changes what the
         * width tests expect. The other feature bits are left at 0 because
         * nothing reads them yet, except BLIT, bit 5 of the low byte, which
         * this model now implements and a caller should check before using
         * it: the author's card answers with it set. */
        v = odd ? 0x20 : 0x00;
        break;
    }
    return v & 0xFF;
}

/* Let a test program read what the model holds, rather than guessing from
 * the Z80 side what the card would show. ../build.sh dumps these. */
void xosera_dump(const char *path)
{
    FILE *f = fopen(path, "wb");
    if (!f) return;
    fwrite(vram, sizeof vram[0], 65536, f);
    fwrite(xr_reg, sizeof xr_reg[0], 64, f);
    fwrite(xr_color, sizeof xr_color[0], 0x200, f);
    fclose(f);
}

void xosera_summary(void)
{
    const char *d = getenv("XOSERA_DUMP");
    if (d) xosera_dump(d);
    fprintf(stderr, "  [xosera] %lu VRAM word(s), %lu XR word(s), ",
                    vram_writes, xr_writes);
    if (blit_count)
        fprintf(stderr, "%lu blit(s), ", blit_count);
    fprintf(stderr, "%lu protocol violation(s)", viol_count);
    if (stale_count)
        fprintf(stderr, ", %lu with a stale high-byte latch", stale_count);
    if (ro_count)
        fprintf(stderr, ", %lu write(s) to a read-only register", ro_count);
    if (wo_count)
        fprintf(stderr, ", %lu read(s) of a write-only register", wo_count);
    fprintf(stderr, "\n");
}

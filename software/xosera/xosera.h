/* xosera.h - C library for the Xosera video card on RCBus (Z80/Z180, z88dk).
 *
 * NEW, AND NOT WELL TESTED: written on 2026-12-29 and so far run on one
 * machine only, with its own test and example programs.
 *
 * Add xosera_c.asm to your zcc line and point the assembler at xosera.z80:
 *
 *   zcc +cpm -create-app -I$XO -Ca-I$XO prog.c $XO/xosera_c.asm -o PROG
 *
 * A program looks like this:
 *
 *   if (xo_init()) { printf("No Xosera card\n"); return 1; }
 *   xo_mode(XO_MODE_4BPP2);
 *   xo_pixel(100, 50, 7);
 *   xo_text_at(1, 2);
 *   xo_text("Hello");
 *   getchar();
 *   xo_exit();
 *
 * xo_init keeps the console's display settings and xo_exit puts them back,
 * so ALWAYS leave through xo_exit. Use printf before xo_init or after
 * xo_exit: while a picture is up, the console's screen is hidden.
 * Read xo_width and xo_height before xo_exit. After it no mode is set, and
 * both return 0.
 *
 * Drawing is clipped to the screen: anything outside is left out.
 * Keep coordinates between -16000 and 16000.
 */
#ifndef XOSERA_H
#define XOSERA_H

/* Modes for xo_mode(). Both are 320x240, or 424x240 if the card runs its
 * wide-screen firmware. */
#define XO_MODE_8BPP    0       /* 256 colors, one page */
#define XO_MODE_4BPP2   1       /* 16 colors, two pages for animation */

/* What xo_init() and xo_mode() return. 0 means it worked. */
#define XO_OK           0
#define XO_ERR_BASE     1       /* the base port is not a multiple of 32 */
#define XO_ERR_ABSENT   2       /* no card answered */
#define XO_ERR_STUCK    3       /* the card answered, but wrongly */
#define XO_ERR_MODE     4       /* no such mode */

/* Build a color for xo_palette(): red, green and blue, each 0 to 15. */
#define XO_RGB(r, g, b) (((r) << 8) | ((g) << 4) | (b))

/* --- starting and stopping --- */
/* Only needed if the card is not at port 0xA0. Call it before xo_init. */
extern int  xo_set_base(int port) __z88dk_fastcall;
extern int  xo_init(void);
extern void xo_exit(void);

/* Switch to a mode, clear it to color 0 and give it an empty text layer. */
extern int  xo_mode(int mode) __z88dk_fastcall;
extern int  xo_width(void);             /* pixels across: 320 or 424, 0 with no mode set */
extern int  xo_height(void);            /* pixels down: 240, 0 with no mode set */

/* --- drawing --- */
extern void xo_clear(int color) __z88dk_fastcall;
extern void xo_pixel(int x, int y, int color) __smallc __z88dk_callee;
extern int  xo_get_pixel(int x, int y) __smallc __z88dk_callee; /* -1 = off screen */
extern void xo_line(int x0, int y0, int x1, int y1, int color) __smallc __z88dk_callee;
extern void xo_hline(int x0, int x1, int y, int color) __smallc __z88dk_callee;
extern void xo_rect(int x, int y, int w, int h, int color) __smallc __z88dk_callee; /* filled */

/* A whole row at once, the fastest way to draw a computed picture. buf holds
 * one byte a pixel in 256 colors, or two pixels a byte in 16 colors with
 * the left one in the high half. */
extern void xo_row(int y, const unsigned char *buf) __smallc __z88dk_callee;

/* Set count colors from number first on. Each is XO_RGB(r, g, b). */
extern void xo_palette(int first, int count, const unsigned int *colors) __smallc __z88dk_callee;

/* --- animation, 16-color mode --- */
/* Show the page just drawn and draw on the other one from now on. Before the
 * first xo_flip, drawing goes straight to the page on screen. The new page
 * still holds an old frame, so start each frame with xo_clear. */
extern void xo_flip(void);
extern void xo_vblank(void);            /* wait for the next screen refresh */

/* --- text, 80 columns by 30 rows (106 by 30 wide-screen) --- */
/* It sits on its own layer over the picture. Text past the right edge is
 * left out. Background color 0 lets the picture show through. */
extern void xo_text_at(int row, int col) __smallc __z88dk_callee;
extern void xo_text(const char *s) __z88dk_fastcall;
extern void xo_text_color(int fg, int bg) __smallc __z88dk_callee;
extern void xo_text_clear(void);
extern void xo_text_off(void);          /* hide the text layer */
extern void xo_text_on(void);           /* show it again, empty */

/* The same, but your choice of where the character map goes and which font
   the card draws it with. addr is a VRAM word address, or 0 for the usual
   one. ctrl is a PB_TILE_CTRL value, or 0 to keep the 8x16 font.
   The card holds an 8x8 font too, which gives 60 rows instead of 30:
       xo_text_setup(50496, 0x0C07);    ANSI PC 8x8, tile memory bank 3
       xo_text_setup(50496, 0x0807);    Atari ST 8x8, bank 2
   A 60 row map is 4800 words, so it has to go somewhere with that much
   room below the fonts the card keeps from word 61440 up. Returns 0. */
extern int  xo_text_setup(unsigned int addr, unsigned int ctrl) __smallc __z88dk_callee;

/* --- the rest --- */
extern unsigned int xo_timer(void);     /* counts 0.1 ms, wraps every 6.5 s */
extern void xo_wait(void);              /* wait until drawing has finished */

/* Straight to the card, for anything not covered above. */
extern void xo_vram_write(unsigned int addr, unsigned int value) __smallc __z88dk_callee;
extern unsigned int xo_vram_read(unsigned int addr) __z88dk_fastcall;
extern void xo_xr_write(unsigned int addr, unsigned int value) __smallc __z88dk_callee;
extern unsigned int xo_xr_read(unsigned int addr) __z88dk_fastcall;

/* One of the sixteen main registers, 0 to 15, read live. The two bytes are
   read with interrupts held off, since the pair must not be split.

   The one worth having is XM_FEATURE, register 15. Bits 0 to 3 are MONRES:
   0 for the 640x480 bitstream, 1 for the 848x480 one. Bits 12 to 15 are
   the FPGA configuration number.

   xo_mode() reads MONRES itself and caches the width it derives, which is
   what xo_width() returns. That is a SNAPSHOT taken at mode set. A program
   can switch bitstream afterwards, through XM_INT_CTRL bit 15 with the
   configuration number in bits 9 and 8, and the cached width is then stale
   with nothing to show it. A live read of XM_FEATURE is how to notice. */
extern unsigned int xo_reg_read(int reg) __z88dk_fastcall;

/* 1 if the card can fill areas by itself; xo_init sets it. Setting it to 0
 * makes the library fill them a pixel at a time, which only testing needs. */
extern unsigned char xo_blitter;

#endif

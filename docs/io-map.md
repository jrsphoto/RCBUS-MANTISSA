# I/O map

## MANTISSA

The card uses 32 ports from the base address set on SW1, which is normally $40.

| Offset | CIR register | Port at base $40 | Access | Use |
|---|---|---|---|---|
| $00-$01 | Response | $40, $41 | read | status and protocol primitive (MSB first) |
| $02-$03 | Control | $42, $43 | write | write $0001 to abort an instruction |
| $04-$05 | Save | $44, $45 | read | FSAVE format word |
| $06-$07 | Restore | $46, $47 | read/write | FRESTORE format word |
| $08-$09 | Operation word | $48, $49 | write | 68020 mode only; not used |
| $0A-$0B | Command | $4A, $4B | write | FPU command word; starts execution |
| $0C-$0D | reserved | $4C, $4D | - | |
| $0E-$0F | Condition | $4E, $4F | write | condition predicate |
| $10-$13 | Operand | $50-$53 | read/write | operand bytes, MSB at $50 |
| $14-$15 | Register select | $54, $55 | read | FMOVEM register mask |
| $16-$17 | reserved | $56, $57 | - | |
| $18-$1B | Instruction address | $58-$5B | write | program counter, when a primitive has PC set; see `docs/fpu-protocol.md` section E |
| $1C-$1F | Operand address | $5C-$5F | - | not implemented by the FPCP; reads return all ones |

The switch settings are in section 3 of [glue-logic.md](glue-logic.md), and [fpu-protocol.md](fpu-protocol.md) explains how the registers are used.

## Xosera video card

Xosera uses 32 ports from the base address set by jumper J4, normally $A0. There are sixteen 16-bit registers, and register `n` is at base + 2n and base + 2n + 1.

The even port is the high byte. Write it first, because the access happens when you write the odd port. With `XM_DATA`, the card holds the even byte in a latch and writes VRAM when the odd byte arrives, so don't let anything else touch the card between the two. This comes from `rtl/reg_interface.sv`, `rtl/bus_interface.sv` and `XOSERA_RCBUS.kicad_sch` in the Xosera sources.

| Register | Name | Ports at base $A0 | Use |
|---|---|---|---|
| 0 | `XM_SYS_CTRL` | $A0, $A1 | status bits (high), VRAM nibble write mask (low) |
| 1 | `XM_INT_CTRL` | $A2, $A3 | interrupt mask and status |
| 2 | `XM_TIMER` | $A4, $A5 | read the 0.1 ms timer; reading the high byte latches the low |
| 3 | `XM_RD_XADDR` | $A6, $A7 | XR address for reads through `XM_XDATA` |
| 4 | `XM_WR_XADDR` | $A8, $A9 | XR address for writes through `XM_XDATA` |
| 5 | `XM_XDATA` | $AA, $AB | the XR data window; the address steps by one after each access |
| 6 | `XM_RD_INCR` | $AC, $AD | added to `XM_RD_ADDR` after each read |
| 7 | `XM_RD_ADDR` | $AE, $AF | VRAM read address |
| 8 | `XM_WR_INCR` | $B0, $B1 | added to `XM_WR_ADDR` after each write |
| 9 | `XM_WR_ADDR` | $B2, $B3 | VRAM write address; writing it causes no VRAM access |
| 10 | `XM_DATA` | $B4, $B5 | the VRAM data window |
| 11 | `XM_DATA_2` | $B6, $B7 | a second one, treated identically |
| 12 | `XM_PIXEL_X` | $B8, $B9 | write only; sets `WR_ADDR` and the nibble mask |
| 13 | `XM_PIXEL_Y` | $BA, $BB | write only; the same |
| 14 | `XM_UART` | $BC, $BD | the UPduino's USB serial, if the bitstream has it |
| 15 | `XM_FEATURE` | $BE, $BF | read only; feature bits |

The library in `software/xosera/xosera.z80` works at any of the eight addresses J4 can select.

## Xosera XR address space

Everything else on the card is in a separate 16-bit address space called XR. To reach it, write an address to `XM_WR_XADDR` or `XM_RD_XADDR` and then use `XM_XDATA` for the data. The addresses below aren't Z80 port numbers.

They come from `xosera_m68k_defs.h` and `rtl/xosera_pkg.sv` in the Xosera sources, and `software/xosera/xosera.z80` has the same values.

| XR address | Name | Use |
|---|---|---|
| `$0000` | `XR_VID_CTRL` | border color, and bit 15 swaps which palette each playfield reads |
| `$0001` | `XR_COPP_CTRL` | copper enable |
| `$0004` | `XR_VID_LEFT` | left edge of the display window |
| `$0005` | `XR_VID_RIGHT` | right edge, plus one |
| `$0010` | `XR_PA_GFX_CTRL` | playfield A: colorbase, blank, bitmap, bpp, repeats |
| `$0011` | `XR_PA_TILE_CTRL` | playfield A: tile base, where tiles and tilemap live, tile height |
| `$0012` | `XR_PA_DISP_ADDR` | playfield A: VRAM word the display starts at |
| `$0013` | `XR_PA_LINE_LEN` | playfield A: VRAM words a display row |
| `$0014` | `XR_PA_HV_FSCALE` | playfield A: fractional scaling |
| `$0015` to `$0017` | `XR_PA_H_SCROLL`, `V_SCROLL`, `LINE_ADDR` | |
| `$0018` to `$001F` | `XR_PB_*` | the same eight for playfield B, the overlay |
| `$4000` to `$53FF` | tile and tilemap memory | the card arrives with the Atari ST 8x16 font at `$4000` |
| `$8000` to `$80FF` | `XR_COLOR_A_ADDR` | palette A, 256 words of `0xARGB`, four bits a channel |
| `$8100` to `$81FF` | `XR_COLOR_B_ADDR` | palette B |
| `$8200` to `$82FF` | `XR_POINTER_ADDR` | hardware pointer |
| `$C000` to `$C5FF` | `XR_COPPER_ADDR` | copper program |

### GFX_CTRL

| Bits | Field | |
|---|---|---|
| 0-1 | vertical repeat | 0 is 1x, 1 is 2x, 2 is 3x, 3 is 4x |
| 2-3 | horizontal repeat | the same |
| 4-5 | bits a pixel | 0 is 1, 1 is 4, 2 is 8 |
| 6 | bitmap | clear means tiled |
| 7 | blank | |
| 8-15 | colorbase | exclusive-ORed into the color index before lookup |

### Text mode

Each character is one word of VRAM (`rtl/xosera_pkg.sv`):

| Bits | |
|---|---|
| 0-7 | glyph index, 256 of them |
| 8-11 | foreground color, palette entries 0-15 |
| 12-15 | background color |

### Playfield B over playfield A

Each palette entry has four bits of alpha as well as twelve bits of color. The alpha in palette A selects how the alpha in palette B is used, and `00xx` blends A with B using B's alpha.

At power-up, every alpha in palette A is 0. In palette B they're all `$F` except entry 0, which is 0. Playfield B therefore covers A wherever its color index isn't 0.

If you write palette A entries with a high alpha, the overlay disappears without any error.

### Memory used by the console

The card has 65,536 words of memory and the RomWBW console uses some of it. I read these addresses from my own card and checked them against `Source/HBIOS/xosera.asm` in RomWBW.

| words | what |
|---|---|
| 0 to 2,399 | the console's text map, 80 words a row, 30 rows |
| 60,000 to 63,179 | the demos' own overlay, `XO_TEXT_VRAM` |
| 64,512 to 65,535 | the 8x8 font the driver copies up for its 80x60 build |

The 8x16 font for the 80x30 console is in tile memory, so it isn't in this table.

If a program draws over the console's text map, the text is lost and you'll see colored bars after it exits. Restoring the display registers doesn't fix that, and neither does scrolling.

Start your picture at `XO_DRAW_BASE`, word 4,800, to leave room for the text map in either the 80x30 or the 80x60 console. A full-size picture takes 50,880 words and ends at 55,679, below the overlay.

To clean up a console that's already been overwritten, run `./build.sh fix` in `software/xosera` and use the `XOFIX.COM` it makes.

## Xosera blitter and pixel addressing

These are build-time options in Xosera, so not every card has them. Mine reads $0470 from XM_FEATURE:

| bits | field | value | |
|---|---|---:|---|
| 0-3 | MONRES | 0 | 640x480 |
| 4 | COPP | 1 | copper present |
| 5 | BLIT | 1 | blitter present |
| 6 | PF_B | 1 | playfield B present |
| 7 | UART | 0 | no UART |
| 8-11 | AUDCHAN | 4 | four audio channels |

There's no feature bit for pixel addressing. To find out whether a card has it, use it and read back the result, as `software/xosera/test/blitprobe.z80` does. It works on mine.

### Pixel addressing

To set it up, write the buffer's base word address to XM_PIXEL_X and the row width in words to XM_PIXEL_Y, then write the high byte of XM_SYS_CTRL to latch them. In SYS_CTRL, bit 8 selects an 8-bit pixel mask and bit 9 turns the mask off.

After that, writing x to XM_PIXEL_X and y to XM_PIXEL_Y sets XM_WR_ADDR and the nibble write mask. The card calculates `base + y * width + (x >> 2)`, which assumes 4 bits per pixel. In an 8-bit mode, double x first.

The leftmost pixel is in the high nibble:

| x mod 4 | nibble | bits |
|---:|---:|---|
| 0 | 3 | 15-12 |
| 1 | 2 | 11-8 |
| 2 | 1 | 7-4 |
| 3 | 0 | 3-0 |

### The blit registers, XR $40 to $49

| address | register | |
|---|---|---|
| $40 | BLIT_CTRL | bits 15-8 transparency value, 5 transparency 8-bit, 4 transparency on, 0 source is a constant |
| $41 | BLIT_ANDC | AND-complement constant |
| $42 | BLIT_XOR | XOR constant |
| $43 | BLIT_MOD_S | added to the source after each line |
| $44 | BLIT_SRC_S | source address, or the constant value |
| $45 | BLIT_MOD_D | added to the destination after each line |
| $46 | BLIT_DST_D | destination address |
| $47 | BLIT_SHIFT | bits 15-12 first word nibble mask, 11-8 last word nibble mask, 1-0 right shift in nibbles |
| $48 | BLIT_LINES | lines minus 1 |
| $49 | BLIT_WORDS | words a line minus 1. Writing this starts the blit. |

Each word written is `D = (S AND NOT andc) XOR xor`, where `andc` and `xor` are the constants above. The nibble masks and the transparency test are applied after that. This comes from `rtl/blitter_slim.sv`.

### Waiting for the blitter

SYS_CTRL has two status bits for the blitter, and they clear at different times.

| | means | wait on it to |
|---|---|---|
| bit 14, FULL | the one-deep queue will take another operation | queue more work |
| bit 13, BUSY | the blitter has written its last word | read back what it drew |

FULL clears when the blitter takes an operation off the queue, before it has written anything. If you're going to read back what it drew, wait for BUSY. My first test program waited for FULL and found the last word hadn't been written yet.

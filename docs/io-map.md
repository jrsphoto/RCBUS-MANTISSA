# Z180 I/O port map for the MC68882 CIRs

Rev C (decision D11): 32 ports from the base set by SW1; default and the author's machine $40. Each register is read and written at the same port, base + offset. The FPU's own A4..A0 select the register.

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

Other bases: add the offset to the base in `docs/glue-logic.md`, section 3. Protocol details: `docs/fpu-protocol.md`.

## Xosera video card

32 ports from the base set by jumper J4; default and the author's machine $A0.
Sixteen 16-bit registers, each a pair of ports. On the RCBus carrier board
address line A0 drives the card's byte select and A1 to A4 its register
number, so register `n` is at base + 2n and base + 2n + 1.

**The even port is the high byte, and writing the odd port is what commits
the access.** That is the 68000 convention Xosera was built around, and the
carrier board does nothing to change it. For `XM_DATA` the even byte goes
into a latch inside the card and the odd byte write is when VRAM is
actually written, so the two bytes must go out in that order and must not
be split by anything else that touches the card. Confirmed on 2026-12-23
from `rtl/reg_interface.sv`, `rtl/bus_interface.sv` and
`XOSERA_RCBUS.kicad_sch` in the Xosera sources; this closed X1.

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

The driver is `software/xosera/xosera.z80`, which moves to
any of the eight bases J4 can select.

## Xosera XR address space

The sixteen ports above are the whole of Xosera's I/O footprint. Everything
else on the card lives in a separate 16-bit address space, the XR space,
reached by writing an address to `XM_WR_XADDR` or `XM_RD_XADDR` and then the
data through `XM_XDATA`. These are not Z80 port numbers.

Taken from the card's own `xosera_m68k_defs.h` and `rtl/xosera_pkg.sv`, not
inferred. `software/xosera/xosera.z80` mirrors these as
equates; this table is the home.

| XR address | Name | Use |
|---|---|---|
| `$0000` | `XR_VID_CTRL` | border colour, and bit 15 swaps which palette each playfield reads |
| `$0001` | `XR_COPP_CTRL` | copper enable |
| `$0004` | `XR_VID_LEFT` | left edge of the display window |
| `$0005` | `XR_VID_RIGHT` | right edge, plus one |
| `$0010` | `XR_PA_GFX_CTRL` | playfield A: colourbase, blank, bitmap, bpp, repeats |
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

### GFX_CTRL, the word that picks a video mode

| Bits | Field | |
|---|---|---|
| 0-1 | vertical repeat | 0 is 1x, 1 is 2x, 2 is 3x, 3 is 4x |
| 2-3 | horizontal repeat | the same |
| 4-5 | bits a pixel | 0 is 1, 1 is 4, 2 is 8 |
| 6 | bitmap | clear means tiled |
| 7 | blank | |
| 8-15 | colourbase | exclusive-ORed into the colour index before lookup |

### The 1-bpp tile word, which is what text mode writes

One VRAM word per character, from `rtl/xosera_pkg.sv`:

| Bits | |
|---|---|
| 0-7 | glyph index, 256 of them |
| 8-11 | foreground colour, palette entries 0-15 |
| 12-15 | background colour |

### How playfield B gets on top

Each palette entry carries four bits of alpha above its twelve of colour. The
alpha in palette **A** picks how the alpha in palette **B** is used; `00xx`
means blend A with B using B's alpha. The card powers up with every palette A
alpha at 0 and every palette B alpha at `$F` except entry 0, which is 0. So B
appears over A, and A shows through wherever B's index is 0.

**A demo that writes palette A entries with a high alpha hides the overlay**,
and nothing reports it.

### What the console keeps in the card's memory

The card's memory is 65,536 words, and the console is already using some of
it. Read off the board on 2026-12-27 and confirmed against RomWBW's
`Source/HBIOS/xosera.asm`:

| words | what |
|---|---|
| 0 to 2,399 | the console's text map, 80 words a row, 30 rows |
| 60,000 to 63,179 | the demos' own overlay, `XO_TEXT_VRAM` |
| 64,512 to 65,535 | the 8x8 font the driver copies up for its 80x60 build |

The 8x16 font the 80x30 build uses is **not** here: it stays in tile memory,
a separate address space. `PB_TILE_CTRL` reads `$400F`, and that `$4000` is
an address in tile memory, not in the card's memory.

The driver blanks playfield A and puts the text on playfield B, so the text
map is the only thing of the console's that a demo can land on. It is enough:
a demo that drew from word 0 wrote over the console's screen, and putting the
display registers back afterwards did not bring it back, because what was
lost was the memory and not the settings. The console then returned reading
picture as characters, character code from one pixel and colour from the
next, which on screen is a field of evenly spaced coloured bars. Scrolling
does not mend it, because the driver scrolls by moving rows rather than
rewriting them.

So **a demo's picture starts at `XO_DRAW_BASE`, word 4,800**, which clears the
text map in both of the driver's builds, 80x30 and 80x60. A full-size picture
is 50,880 words and runs to 55,679, clear of the overlay above it. Test 35 of
the Xosera library's suite checks this and states the console's requirement
as its own number, because a test that compares the library against its own
constant passes whatever that constant says, including 0.

`./build.sh fix` in `software/xosera/` builds `XOFIX.COM`, which puts
a ruined text map back to spaces on a machine that ran the older demos.

## Xosera blitter and pixel addressing

Both are build-time options in the gateware. The author's card, read from
XM_FEATURE on 2026-12-26, answers **$0470**:

| bits | field | value | |
|---|---|---:|---|
| 0-3 | MONRES | 0 | 640x480 |
| 4 | COPP | 1 | copper present |
| 5 | BLIT | 1 | **blitter present** |
| 6 | PF_B | 1 | playfield B present |
| 7 | UART | 0 | no UART |
| 8-11 | AUDCHAN | 4 | four audio channels |

Pixel addressing has **no feature bit**, so the only way to know is to use
it and read the result back. Confirmed working on this card by
`software/xosera/test/blitprobe.z80`.

### Pixel addressing

Set up by loading XM_PIXEL_X with the buffer's base word address and
XM_PIXEL_Y with the row width in words, then writing the HIGH byte of
XM_SYS_CTRL, which is what latches them. Bits 9 and 8 of SYS_CTRL are the
mask options: bit 8 selects an 8-bit pixel mask, bit 9 suppresses the mask
entirely.

Afterwards, writing XM_PIXEL_X then XM_PIXEL_Y sets XM_WR_ADDR and the
nibble write mask. The card computes `base + y * width + (x >> 2)`. The
shift is always by 2, so these are 4bpp coordinates; at 8bpp the caller
doubles x.

Within a word, pixels run from the high nibble to the low one, left to
right:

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
| $49 | BLIT_WORDS | words a line minus 1. **Writing this starts the blit.** |

Each word written is `D = (S AND NOT ANDC) XOR XOR`, under the first or last
word's nibble mask and the transparency test. Taken from
`rtl/blitter_slim.sv`, not guessed.

### The two status bits are not the same question

SYS_CTRL bit 14 (BLIT_FULL) and bit 13 (BLIT_BUSY) clear at different times,
and treating them as one thing costs you the far end of every blit.

| | means | wait on it to |
|---|---|---|
| bit 14, FULL | the one-deep queue will take another operation | queue more work |
| bit 13, BUSY | the blitter has written its last word | read back what it drew |

FULL clears as soon as the blitter takes the operation off the queue, with
every word of it still to write. The hardware probe's first run waited on
FULL and then read the buffer: the first word was right and the last word
was untouched. Waiting on BUSY instead, the same probe on the same card
reads $5555 at both ends. On screen the fault is invisible, because by the
time you look the blit is long finished. It only shows when a program reads
back what it drew.

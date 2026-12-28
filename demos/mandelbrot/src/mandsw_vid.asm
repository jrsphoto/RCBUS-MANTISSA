; mandsw_vid.asm - the three video calls the software Mandelbrot needs.
;
; The Xosera library is assembly with its own jump table, and there are no C
; bindings for it yet. Rather than invent a half set here, this exposes
; exactly what one demo needs: switch the screen on, hand it a row, switch it
; back. Everything else, including the palette, is the same code and the same
; data the FPU version uses, so the two pictures are drawn by identical means
; and only the arithmetic differs. That is the whole point of the comparison.
;
; The row number is kept here rather than passed in, so every entry point
; takes at most one argument and can use __z88dk_fastcall, which puts it in
; HL. Two-argument calls would drag in the stack convention for no gain.

        SECTION code_user
        PUBLIC  _vidon
        PUBLIC  _vidrow
        PUBLIC  _vidoff
        PUBLIC  _xtimer
        PUBLIC  _chkesc
        PUBLIC  _pch
        PUBLIC  _waitkey

BDOS    EQU     0005h

; vidon() - 320x240 8bpp, the FPU version's palette, cleared, title overlay.
; Returns 0 if the card answered, non-zero if it did not.
_vidon:
        LD      HL, 0
        LD      (SW_ROW), HL
        CALL    XO_INIT
        JP      C, VON_NONE

        LD      HL, XR_PA_GFX_CTRL
        CALL    XO_XR_RD
        LD      (SV_GFX), DE
        LD      HL, XR_PA_TILE_CTRL
        CALL    XO_XR_RD
        LD      (SV_TILE), DE
        LD      HL, XR_PA_DISP_ADDR
        CALL    XO_XR_RD
        LD      (SV_DISP), DE
        LD      HL, XR_PA_LINE_LEN
        CALL    XO_XR_RD
        LD      (SV_LLEN), DE
        LD      HL, XR_PB_GFX_CTRL
        CALL    XO_XR_RD
        LD      (SV_PBGFX), DE
        LD      HL, XR_PB_TILE_CTRL
        CALL    XO_XR_RD
        LD      (SV_PBTILE), DE
        LD      HL, XR_PB_DISP_ADDR
        CALL    XO_XR_RD
        LD      (SV_PBDISP), DE
        LD      HL, XR_PB_LINE_LEN
        CALL    XO_XR_RD
        LD      (SV_PBLLEN), DE

        LD      A, XO_MODE_8BPP
        CALL    XO_MODE_SET
        JP      C, VON_NONE
        LD      HL, XR_COLOR_A_ADDR
        LD      IX, PAL_SRC
        LD      BC, 256
        CALL    XO_XR_BLOCK
        JP      C, VON_NONE
        LD      DE, 0
        CALL    XO_CLEAR
        JP      C, VON_NONE

        LD      HL, 0
        CALL    XO_TEXT_ON
        JP      C, VON_NONE
        LD      A, 00Fh
        CALL    XO_TEXT_COLOUR
        LD      D, 0
        LD      E, 1
        CALL    XO_TEXT_AT
        LD      HL, SW_TITLE
        CALL    XO_TEXT_STR
        LD      HL, 0                   ; 0: the card is there
        RET
VON_NONE:
        LD      HL, 1
        RET

; vidrow(buf) - stream 320 bytes at HL to the next row down the screen.
_vidrow:
        PUSH    HL
        LD      DE, (SW_ROW)
        POP     HL
        CALL    XO_ROW_BLIT
        LD      HL, (SW_ROW)
        INC     HL
        LD      (SW_ROW), HL
        RET

; vidoff() - everything back the way the console had it.
_vidoff:
        LD      HL, XR_PB_GFX_CTRL
        LD      DE, GFX_BLANK
        CALL    XO_XR_WR
        LD      HL, XR_PB_DISP_ADDR
        LD      DE, (SV_PBDISP)
        CALL    XO_XR_WR
        LD      HL, XR_PB_LINE_LEN
        LD      DE, (SV_PBLLEN)
        CALL    XO_XR_WR
        LD      HL, XR_PB_TILE_CTRL
        LD      DE, (SV_PBTILE)
        CALL    XO_XR_WR
        LD      HL, XR_COLOR_A_ADDR
        LD      IX, PAL_DEF
        LD      BC, 256
        CALL    XO_XR_BLOCK
        LD      HL, XR_PB_GFX_CTRL
        LD      DE, (SV_PBGFX)
        CALL    XO_XR_WR
        LD      HL, XR_PA_TILE_CTRL
        LD      DE, (SV_TILE)
        CALL    XO_XR_WR
        LD      HL, XR_PA_DISP_ADDR
        LD      DE, (SV_DISP)
        CALL    XO_XR_WR
        LD      HL, XR_PA_LINE_LEN
        LD      DE, (SV_LLEN)
        CALL    XO_XR_WR
        LD      HL, XR_PA_GFX_CTRL
        LD      DE, (SV_GFX)
        JP      XO_XR_WR

; Xosera XM_TIMER: reading the high byte latches the low, so no tearing.
_xtimer:
        IN      A, (0A4h)
        LD      H, A
        IN      A, (0A5h)
        LD      L, A
        RET

; pch(c) - one character to the console through function 6, which does no
; keyboard polling. The progress dots go through this rather than printf,
; because a run this long gives the polling calls hundreds of chances to
; abort it on a stray character. printf is only used once the run is over.
_pch:
        LD      A, L
        LD      E, A
        LD      C, 6
        JP      BDOS

; waitkey() - wait for any key. Poll-free, for the same reason as pch: this
; runs with the screen still in bitmap mode, and a Ctrl-C abort here would
; leave it that way.
_waitkey:
        LD      E, 0FFh
        LD      C, 6
        CALL    BDOS
        OR      A
        JR      Z, _waitkey
        LD      L, A
        LD      H, 0
        RET

; chkesc() - 1 once Escape has been pressed, 0 if not. Does not wait.
; BDOS function 6 with E = $FF reads the console without waiting and without
; the Ctrl-C handling that functions 1, 2 and 9 carry. See README.md.
_chkesc:
        LD      E, 0FFh
        LD      C, 6
        CALL    BDOS
        LD      HL, 0
        CP      01Bh
        RET     NZ
        INC     L
        RET

        INCLUDE "xosera.z80"
        INCLUDE "xopal_default.inc"

; The same palette the FPU version uses, pulled from the same file, so the
; two pictures cannot differ through a colour table.
        INCLUDE "mandel_gfx_pal.inc"

SW_TITLE: DEFB "Software float   320x240   60 iterations", 0
SW_ROW:   DEFW 0
SV_GFX:   DEFW 0
SV_TILE:  DEFW 0
SV_DISP:  DEFW 0
SV_LLEN:  DEFW 0
SV_PBGFX: DEFW 0
SV_PBTILE: DEFW 0
SV_PBDISP: DEFW 0
SV_PBLLEN: DEFW 0

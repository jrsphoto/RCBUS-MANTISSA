; ============================================================================
; xosera_c.asm - the C side of the Xosera library. xosera.h says what each
; call does; this file only says how. New and not well tested: see there.
;
; Everything goes through xosera.z80, which is included at the end, so a
; program adds this one file to its zcc line.
;
; Calls with one argument take it in HL (__z88dk_fastcall). The rest are
; __smallc __z88dk_callee: arguments pushed left to right as 16-bit values,
; so the LAST is on top, and taken off the stack here. IX and IY are kept.
;
; Two things the assembly library leaves to its caller are done here instead:
;
;   After a fill is queued the card is still drawing. XC_BUSY says so, and
;   every call that then touches video memory waits first (XC_SYNC).
;
;   The card's pixel addressing holds the address of one page. It is set
;   again after every mode change and flip (XC_PIXON).
; ============================================================================
        SECTION code_user

        PUBLIC  _xo_set_base
        PUBLIC  _xo_init
        PUBLIC  _xo_exit
        PUBLIC  _xo_mode
        PUBLIC  _xo_width
        PUBLIC  _xo_height
        PUBLIC  _xo_clear
        PUBLIC  _xo_pixel
        PUBLIC  _xo_get_pixel
        PUBLIC  _xo_line
        PUBLIC  _xo_hline
        PUBLIC  _xo_rect
        PUBLIC  _xo_row
        PUBLIC  _xo_palette
        PUBLIC  _xo_flip
        PUBLIC  _xo_vblank
        PUBLIC  _xo_text_at
        PUBLIC  _xo_text
        PUBLIC  _xo_text_color
        PUBLIC  _xo_text_clear
        PUBLIC  _xo_text_off
        PUBLIC  _xo_text_on
        PUBLIC  _xo_text_setup
        PUBLIC  _xo_timer
        PUBLIC  _xo_wait
        PUBLIC  _xo_vram_write
        PUBLIC  _xo_vram_read
        PUBLIC  _xo_xr_write
        PUBLIC  _xo_xr_read
        PUBLIC  _xo_reg_read
        PUBLIC  _xo_blitter

; --- starting and stopping --------------------------------------------------

; int xo_set_base(int port)
_xo_set_base:
        LD      A, L
        CALL    XO_SET_BASE
        JP      XC_RETA

; int xo_init(void) - a second call without an xo_exit checks the card again
; but keeps the settings saved the first time.
_xo_init:
        CALL    XO_INIT
        JP      C, XC_RETA
        LD      A, (XC_ACTIVE)
        OR      A
        JP      NZ, XC_RET0
        CALL    XO_HAS_BLIT
        LD      (_xo_blitter), A
        XOR     A
        LD      (XC_BUSY), A
        LD      (XC_PALSET), A
        LD      HL, 0
        LD      (XC_ROW), HL
        LD      (XC_COL), HL
        LD      BC, XC_SAVE             ; what the console had
        LD      HL, XC_REGS
XCI_NEXT:
        LD      E, (HL)
        INC     HL
        PUSH    HL
        LD      L, E
        LD      H, 0
        PUSH    BC
        CALL    XO_XR_RD
        POP     BC
        LD      A, E
        LD      (BC), A
        INC     BC
        LD      A, D
        LD      (BC), A
        INC     BC
        POP     HL
        LD      A, (HL)
        CP      0FFh
        JR      NZ, XCI_NEXT
        LD      A, 1
        LD      (XC_ACTIVE), A
XC_RET0:
        XOR     A
XC_RETA:                                ; A as a C int
        LD      L, A
        LD      H, 0
        RET

; The registers xo_init saves and xo_exit puts back, low byte of the XR
; address. The two GFX_CTRLs are last: they switch a layer on, and it must
; not draw until the rest of its settings are right.
XC_REGS:
        DEFB    XR_PB_TILE_CTRL, XR_PB_DISP_ADDR, XR_PB_LINE_LEN
        DEFB    XR_PB_HV_FSCALE, XR_PB_H_SCROLL, XR_PB_V_SCROLL
        DEFB    XR_PA_TILE_CTRL, XR_PA_DISP_ADDR, XR_PA_LINE_LEN
        DEFB    XR_PA_HV_FSCALE, XR_PA_H_SCROLL, XR_PA_V_SCROLL
        DEFB    XR_PB_GFX_CTRL, XR_PA_GFX_CTRL
        DEFB    0FFh
XC_NREGS        EQU     14

; void xo_exit(void)
_xo_exit:
        LD      A, (XC_ACTIVE)
        OR      A
        RET     Z                       ; nothing was saved
        XOR     A
        LD      (XC_ACTIVE), A
        LD      (XO_MODE_BPP), A        ; no mode set: drawing does nothing
        LD      H, A
        LD      L, A
        LD      (XO_MODE_W), HL
        LD      (XO_MODE_H), HL
        LD      (XO_TEXT_COLS), HL
        LD      (XO_TEXT_ROWS), HL
        CALL    XC_SYNC
        LD      HL, XR_PB_GFX_CTRL      ; both layers dark meanwhile
        LD      DE, GFX_BLANK
        CALL    XO_XR_WR
        LD      HL, XR_PA_GFX_CTRL
        LD      DE, GFX_BLANK
        CALL    XO_XR_WR
        LD      A, (XC_PALSET)          ; the power-up colors, if changed
        OR      A
        JR      Z, XCE_NOPAL
        PUSH    IX
        LD      IX, PAL_DEF
        LD      BC, 256
        CALL    XO_PAL_A
        POP     IX
XCE_NOPAL:
        LD      HL, 0                   ; and the write mask back to all four
        LD      DE, 1                   ; nibbles, which XO_VRAM_SETW does
        CALL    XO_VRAM_SETW
        LD      BC, XC_SAVE
        LD      HL, XC_REGS
XCE_NEXT:
        LD      A, (BC)
        LD      E, A
        INC     BC
        LD      A, (BC)
        LD      D, A
        INC     BC
        LD      A, (HL)
        INC     HL
        PUSH    HL
        LD      L, A
        LD      H, 0
        CALL    XO_XR_WR                ; BC survives
        POP     HL
        LD      A, (HL)
        CP      0FFh
        JR      NZ, XCE_NEXT
        RET

; int xo_mode(int mode)
_xo_mode:
        CALL    XC_SYNC
        LD      A, H                    ; 256 is not mode 0
        OR      A
        LD      A, L
        JR      Z, XCM_SET
        LD      A, 0FFh
XCM_SET:
        CALL    XO_MODE_SET
        JP      C, XC_RETA
        LD      HL, 0                   ; replaces the console's text layer
        CALL    XO_TEXT_ON
        LD      HL, 0
        LD      (XC_ROW), HL
        LD      (XC_COL), HL
        LD      A, (XO_MODE_ID)         ; clear page 1, then page 0. Page 0
        OR      A                       ; is left on screen and drawn into
        JR      Z, XCM_PAGE0
        LD      A, 1
        CALL    XO_DRAW_TO
        LD      HL, 0
        CALL    _xo_clear
        CALL    XC_SYNC
        XOR     A
        CALL    XO_DRAW_TO
XCM_PAGE0:
        CALL    XC_PIXON
        LD      HL, 0
        CALL    _xo_clear
        JP      XC_RET0

_xo_width:
        LD      HL, (XO_MODE_W)
        RET
_xo_height:
        LD      HL, (XO_MODE_H)
        RET

; --- shared pieces ----------------------------------------------------------

; Wait for a fill still being drawn, if there is one. Keeps BC, DE, HL.
_xo_wait:
XC_SYNC:
        LD      A, (XC_BUSY)
        OR      A
        RET     Z
        CALL    XO_BLIT_WAIT
        XOR     A
        LD      (XC_BUSY), A
        RET

; Point the card's pixel addressing at the page being drawn. XO_PIXEL_ON
; sets it up for 4bpp. For 8bpp the same byte is written again with the wide
; mask option: PIXEL_X and PIXEL_Y still hold the base and the width, so
; latching them a second time changes nothing.
XC_PIXON:
        CALL    XO_PIXEL_ON
        LD      A, (XO_MODE_BPP)
        CP      8
        RET     NZ
        LD      A, (XO_BASE_NOW)
        LD      C, A
        LD      A, 1
        OUT     (C), A
        RET

; A = a color, out as the byte that fills a run: one pixel in 8bpp, the same
; color twice in 4bpp. Uses E.
XC_COLBYTE:
        LD      E, A
        LD      A, (XO_MODE_BPP)
        CP      8
        LD      A, E
        RET     Z
        AND     00Fh
        LD      E, A
        RLCA
        RLCA
        RLCA
        RLCA
        OR      E
        RET

; Clip a run. HL = start, DE = length, BC = limit; CY=1 if none of it is
; between 0 and limit-1.
XC_CLIP1:
        LD      A, D
        OR      E
        JR      Z, XCC_NONE
        BIT     7, D
        JR      NZ, XCC_NONE
        BIT     7, H
        JR      Z, XCC_POS
        ADD     HL, DE                  ; starts before 0: what is left of it
        BIT     7, H
        JR      NZ, XCC_NONE
        LD      A, H
        OR      L
        JR      Z, XCC_NONE
        EX      DE, HL
        LD      HL, 0
XCC_POS:
        LD      A, C                    ; BC = room to the right of the start
        SUB     L
        LD      C, A
        LD      A, B
        SBC     A, H
        LD      B, A
        JR      C, XCC_NONE
        OR      C
        JR      Z, XCC_NONE
        PUSH    HL
        LD      H, D
        LD      L, E
        OR      A
        SBC     HL, BC
        POP     HL
        JR      C, XCC_FITS
        LD      D, B
        LD      E, C
XCC_FITS:
        OR      A
        RET
XCC_NONE:
        SCF
        RET

; Is (HL, DE) on the screen? CY=1 if so. Keeps HL and DE. An unsigned
; compare also turns away anything negative.
XC_ONSCREEN:
        PUSH    HL
        LD      BC, (XO_MODE_W)
        OR      A
        SBC     HL, BC
        POP     HL
        RET     NC
        PUSH    HL
        LD      H, D
        LD      L, E
        LD      BC, (XO_MODE_H)
        OR      A
        SBC     HL, BC
        POP     HL
        RET

; Plot one pixel: HL = x, DE = y, the fill byte in XC_CBYTE. Off-screen ones
; are dropped. The card works out the address and which part of the word to
; write; in 8bpp it wants x doubled.
XC_PLOT:
        CALL    XC_ONSCREEN
        RET     NC
        CALL    XC_SYNC
        LD      A, (XO_MODE_BPP)
        CP      8
        JR      NZ, XCP_X
        ADD     HL, HL
XCP_X:
        LD      A, (XC_CBYTE)
        LD      B, A
        LD      A, (XO_BASE_NOW)
        ADD     A, XM_PIXEL_X * 2
        LD      C, A
        CALL    XO_ENTER_CRIT
        PUSH    AF
                OUT     (C), H
                INC     C
                OUT     (C), L
                INC     C
                OUT     (C), D
                INC     C
                OUT     (C), E          ; address and mask are set by this
                LD      A, C
                SUB     XM_PIXEL_Y * 2 + 1 - XM_DATA * 2
                LD      C, A
                OUT     (C), B
                INC     C
                OUT     (C), B
        POP     AF
        JP      XO_EXIT_CRIT

; --- drawing ----------------------------------------------------------------

; void xo_pixel(int x, int y, int color)
_xo_pixel:
        POP     HL                      ; return address
        POP     BC                      ; color
        POP     DE                      ; y
        EX      (SP), HL                ; x
        PUSH    DE
        LD      A, C
        CALL    XC_COLBYTE
        LD      (XC_CBYTE), A
        POP     DE
        JP      XC_PLOT

; int xo_get_pixel(int x, int y)
_xo_get_pixel:
        POP     HL
        POP     DE                      ; y
        EX      (SP), HL                ; x
        CALL    XC_ONSCREEN
        JR      C, XCG_ON
        LD      HL, -1
        RET
XCG_ON:
        CALL    XC_SYNC
        PUSH    HL
        EX      DE, HL
        CALL    XO_ROW_ADDR             ; HL = the row's first word
        POP     DE                      ; x
        PUSH    DE
        SRL     D
        RR      E
        LD      A, (XO_MODE_BPP)
        CP      8
        JR      Z, XCG_ADDR
        SRL     D
        RR      E
XCG_ADDR:
        ADD     HL, DE
        CALL    _xo_vram_read           ; HL = the word
        POP     DE
        LD      A, (XO_MODE_BPP)
        CP      8
        JR      NZ, XCG_4
        BIT     0, E                    ; even pixels are in the high byte
        JR      NZ, XCG_LOW
        LD      L, H
XCG_LOW:
        LD      H, 0
        RET
XCG_4:
        BIT     1, E                    ; pixels 0 and 1 are in the high byte
        JR      NZ, XCG_4L
        LD      L, H
XCG_4L:
        LD      A, L
        BIT     0, E                    ; and the even one in its high half
        JR      NZ, XCG_4R
        RRCA
        RRCA
        RRCA
        RRCA
XCG_4R:
        AND     00Fh
        LD      L, A
        LD      H, 0
        RET

; void xo_clear(int color)
_xo_clear:
        LD      A, L
        CALL    XC_COLBYTE
        LD      (XC_CBYTE), A
        LD      HL, 0
        LD      (XC_X), HL
        LD      (XC_Y), HL
        LD      HL, (XO_MODE_W)
        LD      (XC_W), HL
        LD      HL, (XO_MODE_H)
        LD      (XC_H), HL
        LD      A, (_xo_blitter)
        OR      A
        JR      NZ, XC_FILL
        LD      A, (XO_MODE_BPP)        ; without the blitter a whole page
        OR      A                       ; still goes a word at a time
        RET     Z
        CALL    XC_SYNC
        LD      A, (XC_CBYTE)
        LD      D, A
        LD      E, A
        JP      XO_CLEAR

; void xo_hline(int x0, int x1, int y, int color)
_xo_hline:
        POP     HL
        POP     BC                      ; color
        LD      A, C
        CALL    XC_COLBYTE
        LD      (XC_CBYTE), A
        POP     DE
        LD      (XC_Y), DE
        POP     DE                      ; x1
        EX      (SP), HL                ; x0
XC_HRUN:                                ; HL and DE, the two ends, any order
        PUSH    HL
        OR      A
        SBC     HL, DE
        POP     HL
        JP      M, XCH_ORDER
        EX      DE, HL
XCH_ORDER:                              ; HL = left, DE = right
        LD      (XC_X), HL
        EX      DE, HL
        OR      A
        SBC     HL, DE
        INC     HL
        LD      (XC_W), HL
        LD      HL, 1
        LD      (XC_H), HL
        JR      XC_FILL

; void xo_rect(int x, int y, int w, int h, int color)
_xo_rect:
        POP     HL
        POP     BC                      ; color
        LD      A, C
        CALL    XC_COLBYTE
        LD      (XC_CBYTE), A
        POP     DE
        LD      (XC_H), DE
        POP     DE
        LD      (XC_W), DE
        POP     DE
        LD      (XC_Y), DE
        EX      (SP), HL
        LD      (XC_X), HL

; XC_FILL - fill XC_X, XC_Y, XC_W, XC_H with XC_CBYTE, clipped.
;
; One blit whatever the size. All ten blit registers are written every time,
; so nothing is assumed about what the console left in them. They sit at
; consecutive addresses, so they go out as one block from RAM.
XC_FILL:
        LD      HL, (XC_X)
        LD      DE, (XC_W)
        LD      BC, (XO_MODE_W)
        CALL    XC_CLIP1
        RET     C
        LD      (XC_X), HL
        LD      (XC_W), DE
        LD      HL, (XC_Y)
        LD      DE, (XC_H)
        LD      BC, (XO_MODE_H)
        CALL    XC_CLIP1
        RET     C
        LD      (XC_Y), HL
        LD      (XC_H), DE
        LD      A, (_xo_blitter)
        OR      A
        JP      Z, XC_SLOWFILL

        DEC     DE                      ; lines minus 1
        LD      A, D
        LD      (XC_BLK + 16), A
        LD      A, E
        LD      (XC_BLK + 17), A
        LD      A, (XC_CBYTE)           ; the constant source
        LD      (XC_BLK + 8), A
        LD      (XC_BLK + 9), A
        CALL    XO_ROW_ADDR             ; HL = the first row's first word
        PUSH    HL

        LD      HL, (XC_X)              ; in nibbles: 8bpp pixels are two
        LD      DE, (XC_W)
        LD      A, (XO_MODE_BPP)
        CP      8
        JR      NZ, XCF_NIB
        ADD     HL, HL
        EX      DE, HL
        ADD     HL, HL
        EX      DE, HL
XCF_NIB:
        EX      DE, HL
        ADD     HL, DE
        DEC     HL                      ; DE = first nibble, HL = last

        LD      A, E                    ; which nibbles of the first word
        AND     3
        LD      C, A
        LD      B, 0
        PUSH    HL
        LD      HL, XC_FMASK
        ADD     HL, BC
        LD      A, (HL)
        POP     HL
        LD      B, A
        LD      A, L                    ; and of the last
        AND     3
        PUSH    HL
        LD      HL, XC_LMASK
        ADD     A, L
        LD      L, A
        JR      NC, XCF_NC
        INC     H
XCF_NC:
        LD      A, (HL)
        POP     HL
        OR      B
        LD      (XC_BLK + 14), A

        SRL     D                       ; now both in words
        RR      E
        SRL     D
        RR      E
        SRL     H
        RR      L
        SRL     H
        RR      L
        OR      A
        SBC     HL, DE                  ; words a line, minus 1
        LD      A, H
        LD      (XC_BLK + 18), A
        LD      A, L
        LD      (XC_BLK + 19), A
        LD      B, H
        LD      C, L
        LD      HL, (XO_MODE_LLEN)      ; the step from the end of one line
        SCF                             ; to the start of the next
        SBC     HL, BC
        LD      A, H
        LD      (XC_BLK + 10), A
        LD      A, L
        LD      (XC_BLK + 11), A
        POP     HL
        ADD     HL, DE                  ; the first word written
        LD      A, H
        LD      (XC_BLK + 12), A
        LD      A, L
        LD      (XC_BLK + 13), A

        CALL    XO_BLIT_READY
        PUSH    IX
        LD      IX, XC_BLK
        LD      HL, XR_BLIT_CTRL
        LD      BC, 10
        CALL    XO_XR_BLOCK             ; the last word starts it
        POP     IX
        LD      A, 1
        LD      (XC_BUSY), A
        RET

; For a card built without a blitter.
XC_SLOWFILL:
        LD      DE, (XC_Y)
XCS_ROW:
        LD      HL, (XC_X)
        LD      BC, (XC_W)
XCS_PIX:
        PUSH    BC
        PUSH    DE
        PUSH    HL
        CALL    XC_PLOT
        POP     HL
        POP     DE
        POP     BC
        INC     HL
        DEC     BC
        LD      A, B
        OR      C
        JR      NZ, XCS_PIX
        INC     DE
        LD      HL, (XC_H)
        DEC     HL
        LD      (XC_H), HL
        LD      A, H
        OR      L
        JR      NZ, XCS_ROW
        RET

; Nibble masks for the two ends, already in their halves of BLIT_SHIFT's
; high byte. When a run lies inside one word the card ANDs the two.
XC_FMASK:       DEFB    0F0h, 070h, 030h, 010h
XC_LMASK:       DEFB    008h, 00Ch, 00Eh, 00Fh

; The ten blit registers, high byte first, in address order.
XC_BLK:
        DEFW    0100h                   ; CTRL: the source is a constant
        DEFW    0                       ; ANDC
        DEFW    0                       ; XOR
        DEFW    0                       ; MOD_S
        DEFW    0                       ; SRC_S, the color
        DEFW    0                       ; MOD_D
        DEFW    0                       ; DST_D
        DEFW    0                       ; SHIFT, the two masks
        DEFW    0                       ; LINES
        DEFW    0                       ; WORDS

; void xo_line(int x0, int y0, int x1, int y1, int color)
;
; Bresenham. XC_DY is kept negative, the form the error term wants. A level
; line is a run, which the card fills by itself.
_xo_line:
        POP     HL
        POP     BC                      ; color
        LD      A, C
        CALL    XC_COLBYTE
        LD      (XC_CBYTE), A
        POP     DE
        LD      (XC_Y1), DE
        POP     DE
        LD      (XC_X1), DE
        POP     DE
        LD      (XC_Y), DE
        EX      (SP), HL
        LD      (XC_X), HL

        LD      DE, (XC_Y1)
        LD      HL, (XC_Y)
        OR      A
        SBC     HL, DE                  ; y0 - y1
        JR      NZ, XCL_SLOPE
        LD      HL, (XC_X)
        LD      DE, (XC_X1)
        JP      XC_HRUN
XCL_SLOPE:
        LD      BC, 1                   ; HL = -(y1 - y0), right if y1 > y0
        JP      M, XCL_YSET
        LD      BC, -1
        EX      DE, HL
        LD      HL, 0
        OR      A
        SBC     HL, DE
XCL_YSET:
        LD      (XC_DY), HL
        LD      (XC_SY), BC

        LD      HL, (XC_X1)
        LD      DE, (XC_X)
        LD      BC, 1
        OR      A
        SBC     HL, DE
        JP      P, XCL_XSET
        LD      BC, -1
        EX      DE, HL
        LD      HL, 0
        OR      A
        SBC     HL, DE
XCL_XSET:
        LD      (XC_DX), HL
        LD      (XC_SX), BC
        LD      DE, (XC_DY)
        ADD     HL, DE
        LD      (XC_ERR), HL

XCL_LOOP:
        LD      HL, (XC_X)
        LD      DE, (XC_Y)
        CALL    XC_PLOT

        LD      HL, (XC_X)              ; at the far end?
        LD      DE, (XC_X1)
        OR      A
        SBC     HL, DE
        JR      NZ, XCL_GO
        LD      HL, (XC_Y)
        LD      DE, (XC_Y1)
        OR      A
        SBC     HL, DE
        RET     Z
XCL_GO:
        LD      HL, (XC_ERR)
        LD      B, H
        LD      C, L                    ; BC = err, built up for next time
        ADD     HL, HL                  ; HL = 2 * err
        PUSH    HL
        LD      DE, (XC_DY)             ; 2 * err >= dy: step in x
        OR      A
        SBC     HL, DE
        JP      M, XCL_NOX
        LD      H, B
        LD      L, C
        ADD     HL, DE
        LD      B, H
        LD      C, L
        LD      HL, (XC_X)
        LD      DE, (XC_SX)
        ADD     HL, DE
        LD      (XC_X), HL
XCL_NOX:
        POP     DE
        LD      HL, (XC_DX)             ; 2 * err <= dx: step in y
        OR      A
        SBC     HL, DE
        JP      M, XCL_NOY
        LD      HL, (XC_DX)
        ADD     HL, BC
        LD      B, H
        LD      C, L
        LD      HL, (XC_Y)
        LD      DE, (XC_SY)
        ADD     HL, DE
        LD      (XC_Y), HL
XCL_NOY:
        LD      (XC_ERR), BC
        JR      XCL_LOOP

; void xo_row(int y, const unsigned char *buf)
_xo_row:
        POP     DE
        POP     BC                      ; buf
        POP     HL                      ; y
        PUSH    DE
        LD      DE, (XO_MODE_H)
        PUSH    HL
        OR      A
        SBC     HL, DE
        POP     DE                      ; DE = y
        RET     NC                      ; off screen, or no mode set
        CALL    XC_SYNC
        LD      H, B
        LD      L, C
        JP      XO_ROW_BLIT

; void xo_palette(int first, int count, const unsigned int *colors)
; A C int is low byte first and the card's block call wants high first, so
; the entries go one at a time.
_xo_palette:
        POP     HL
        POP     DE                      ; colors
        POP     BC                      ; count
        EX      (SP), HL                ; first
        LD      A, H
        OR      A
        RET     NZ                      ; no such entry
        LD      A, B
        OR      A
        JP      M, XCQ_RET
        LD      A, 1
        LD      (XC_PALSET), A
        LD      H, XR_COLOR_A_ADDR >> 8
XCQ_NEXT:
        LD      A, B
        OR      C
        RET     Z
        PUSH    DE
        EX      DE, HL
        LD      A, (HL)
        INC     HL
        LD      H, (HL)
        LD      L, A
        EX      DE, HL
        CALL    XO_XR_WR                ; keeps BC and HL
        POP     DE
        INC     DE
        INC     DE
        DEC     BC
        INC     L
        JR      NZ, XCQ_NEXT            ; stop after entry 255
XCQ_RET:
        RET

; --- animation --------------------------------------------------------------

_xo_flip:
        LD      A, (XO_MODE_BPP)
        OR      A
        RET     Z
        CALL    XC_SYNC                 ; finish the page before showing it
        CALL    XO_FLIP
        JP      XC_PIXON

        DEFC    _xo_vblank = XO_WAIT_VBLANK

; --- text -------------------------------------------------------------------

; void xo_text_at(int row, int col)
_xo_text_at:
        POP     HL
        POP     DE
        LD      (XC_COL), DE
        EX      (SP), HL
        LD      (XC_ROW), HL
        RET

; void xo_text(const char *s) - the address is set afresh every time, so
; text and drawing can be mixed freely.
_xo_text:
        LD      A, (HL)
        OR      A
        RET     Z
        PUSH    HL
        LD      HL, (XC_ROW)            ; unsigned, so negatives go too
        LD      DE, (XO_TEXT_ROWS)
        OR      A
        SBC     HL, DE
        JR      NC, XCT_NONE
        LD      HL, (XC_COL)
        LD      DE, (XO_TEXT_COLS)
        OR      A
        SBC     HL, DE
        JR      NC, XCT_NONE
        CALL    XC_SYNC
        LD      A, (XC_ROW)
        LD      D, A
        LD      A, (XC_COL)
        LD      E, A
        CALL    XO_TEXT_AT
        LD      HL, (XO_TEXT_COLS)      ; B = columns left, 1 to 106
        LD      A, (XC_COL)
        LD      C, A
        LD      A, L
        SUB     C
        LD      B, A
        LD      A, (XO_TEXT_ATTR)
        LD      D, A
        POP     HL
XCT_NEXT:
        LD      A, (HL)
        OR      A
        JR      Z, XCT_DONE
        INC     HL
        LD      E, A
        CALL    XO_VRAM_WR              ; keeps BC, DE, HL
        INC     C
        DJNZ    XCT_NEXT
XCT_DONE:
        LD      A, C
        LD      (XC_COL), A             ; the next string carries on from here
        RET
XCT_NONE:
        POP     HL
        RET

; void xo_text_color(int fg, int bg)
_xo_text_color:
        POP     HL
        POP     DE                      ; bg
        EX      (SP), HL                ; fg
        LD      A, E
        RLCA
        RLCA
        RLCA
        RLCA
        AND     0F0h
        LD      E, A
        LD      A, L
        AND     00Fh
        OR      E
        JP      XO_TEXT_COLOUR

_xo_text_clear:
        LD      HL, (XO_TEXT_COLS)      ; no text layer yet, nothing to clear
        LD      A, H
        OR      L
        RET     Z
        CALL    XC_SYNC
        JP      XO_TEXT_CLS

_xo_text_on:
        CALL    XC_SYNC
        LD      HL, 0
        JP      XO_TEXT_ON

; int xo_text_setup(unsigned int addr, unsigned int ctrl) __smallc __z88dk_callee
;
; The text overlay, but put where the caller wants it and in whichever font
; the card holds. addr is the VRAM word address for the tilemap, or 0 for
; the usual one. ctrl is a PB_TILE_CTRL value, or 0 to keep the 8x16 font
; XO_TEXT_ON sets up. Returns 0.
;
; Why this exists: 80 by 30 of the 8x16 font is all xo_text_on can give,
; because it fixes both the address and the font. An 8x8 font doubles the
; rows, and a tilemap that big will not fit where the default one sits
; without running over the fonts the card keeps at the top of its memory.
; Without this a caller has to drive playfield B itself and give up
; xo_text_at and xo_text, which is a lot of code to repeat.
;
; XO_TEXT_ON always records 30 rows, that being what an 8x16 font gives on
; a 480 line screen. A shorter font gives more, so the count is worked out
; again from the height in ctrl and xo_text_at will then reach them.
_xo_text_setup:
        POP     HL
        POP     DE                      ; ctrl
        EX      (SP), HL                ; addr
        PUSH    DE
        CALL    XC_SYNC
        CALL    XO_TEXT_ON              ; HL = addr, 0 means the default
        POP     DE
        LD      A, D
        OR      E
        JR      Z, XTS_DONE             ; no font asked for: leave it 8x16
        PUSH    DE
        LD      HL, XR_PB_TILE_CTRL
        CALL    XO_XR_WR
        POP     DE
        LD      A, E
        AND     00Fh                    ; the font's height, less one
        INC     A
        LD      B, A
        LD      HL, 0                   ; rows = 480 / height
        LD      DE, 480
XTS_DIV:
        LD      A, E
        SUB     B
        LD      C, A
        LD      A, D
        SBC     A, 0
        JR      C, XTS_SET              ; the next one would go below zero
        LD      D, A
        LD      E, C
        INC     HL
        JR      XTS_DIV
XTS_SET:
        LD      (XO_TEXT_ROWS), HL
        CALL    XO_TEXT_CLS             ; XO_TEXT_ON only blanked 30 rows
XTS_DONE:
        LD      HL, 0
        RET

        DEFC    _xo_text_off = XO_TEXT_OFF

; --- the rest ---------------------------------------------------------------

        DEFC    _xo_timer = XO_TIMER    ; already answers in HL

; void xo_vram_write(unsigned int addr, unsigned int value)
_xo_vram_write:
        POP     HL
        POP     DE                      ; value
        EX      (SP), HL                ; addr
        CALL    XC_SYNC
        PUSH    DE
        LD      DE, 1
        CALL    XO_VRAM_SETW
        POP     DE
        JP      XO_VRAM_WR

; unsigned int xo_vram_read(unsigned int addr)
_xo_vram_read:
        CALL    XC_SYNC
        LD      DE, 1
        CALL    XO_VRAM_SETR
        CALL    XC_MEMWAIT
        CALL    XO_VRAM_RD
        EX      DE, HL
        RET

; void xo_xr_write(unsigned int addr, unsigned int value)
_xo_xr_write:
        POP     HL
        POP     DE
        EX      (SP), HL
        JP      XO_XR_WR

; unsigned int xo_xr_read(unsigned int addr)
; Not XO_XR_RD, which reads straight after setting the address. That is fine
; for registers, but the display shares the color memory, and on the real
; card such a read could return the word before instead.
_xo_xr_read:
        EX      DE, HL
        LD      A, XM_RD_XADDR
        CALL    XO_REG_WR
        CALL    XC_MEMWAIT
        LD      A, XM_XDATA
        CALL    XO_REG_RD
        EX      DE, HL
        RET

; unsigned int xo_reg_read(int reg)
;
; One of the card's sixteen main registers, 0 to 15. XO_REG_RD reads the
; two bytes with interrupts held off, because the pair must not be split.
;
; XO_MODE_SET reads XM_FEATURE (15) itself and caches the width it derives
; in XO_MODE_W, which is what xo_width returns. That is a snapshot taken at
; mode set. Switch bitstream afterwards and the cached width is stale. This
; is how a caller reads XM_FEATURE live and notices.
_xo_reg_read:
        LD      A, L
        AND     00Fh                    ; sixteen of them; ignore the rest
        CALL    XO_REG_RD
        EX      DE, HL
        RET

; Wait until the card has fetched the word just asked for.
XC_MEMWAIT:
        CALL    XO_STATUS
        AND     SYS_MEM_WAIT
        JR      NZ, XC_MEMWAIT
        RET

        SECTION bss_user
_xo_blitter:    DEFS    1
XC_ACTIVE:      DEFS    1               ; between xo_init and xo_exit
XC_BUSY:        DEFS    1               ; a fill may still be drawing
XC_PALSET:      DEFS    1               ; xo_palette was used
XC_CBYTE:       DEFS    1               ; the color as a fill byte
XC_X:           DEFS    2               ; what is being drawn
XC_Y:           DEFS    2
XC_W:           DEFS    2
XC_H:           DEFS    2
XC_X1:          DEFS    2
XC_Y1:          DEFS    2
XC_DX:          DEFS    2
XC_DY:          DEFS    2
XC_SX:          DEFS    2
XC_SY:          DEFS    2
XC_ERR:         DEFS    2
XC_ROW:         DEFS    2               ; where the next text goes
XC_COL:         DEFS    2
XC_SAVE:        DEFS    XC_NREGS * 2

        SECTION code_user
        INCLUDE "xosera.z80"
        INCLUDE "xopal_default.inc"

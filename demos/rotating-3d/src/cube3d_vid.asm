; cube3d_vid.asm - the video side of the rotating 3D demo.
;
; One call a frame. The arithmetic is the thing being compared, so everything
; that is NOT arithmetic lives here in assembly: clearing, line drawing and
; the buffer flip. If the drawing were per-pixel calls out of C, the call
; overhead would be most of the frame and the comparison would measure the
; compiler instead of the card.
;
; The frame order matters and two of the steps are not obvious:
;
;   XO_BLIT_WAIT after the clear, not XO_BLIT_READY. READY only means the
;   queue will take another job; the blitter may still be writing this one.
;   Drawing into a buffer the blitter is still clearing loses whatever it
;   has not reached yet.
;
;   XO_PIXEL_ON again after every flip. The card's pixel addressing holds
;   one base address. After a flip that base points at the buffer now on
;   screen, so every pixel would land in the picture being displayed.

        SECTION code_user
        PUBLIC  _vidinit
        PUBLIC  _vidtitle
        PUBLIC  _vidframe
        PUBLIC  _vidend
        PUBLIC  _vidstat
        PUBLIC  _vidtri
        PUBLIC  _vidbegin
        PUBLIC  _vidshow
        PUBLIC  _xtimer
        PUBLIC  _chkesc
        PUBLIC  _pch
        PUBLIC  _waitkey

BDOS    EQU     0005h

SCRW    EQU     320
SCRH    EQU     240

; ============================================================================
; vidtitle(s) - what the overlay's top line says. Call it BEFORE vidinit,
; which is where the line is written.
;
; Entry (fastcall, HL): a zero-terminated string.
;
; It is a call rather than a string in here because the shape being drawn
; belongs to the program, not to this module: both the cube and the solid
; use the same drawing code, and the module once said "cube" for both.
; ============================================================================
_vidtitle:
        LD      (TITLE_P), HL
        RET

; ============================================================================
; vidinit() - 320x240 4bpp, two buffers, a palette and the overlay.
; Returns 0 if the card answered, 1 if not.
; ============================================================================
_vidinit:
        CALL    XO_INIT
        JP      C, VI_NONE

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

        LD      A, XO_MODE_4BPP2
        CALL    XO_MODE_SET
        JP      C, VI_NONE
        LD      HL, XR_COLOR_A_ADDR
        LD      IX, PAL_SRC
        LD      BC, 16                  ; 4bpp: sixteen entries is the lot
        CALL    XO_XR_BLOCK
        JP      C, VI_NONE

        ; both buffers cleared, so the first flip does not show rubbish
        LD      A, 0
        CALL    XO_DRAW_TO
        LD      DE, 0
        CALL    XO_CLEAR
        LD      A, 1
        CALL    XO_DRAW_TO
        LD      DE, 0
        CALL    XO_CLEAR
        JP      C, VI_NONE
        LD      A, 0
        CALL    XO_MODE_SHOW            ; show 0, draw into 1
        LD      A, 1
        CALL    XO_DRAW_TO
        CALL    XO_PIXEL_ON
        JP      C, VI_NONE

        LD      HL, 0
        CALL    XO_TEXT_ON
        JP      C, VI_NONE
        LD      A, 00Fh
        CALL    XO_TEXT_COLOUR
        LD      D, 0
        LD      E, 1
        CALL    XO_TEXT_AT
        LD      HL, (TITLE_P)
        CALL    XO_TEXT_STR
        LD      HL, 0
        RET
VI_NONE:
        LD      HL, 1
        RET

; ============================================================================
; vidframe(verts) - clear the back buffer, draw the edges, show it.
;
; Entry (fastcall, HL): a table of 8 vertices, each two 16-bit screen
; coordinates, x then y, low byte first as the compiler stores them.
; Coordinates outside the screen are dropped a pixel at a time rather than
; the line being clipped properly: a cube that fits needs no clipper, and a
; pixel test is cheaper than one on every line. What it must never do is
; write outside the buffer, because the card turns x and y into an address
; without checking and a negative x would land in the other buffer.
; ============================================================================
_vidframe:
        LD      (VERTS), HL

        CALL    XO_BLIT_READY           ; the queue will take the clear
        XOR     A                       ; colour 0
        CALL    XO_BLIT_FILL
        JR      NC, VF_CLEARED
        ; no blitter: fall back to clearing from the Z180, which is slower
        ; but keeps the demo working on a card built without one
        LD      DE, 0
        CALL    XO_CLEAR
        JR      VF_DRAW
VF_CLEARED:
        CALL    XO_BLIT_WAIT            ; the CARD, not the queue: see above
VF_DRAW:
        CALL    XO_PIXEL_ON             ; the base moved at the last flip

        LD      IX, EDGES
        LD      B, 12                   ; a cube has twelve
VF_EDGE:
        PUSH    BC
        LD      L, (IX+0)               ; first vertex number
        CALL    VERT_XY
        LD      (LX0), HL
        LD      (LY0), DE
        LD      L, (IX+1)
        CALL    VERT_XY
        LD      (LX1), HL
        LD      (LY1), DE
        LD      A, (IX+2)               ; the colour for this edge
        LD      (LCOL), A
        CALL    DRAWLINE
        LD      BC, 3
        ADD     IX, BC
        POP     BC
        DJNZ    VF_EDGE

        CALL    XO_FLIP
        RET

; VERT_XY - vertex number in L, out as HL = x, DE = y.
VERT_XY:
        LD      H, 0
        ADD     HL, HL                  ; four bytes a vertex
        ADD     HL, HL
        LD      DE, (VERTS)
        ADD     HL, DE
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        INC     HL
        PUSH    DE                      ; x
        LD      E, (HL)
        INC     HL
        LD      D, (HL)                 ; y in DE
        POP     HL                      ; x in HL
        RET

; ============================================================================
; DRAWLINE - Bresenham from (LX0,LY0) to (LX1,LY1) in colour LCOL.
;
; All 16-bit and signed, because a projected vertex can be off screen and the
; arithmetic has to stay right while the plotting is skipped.
; ============================================================================
DRAWLINE:
        ; dx = |x1 - x0|, sx = the direction
        LD      HL, (LX1)
        LD      DE, (LX0)
        OR      A
        SBC     HL, DE
        LD      A, 1
        BIT     7, H
        JR      Z, DL_XPOS
        LD      A, -1
        CALL    NEGHL
DL_XPOS:
        LD      (SX), A
        LD      (DX), HL

        ; dy is kept NEGATIVE, which is the form the error term wants
        LD      HL, (LY1)
        LD      DE, (LY0)
        OR      A
        SBC     HL, DE
        LD      A, 1
        BIT     7, H
        JR      NZ, DL_YNEG
        CALL    NEGHL                   ; positive difference: negate it
        JR      DL_YSET
DL_YNEG:
        LD      A, -1                   ; already negative: keep it
DL_YSET:
        LD      (SY), A
        LD      (DY), HL

        LD      HL, (DX)                ; err = dx + dy, dy being negative
        LD      DE, (DY)
        ADD     HL, DE
        LD      (ERR), HL

        LD      HL, (LX0)
        LD      (CX), HL
        LD      HL, (LY0)
        LD      (CY), HL

DL_LOOP:
        CALL    PLOT_CLIPPED

        LD      HL, (CX)                ; at the far end yet?
        LD      DE, (LX1)
        OR      A
        SBC     HL, DE
        JR      NZ, DL_GO
        LD      HL, (CY)
        LD      DE, (LY1)
        OR      A
        SBC     HL, DE
        RET     Z
DL_GO:
        LD      HL, (ERR)
        ADD     HL, HL                  ; e2 = 2 * err
        LD      (E2), HL

        ; if e2 >= dy then step in x
        LD      DE, (DY)
        OR      A
        SBC     HL, DE
        JP      M, DL_NOX
        LD      HL, (ERR)
        LD      DE, (DY)
        ADD     HL, DE
        LD      (ERR), HL
        LD      A, (SX)
        CALL    SIGNDE
        LD      HL, (CX)
        ADD     HL, DE
        LD      (CX), HL
DL_NOX:
        ; if e2 <= dx then step in y
        LD      HL, (DX)
        LD      DE, (E2)
        OR      A
        SBC     HL, DE                  ; dx - e2
        JP      M, DL_LOOP
        LD      HL, (ERR)
        LD      DE, (DX)
        ADD     HL, DE
        LD      (ERR), HL
        LD      A, (SY)
        CALL    SIGNDE
        LD      HL, (CY)
        ADD     HL, DE
        LD      (CY), HL
        JP      DL_LOOP

; NEGHL - HL = -HL.
NEGHL:
        PUSH    AF
        EX      DE, HL
        LD      HL, 0
        OR      A
        SBC     HL, DE
        POP     AF
        RET

; SIGNDE - A holds 1 or -1 as a byte; DE becomes it as a 16-bit value.
SIGNDE:
        LD      E, A
        LD      D, 0
        BIT     7, E
        RET     Z
        LD      D, 0FFh
        RET

; PLOT_CLIPPED - plot (CX,CY) if it is on screen, otherwise do nothing.
PLOT_CLIPPED:
        LD      HL, (CX)
        BIT     7, H
        RET     NZ                      ; x < 0
        LD      DE, SCRW
        OR      A
        SBC     HL, DE
        RET     NC                      ; x >= 320
        LD      HL, (CY)
        BIT     7, H
        RET     NZ
        LD      DE, SCRH
        OR      A
        SBC     HL, DE
        RET     NC
        LD      HL, (CX)
        LD      DE, (CY)
        LD      A, (LCOL)
        JP      XO_PIXEL

; ============================================================================
; vidbegin() - start a frame: clear the back buffer and be ready to draw.
; vidshow()  - finish it: show what was drawn and move to the other buffer.
;
; Split out of vidframe so a caller that draws its own faces can use them.
; ============================================================================
_vidbegin:
        CALL    XO_BLIT_READY
        XOR     A
        CALL    XO_BLIT_FILL
        JR      NC, VB_OK
        LD      DE, 0                   ; no blitter: clear from the Z180
        CALL    XO_CLEAR
        JR      VB_PIX
VB_OK:
        CALL    XO_BLIT_WAIT            ; the card, not the queue
VB_PIX:
        CALL    XO_PIXEL_ON             ; the base moved at the last flip
        CALL    XO_SPAN_SETUP           ; the blit registers a run does not
        LD      A, 1                    ; change; see XO_SPAN in the library
        JR      NC, VB_BLIT
        XOR     A                       ; no blitter: runs go a pixel at a
VB_BLIT:                                ; time, which is slow but draws
        LD      (HASBLIT), A
        RET

_vidshow:
        JP      XO_FLIP

; ============================================================================
; vidtri(p) - fill a triangle with horizontal spans.
;
; Entry (fastcall, HL): seven 16-bit values, x0 y0 x1 y1 x2 y2 colour.
; Exit: nothing. Rows off the top or bottom are not drawn; left and right are
;       clamped, because a span whose ends are outside the row would wrap
;       into the next one.
;
; One span a scanline, each one a single blit, which is what makes a filled
; solid affordable at all: see XO_SPAN in the Xosera library.
;
; Each edge is walked without dividing. Per scanline the run along x is added
; to an accumulator and whole steps are taken out of it one at a time, so the
; total work over an edge is the length of that edge rather than a divide per
; scanline. There is no divide instruction on a Z180 and the library has no
; routine for one.
;
; A solid of 80 faces draws something like 700 rows a frame, so the row loop
; is where the time is and four questions it used to ask on every row are
; settled before it starts instead:
;
;   Is this row on screen? The first and last rows are clamped here and the
;   edges walked down to the first visible one, so every row the loop sees
;   is on screen.
;
;   Has it reached the middle vertex? The triangle is drawn as two halves
;   with a row count each, so no row has to look for the vertex.
;
;   Does this row need clipping sideways, and is there a blitter? Both are
;   the same for the whole triangle, so the loop's one CALL has its address
;   written here: the run itself, the run through the clipper, or a pixel at
;   a time for a card built without a blitter.
;
;   What are the edge constants? The run along x, the drop along y and the
;   direction are written into the loop's own LD instructions, which turns
;   three memory reads a row into three immediate loads.
; ============================================================================
_vidtri:
        LD      DE, TRI_P               ; copy the seven values in
        LD      BC, 14
        LDIR

        ; sort the three points so y0 <= y1 <= y2
        LD      HL, (TRI_Y0)
        LD      DE, (TRI_Y1)
        OR      A
        SBC     HL, DE
        JP      M, TS_01
        JR      Z, TS_01
        LD      HL, TRI_X0
        LD      DE, TRI_X1
        CALL    SWAPPT
TS_01:
        LD      HL, (TRI_Y1)
        LD      DE, (TRI_Y2)
        OR      A
        SBC     HL, DE
        JP      M, TS_12
        JR      Z, TS_12
        LD      HL, TRI_X1
        LD      DE, TRI_X2
        CALL    SWAPPT
        LD      HL, (TRI_Y0)            ; that may have broken the first pair
        LD      DE, (TRI_Y1)
        OR      A
        SBC     HL, DE
        JP      M, TS_12
        JR      Z, TS_12
        LD      HL, TRI_X0
        LD      DE, TRI_X1
        CALL    SWAPPT
TS_12:
        ; nothing to draw if it has no height
        LD      HL, (TRI_Y2)
        LD      DE, (TRI_Y0)
        OR      A
        SBC     HL, DE
        RET     Z

        ; The first and last rows that are actually on screen.
        LD      HL, (TRI_Y0)
        BIT     7, H
        JR      Z, TRI_F0               ; y0 is already on screen
        LD      HL, 0
TRI_F0:
        LD      (TRI_FIRST), HL
        LD      HL, (TRI_Y2)
        LD      DE, SCRH - 1
        OR      A
        SBC     HL, DE
        LD      HL, SCRH - 1
        JP      P, TRI_L0               ; y2 is at or past the bottom row
        LD      HL, (TRI_Y2)
TRI_L0:
        LD      (TRI_LAST), HL
        LD      DE, (TRI_FIRST)         ; nothing on screen at all?
        OR      A
        SBC     HL, DE
        RET     M

        ; The row length, into the loop's own instruction. Done here rather
        ; than once at startup because the tests and the bench set the mode
        ; themselves and never call vidbegin.
        LD      HL, (XO_MODE_LLEN)
        LD      (TRR_LEN + 1), HL

        ; Where the loop's one call goes.
        LD      HL, TRI_PSPAN
        LD      A, (HASBLIT)
        OR      A
        JR      Z, TRI_CSET             ; no blitter: a pixel at a time
        LD      HL, TRI_CSPAN
        LD      IX, TRI_X0              ; any x off either side? then every
        CALL    TRI_XCHK                ; row of it goes through the clipper
        JR      C, TRI_CSET
        LD      IX, TRI_X1
        CALL    TRI_XCHK
        JR      C, TRI_CSET
        LD      IX, TRI_X2
        CALL    TRI_XCHK
        JR      C, TRI_CSET
        LD      HL, XO_SPAN_D           ; wholly on screen: straight to the run
TRI_CSET:
        LD      (TRR_CALL + 1), HL

        LD      A, (HASBLIT)            ; the colour once a face, not once a
        OR      A                       ; row: see XO_SPAN in the library
        JR      Z, TRI_NOCOL
        LD      A, (TRI_COL)
        CALL    XO_SPAN_COLOUR
TRI_NOCOL:

        ; edge A is the long one, y0 to y2, and runs the whole height
        LD      HL, TRI_X0
        LD      DE, TRI_X2
        CALL    EDGE_SET_A
        ; edge B is y0 to y1 for the top half, then y1 to y2 for the bottom
        LD      HL, TRI_X0
        LD      DE, TRI_X1
        CALL    EDGE_SET_B

        ; --- the top half, rows y0 to y1 - 1 --------------------------------
        ;
        ; Walk down to the first visible row without drawing, as far as the
        ; middle vertex. Past that the bottom half's edge takes over, so the
        ; walking has to stop and be picked up again below.
        LD      HL, (TRI_FIRST)
        LD      DE, (TRI_Y0)
        OR      A
        SBC     HL, DE                  ; rows above the screen, never negative
        LD      (TRI_T), HL
        LD      HL, (TRI_Y1)            ; the top half's height
        LD      DE, (TRI_Y0)
        OR      A
        SBC     HL, DE
        LD      DE, (TRI_T)
        OR      A
        SBC     HL, DE
        JP      M, TRI_SK1              ; the half is shorter than the walk:
        LD      HL, (TRI_T)             ; walk all of it and finish below
        JR      TRI_SK2
TRI_SK1:
        ADD     HL, DE                  ; put the height back
TRI_SK2:
        PUSH    HL                      ; HL = rows to walk past
        CALL    TRI_SKIPN
        POP     DE
        LD      HL, (TRI_Y0)            ; the row the walkers are on now
        ADD     HL, DE
        LD      (TRI_CUR), HL

        CALL    TRI_SETBASE             ; the first row drawn is TRI_FIRST

        LD      HL, (TRI_CUR)           ; still above the middle vertex?
        LD      DE, (TRI_Y1)
        OR      A
        SBC     HL, DE
        JP      P, TRI_BOT

        LD      HL, (TRI_Y1)            ; the last row of the top half, or
        LD      DE, 1                   ; the bottom of the screen, whichever
        OR      A                       ; comes first
        SBC     HL, DE
        LD      DE, (TRI_LAST)
        OR      A
        SBC     HL, DE
        JP      M, TRI_T1
        LD      HL, (TRI_LAST)
        JR      TRI_T2
TRI_T1:
        ADD     HL, DE                  ; put TRI_LAST back
TRI_T2:
        LD      DE, (TRI_CUR)           ; the row count for the top half
        OR      A
        SBC     HL, DE
        INC     HL
        LD      A, L
        PUSH    HL
        CALL    TRI_RUN
        POP     DE
        LD      HL, (TRI_CUR)
        ADD     HL, DE
        LD      (TRI_CUR), HL           ; the row the walkers are on now
        LD      DE, (TRI_Y1)            ; the screen ended inside the top half
        OR      A
        SBC     HL, DE
        RET     M

TRI_BOT:
        ; --- the bottom half, rows y1 to y2 ---------------------------------
        LD      HL, TRI_X1
        LD      DE, TRI_X2
        CALL    EDGE_SET_B

        LD      HL, (TRI_FIRST)         ; more rows above the screen, if the
        LD      DE, (TRI_CUR)           ; whole top half was above it
        OR      A
        SBC     HL, DE
        JP      M, TRI_B1
        JR      Z, TRI_B1
        PUSH    HL
        CALL    TRI_SKIPN
        POP     DE
        LD      HL, (TRI_CUR)
        ADD     HL, DE
        LD      (TRI_CUR), HL
        CALL    TRI_SETBASE
TRI_B1:
        LD      HL, (TRI_LAST)          ; the row count for the bottom half
        LD      DE, (TRI_CUR)
        OR      A
        SBC     HL, DE
        RET     M
        INC     HL
        LD      A, L
        JP      TRI_RUN

; TRI_SETBASE - point the loop at the first row it will draw.
TRI_SETBASE:
        LD      HL, (TRI_FIRST)
        LD      (TRI_PY), HL            ; only the pixel-at-a-time path reads
        CALL    XO_ROW_ADDR             ; this; the fast one has no use for
        LD      (TRI_BASE), HL          ; a row number at all
        RET

; TRI_XCHK - CY=1 if the x at IX is off either side of the screen. HL is
; left alone: the caller is carrying the address it is about to choose in it.
TRI_XCHK:
        PUSH    HL
        LD      L, (IX+0)
        LD      H, (IX+1)
        BIT     7, H
        JR      NZ, TXC_OFF
        LD      DE, SCRW
        OR      A
        SBC     HL, DE
        POP     HL
        CCF
        RET
TXC_OFF:
        POP     HL
        SCF
        RET

; TRI_SKIPN - walk HL rows without drawing any of them, for a triangle that
; starts above the top of the screen. Without a divide there is no way to
; place an edge at a row other than walking it there.
TRI_SKIPN:
        LD      A, H
        OR      L
        RET     Z
        LD      (TRI_SKN), HL
        LD      HL, (TRR_CALL + 1)
        LD      (TRI_SKC), HL
        LD      HL, TRI_NULL
        LD      (TRR_CALL + 1), HL
TSK_1:
        LD      HL, (TRI_SKN)
        LD      A, H
        OR      A
        JR      Z, TSK_LAST
        LD      A, 255                  ; the loop counts one byte, so a long
        PUSH    HL                      ; walk goes in lots of 255
        CALL    TRI_RUN
        POP     HL
        LD      DE, 255
        OR      A
        SBC     HL, DE
        LD      (TRI_SKN), HL
        JR      TSK_1
TSK_LAST:
        LD      A, L
        CALL    TRI_RUN
        LD      HL, (TRI_SKC)
        LD      (TRR_CALL + 1), HL
        RET

TRI_NULL:
        RET                             ; where the loop's call goes while it
                                        ; is only walking the edges

; ============================================================================
; TRI_RUN - draw A rows, A = 1 to 255, with the edges as they stand.
;
; This is the hot loop. What it does NOT do is as important as what it does:
; see the notes at the top of vidtri for the four tests that were taken out
; of it. What is left is one run, two edges stepped and a count.
;
; The two 16-bit values the run needs stay in registers from the moment they
; are read to the moment XO_SPAN_D takes them. Writing them to SPAN_L and
; SPAN_R and reading them back cost about 6 us a row on its own.
; ============================================================================
TRI_RUN:
        OR      A
        RET     Z
        LD      (TRI_N), A
TRI_ROW:
        ; --- this row's first word, and the next row's ----------------------
        LD      HL, (TRI_BASE)
TRR_LEN:
        LD      DE, 0                   ; the row length in words, written by
        LD      B, H                    ; vidtri
        LD      C, L
        ADD     HL, DE
        LD      (TRI_BASE), HL

        ; --- the run --------------------------------------------------------
        LD      HL, (EDGE_A)
        LD      DE, (EDGE_B)
        OR      A
        SBC     HL, DE
        ADD     HL, DE                  ; put it back; ADD HL,ss leaves the
        JP      M, TRR_GO               ; sign flag alone, so the comparison
        EX      DE, HL                  ; still stands
TRR_GO:
TRR_CALL:
        CALL    XO_SPAN_D               ; the address here is written by
                                        ; vidtri; see the note there

        ; --- edge A, one row down --------------------------------------------
        LD      HL, (EDGE_AA)
TRA_RUN:
        LD      BC, 0                   ; the run along x, written by
        ADD     HL, BC                  ; EDGE_SET_A
TRA_DRP:
        LD      DE, 0                   ; and the drop along y
        OR      A
        SBC     HL, DE
        JP      M, TRA_DONE
        LD      BC, (EDGE_A)            ; only once a step is really taken
TRA_TAKE:
TRA_STP:
        INC     BC                      ; one byte, written by EDGE_SET_A:
        OR      A                       ; INC BC or DEC BC
        SBC     HL, DE
        JP      P, TRA_TAKE
        LD      (EDGE_A), BC
TRA_DONE:
        ADD     HL, DE                  ; put back the step that went under
        LD      (EDGE_AA), HL

        ; --- edge B, one row down --------------------------------------------
        LD      HL, (EDGE_BA)
TRB_RUN:
        LD      BC, 0
        ADD     HL, BC
TRB_DRP:
        LD      DE, 0
        OR      A
        SBC     HL, DE
        JP      M, TRB_DONE
        LD      BC, (EDGE_B)
TRB_TAKE:
TRB_STP:
        INC     BC
        OR      A
        SBC     HL, DE
        JP      P, TRB_TAKE
        LD      (EDGE_B), BC
TRB_DONE:
        ADD     HL, DE
        LD      (EDGE_BA), HL

        ; --- the next row -----------------------------------------------------
        LD      HL, TRI_N
        DEC     (HL)
        JP      NZ, TRI_ROW
        RET

; ============================================================================
; TRI_CSPAN - a run that may hang off the left or the right, clipped and then
; drawn. Entry and exit as XO_SPAN_D.
;
; Only triangles with a corner off the side come here, and they are the
; minority, so this is written for clarity rather than speed.
; ============================================================================
TRI_CSPAN:
        LD      (TCS_B), BC             ; the row's address, wanted intact
        LD      (SPAN_L), HL
        LD      (SPAN_R), DE
        BIT     7, D                    ; the whole run off the left?
        RET     NZ
        BIT     7, H                    ; a left end left of the screen is
        JR      NZ, TCS_ON              ; certainly not off the right of it,
        LD      DE, SCRW                ; and SBC compares unsigned, so
        OR      A                       ; without this test a negative left
        SBC     HL, DE                  ; end reads as a huge positive one
        RET     NC                      ; and the whole row is thrown away
TCS_ON:
        LD      HL, (SPAN_L)            ; clamp the left end to 0
        BIT     7, H
        JR      Z, TCS_L
        LD      HL, 0
        LD      (SPAN_L), HL
TCS_L:
        LD      HL, (SPAN_R)            ; clamp the right end to 319
        LD      DE, SCRW - 1
        OR      A
        SBC     HL, DE
        JP      M, TCS_R
        JR      Z, TCS_R
        LD      HL, SCRW - 1
        LD      (SPAN_R), HL
TCS_R:
        LD      HL, (SPAN_L)
        LD      DE, (SPAN_R)
        LD      BC, (TCS_B)
        JP      XO_SPAN_D

; ============================================================================
; TRI_PSPAN - one run a pixel at a time, so the demo still draws on a card
; built without a blitter. Entry and exit as XO_SPAN_D, but the row's address
; is no use here, so this keeps its own row number: the fast path has none.
; ============================================================================
TRI_PSPAN:
        LD      (SPAN_L), HL
        LD      (SPAN_R), DE
        BIT     7, H                    ; clamp both ends to the screen
        JR      Z, TPS_L
        LD      HL, 0
        LD      (SPAN_L), HL
TPS_L:
        LD      HL, (SPAN_R)
        LD      DE, SCRW - 1
        OR      A
        SBC     HL, DE
        JP      M, TPS_R
        JR      Z, TPS_R
        LD      HL, SCRW - 1
        LD      (SPAN_R), HL
TPS_R:
        LD      HL, (SPAN_L)
TPS_1:
        LD      DE, (SPAN_R)
        PUSH    HL
        OR      A
        SBC     HL, DE                  ; the far end of the run is part of it
        POP     HL
        JR      Z, TPS_PIX
        JR      NC, TPS_DONE
TPS_PIX:
        PUSH    HL
        LD      DE, (TRI_PY)
        LD      A, (TRI_COL)
        CALL    XO_PIXEL
        POP     HL
        INC     HL
        JR      TPS_1
TPS_DONE:
        LD      HL, (TRI_PY)
        INC     HL
        LD      (TRI_PY), HL
        RET

; ============================================================================
; EDGE_SET - work out the walk from the point at HL to the point at DE. A
; point is x then y, a word each.
;
; The answer goes into ES_X, ES_RUN, ES_DROP and ES_STEP for EDGE_SET_A or
; EDGE_SET_B to put where the row loop will find it. Most of it ends up as
; the immediate operand of an instruction in that loop rather than as a
; variable, which is the whole point: a memory read in the loop costs 16 to
; 18 clocks where an immediate load costs 9.
;
; The accumulator starts at half the drop, not at nothing. Without that, an
; edge is placed by truncating and sits up to a whole pixel further out than
; it should, which shows as a ragged fringe down one side of every face and,
; on a solid, as the background showing through where two faces are supposed
; to meet.
;
; A drop of nothing is stored as a drop of one with no run. Such an edge
; belongs to a half that is at most one row high, and that row is drawn
; before anything is stepped, so what the step does is never seen; it does
; have to finish, and a drop of nothing would take whole steps out of the
; accumulator for ever.
; ============================================================================
EDGE_SET:
        LD      (ES_P0), HL
        LD      (ES_P1), DE

        LD      HL, (ES_P0)             ; x starts at x0
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        LD      (ES_X), DE

        LD      HL, (ES_P1)             ; the run, x1 - x0
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        EX      DE, HL                  ; HL = x1
        LD      DE, (ES_X)              ; DE = x0
        OR      A
        SBC     HL, DE
        LD      A, 003h                 ; INC BC: the edge goes right
        BIT     7, H
        JR      Z, ES_XPOS
        EX      DE, HL                  ; it goes left: keep the magnitude
        LD      HL, 0
        OR      A
        SBC     HL, DE
        LD      A, 00Bh                 ; DEC BC
ES_XPOS:
        LD      (ES_STEP), A
        LD      (ES_RUN), HL

        LD      HL, (ES_P0)             ; the drop, y1 - y0, never negative
        INC     HL                      ; because the points were sorted
        INC     HL
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        LD      (ES_T), DE
        LD      HL, (ES_P1)
        INC     HL
        INC     HL
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        LD      HL, (ES_T)
        EX      DE, HL                  ; HL = y1, DE = y0
        OR      A
        SBC     HL, DE
        LD      A, H
        OR      L
        JR      NZ, ES_DRP
        LD      HL, 0                   ; no drop at all: see the note above
        LD      (ES_RUN), HL
        LD      HL, 1
ES_DRP:
        LD      (ES_DROP_V), HL
        RET

; EDGE_SET_A / EDGE_SET_B - set up one edge where the row loop reads it.
EDGE_SET_A:
        CALL    EDGE_SET
        LD      HL, (ES_X)
        LD      (EDGE_A), HL
        LD      HL, (ES_RUN)
        LD      (TRA_RUN + 1), HL
        LD      A, (ES_STEP)
        LD      (TRA_STP), A
        LD      HL, (ES_DROP_V)
        LD      (TRA_DRP + 1), HL
        SRL     H                       ; the accumulator starts at half the
        RR      L                       ; drop; see the note above
        LD      (EDGE_AA), HL
        RET

EDGE_SET_B:
        CALL    EDGE_SET
        LD      HL, (ES_X)
        LD      (EDGE_B), HL
        LD      HL, (ES_RUN)
        LD      (TRB_RUN + 1), HL
        LD      A, (ES_STEP)
        LD      (TRB_STP), A
        LD      HL, (ES_DROP_V)
        LD      (TRB_DRP + 1), HL
        SRL     H
        RR      L
        LD      (EDGE_BA), HL
        RET

ES_P0:     DEFW 0
ES_P1:     DEFW 0
ES_T:      DEFW 0
ES_X:      DEFW 0
ES_RUN:    DEFW 0
ES_DROP_V: DEFW 0
ES_STEP:   DEFB 0

; SWAPPT - swap the two points at HL and DE, four bytes each.
SWAPPT:
        LD      B, 4
SP_1:
        LD      A, (DE)
        LD      C, A
        LD      A, (HL)
        LD      (DE), A
        LD      A, C
        LD      (HL), A
        INC     HL
        INC     DE
        DJNZ    SP_1
        RET

; ============================================================================
; vidstat(p) - show the speed in the overlay, in units a person reads.
;
; Entry (fastcall, HL): two 16-bit values, frames a second times ten, then
; milliseconds a frame. The caller works both out, because it has the
; arithmetic to hand and this does not: there is no divide in the Z180 and
; none in the Xosera library.
;
; Tenths of a millisecond a frame, which this used to print, is the unit the
; card's timer counts in and it means nothing to anyone reading the screen.
; Frames a second is the unit the thing being measured is actually in.
;
; The line is padded to a fixed width, so a shorter reading cannot leave the
; tail of a longer one behind it.
; ============================================================================
STATLEN EQU     40

_vidstat:
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        INC     HL
        PUSH    DE                      ; frames a second x 10
        LD      E, (HL)
        INC     HL
        LD      D, (HL)
        LD      (MSFR), DE
        POP     DE
        LD      (FPS10), DE

        LD      HL, STATBUF             ; blank it, so nothing shows through
        LD      (BUFP), HL
        LD      B, STATLEN
        LD      A, ' '
VS_BLANK:
        LD      (HL), A
        INC     HL
        DJNZ    VS_BLANK
        XOR     A
        LD      (HL), A

        LD      HL, (FPS10)
        CALL    PUT_TENTHS
        LD      HL, S_FPS
        CALL    PUT_STR
        LD      HL, (MSFR)
        CALL    PUT_DEC
        LD      HL, S_MS
        CALL    PUT_STR

        LD      D, 1
        LD      E, 1
        CALL    XO_TEXT_AT
        RET     C
        LD      HL, STATBUF
        JP      XO_TEXT_STR

; PUT_STR - copy the zero-terminated string at HL into the buffer.
PUT_STR:
        LD      DE, (BUFP)
PS_1:
        LD      A, (HL)
        OR      A
        JR      Z, PS_DONE
        LD      (DE), A
        INC     HL
        INC     DE
        JR      PS_1
PS_DONE:
        LD      (BUFP), DE
        RET

; PUT_DEC - HL in decimal, no leading zeros, at least one digit.
PUT_DEC:
        LD      DE, (BUFP)
        LD      BC, -10000
        LD      A, 0                    ; A non-zero once a digit has gone out
        CALL    PD_DIG
        LD      BC, -1000
        CALL    PD_DIG
        LD      BC, -100
        CALL    PD_DIG
        LD      BC, -10
        CALL    PD_DIG
        LD      A, L                    ; the units always go out
        ADD     A, 030h
        LD      (DE), A
        INC     DE
        LD      (BUFP), DE
        RET

; One digit of PUT_DEC. A holds whether anything has been printed yet, so a
; leading zero is dropped but an inner one is not.
PD_DIG:
        PUSH    AF
        LD      A, 02Fh
PD_1:
        INC     A
        ADD     HL, BC
        JR      C, PD_1
        OR      A                       ; carry clear here
        SBC     HL, BC                  ; put the last one back
        LD      C, A                    ; the digit
        POP     AF
        CP      0
        JR      NZ, PD_OUT              ; already printing, so print it
        LD      A, C
        CP      030h
        LD      A, 0
        RET     Z                       ; a leading zero: drop it
PD_OUT:
        LD      A, C
        LD      (DE), A
        INC     DE
        LD      A, 1
        RET

; PUT_TENTHS - HL is a value times ten; print it as N.N.
PUT_TENTHS:
        LD      DE, 0                   ; DE = HL / 10, A = the remainder
PT_1:
        LD      A, L
        SUB     10
        LD      L, A
        JR      NC, PT_NOB
        DEC     H
PT_NOB:
        BIT     7, H
        JR      NZ, PT_DONE
        INC     DE
        JR      PT_1
PT_DONE:
        LD      A, L
        ADD     A, 10                   ; undo the step that went negative
        PUSH    AF
        EX      DE, HL                  ; HL = the whole part
        CALL    PUT_DEC
        LD      DE, (BUFP)
        LD      A, '.'
        LD      (DE), A
        INC     DE
        POP     AF
        ADD     A, 030h
        LD      (DE), A
        INC     DE
        LD      (BUFP), DE
        RET

; ============================================================================
; vidend() - everything back the way the console had it.
; ============================================================================
_vidend:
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

_xtimer:
        IN      A, (0A4h)
        LD      H, A
        IN      A, (0A5h)
        LD      L, A
        RET

; See README.md: function 6 does no keyboard polling, so it neither
; aborts the run on a stray character nor blocks waiting for one.
_chkesc:
        LD      E, 0FFh
        LD      C, 6
        CALL    BDOS
        LD      HL, 0
        CP      01Bh
        RET     NZ
        INC     L
        RET

_pch:
        LD      A, L
        LD      E, A
        LD      C, 6
        JP      BDOS

        INCLUDE "xosera.z80"
        INCLUDE "xopal_default.inc"

; Sixteen colours: black, then a ramp a lit face can use later, high byte
; first as XO_XR_BLOCK wants.
; ============================================================================
; waitkey() - wait for a key, without BDOS function 1.
;
; Function 1 aborts the program on Ctrl-C with a silent warm boot, and this
; wait sits immediately before the code that puts the display back. A stray
; Ctrl-C there leaves the screen in bitmap mode with the console invisible
; underneath it. Function 6 does no such polling.
; ============================================================================
_waitkey:
        LD      E, 0FFh
        LD      C, 6
        CALL    5
        OR      A
        JR      Z, _waitkey
        RET

PAL_SRC:
        DEFB    000h, 000h              ; 0 the background
        DEFB    002h, 000h              ; 1 the face most edge-on to the light
        DEFB    004h, 000h
        DEFB    006h, 010h
        DEFB    008h, 020h
        DEFB    009h, 030h
        DEFB    00Bh, 050h
        DEFB    00Dh, 060h
        DEFB    00Fh, 082h
        DEFB    00Fh, 094h
        DEFB    00Fh, 0B7h
        DEFB    00Fh, 0CAh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0FFh              ; 13 the face square to it
        DEFB    00Fh, 0FFh              ; 14 spare, white
        DEFB    00Fh, 0FFh              ; 15 spare, white

; The twelve edges of a cube: two vertex numbers and a colour. Vertices are
; numbered so that bit 0 is x, bit 1 is y and bit 2 is z, which makes the
; edge list the pairs that differ in exactly one bit.
EDGES:
        DEFB    0, 1, 15
        DEFB    1, 3, 15
        DEFB    3, 2, 15
        DEFB    2, 0, 15
        DEFB    4, 5, 7
        DEFB    5, 7, 7
        DEFB    7, 6, 7
        DEFB    6, 4, 7
        DEFB    0, 4, 11
        DEFB    1, 5, 11
        DEFB    2, 6, 11
        DEFB    3, 7, 11

TITLE_P:  DEFW TITLE_S
TITLE_S:  DEFB "Rotating 3D      320x240 4bpp", 0
S_FPS:    DEFB " frames a second    ", 0
S_MS:     DEFB " ms a frame", 0
STATBUF:  DEFS STATLEN + 1
BUFP:     DEFW 0
FPS10:    DEFW 0
MSFR:     DEFW 0
VERTS:    DEFW 0
; vidtri's working set. The seven values the caller passes, then the two edge
; walkers: x, |dx|, dy, direction, accumulator.
TRI_P:
TRI_X0:   DEFW 0
TRI_Y0:   DEFW 0
TRI_X1:   DEFW 0
TRI_Y1:   DEFW 0
TRI_X2:   DEFW 0
TRI_Y2:   DEFW 0
TRI_COL:  DEFW 0
TRI_FIRST: DEFW 0               ; the first and last rows on screen, and the
TRI_LAST:  DEFW 0               ; row the edge walkers are standing on
TRI_CUR:   DEFW 0
TRI_T:     DEFW 0
TRI_N:     DEFB 0               ; rows left in the half being drawn
TRI_SKN:   DEFW 0
TRI_SKC:   DEFW 0
TRI_PY:    DEFW 0               ; the row number, for the pixel path only
TCS_B:     DEFW 0
TRI_BASE: DEFW 0                ; the current row's first word in VRAM
SPAN_L:   DEFW 0
SPAN_R:   DEFW 0
; The two edge walkers. Only x and the accumulator live here; the run, the
; drop and the direction are written straight into the row loop's own
; instructions by EDGE_SET_A and EDGE_SET_B.
EDGE_A:   DEFW 0
EDGE_AA:  DEFW 0
EDGE_B:   DEFW 0
EDGE_BA:  DEFW 0
HASBLIT:  DEFB 1
LX0:      DEFW 0
LY0:      DEFW 0
LX1:      DEFW 0
LY1:      DEFW 0
LCOL:     DEFB 0
CX:       DEFW 0
CY:       DEFW 0
DX:       DEFW 0
DY:       DEFW 0
SX:       DEFB 0
SY:       DEFB 0
ERR:      DEFW 0
E2:       DEFW 0
SV_GFX:   DEFW 0
SV_TILE:  DEFW 0
SV_DISP:  DEFW 0
SV_LLEN:  DEFW 0
SV_PBGFX: DEFW 0
SV_PBTILE: DEFW 0
SV_PBDISP: DEFW 0
SV_PBLLEN: DEFW 0

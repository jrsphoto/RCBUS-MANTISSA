; ============================================================================
; mandel_trace_sup.asm - what the boundary tracer in mandel_trace.c cannot do
; for itself: set the card up, iterate one point, and get a run of pixels on
; the screen.
;
; The tracer decides which points are worth computing; this file does the
; arithmetic. Between them they draw the same picture as mandel_deep.z80 and
; compute 2.54 times fewer iterations to do it.
; ============================================================================

        SECTION code_user
        PUBLIC  _tr_init, _tr_done, _tr_pixel, _tr_span
        PUBLIC  _tr_esc, _tr_tick, _tr_report, _tr_banner, _tr_count
        PUBLIC  _tr_mem
        EXTERN  _tr_x, _tr_y, _tr_x0, _tr_x1, _tr_src, _tr_top

; ============================================================================
; mandel_gfx.z80 - Mandelbrot on the MC68882, 320x240 on the Xosera card.
;
; The deep zoom. The same register-resident kernel as mandel_gfx.z80 with the
; three operand loads widened from single to double, which is all the chip
; needs: everything inside FP0 to FP7 was already 80-bit extended, so the only
; thing that changes is the eight bytes that cross the bus once a pixel and
; once a row. Measured on the board, a step costs 203 us here against 230 us
; for the single-precision version, so the extra precision is free.
;
; At this width single precision cannot tell one pixel from the next anywhere
; on the row, which is the whole point: the same view in software float is
; flat blocks. src/gen_deep.py works that out and says so in the data file
; it writes.
;
; The same register-resident kernel as mandel_fpu.z80: the whole pixel stays
; inside FP0 to FP7, thirteen register-to-register command words an iteration,
; two bytes each to the Command CIR and not one operand byte. The Z180 does no
; floating point at all. What is new here is where the answer goes: an
; iteration count becomes a colour index, a row of them is built in RAM, and
; the finished row is streamed to the card in one go.
;
;   FP0 zr          FP4 scratch: zr^2, then the magnitude, then zr_new
;   FP1 zi          FP5 zi^2
;   FP2 cr          FP6 4.0, the escape radius squared, built once per image
;   FP3 ci          FP7 the x step, loaded once per image
;
; cr advances on the chip with one command word, so the only operand traffic
; is two transfers a row rather than two a pixel.
;
; It saves every video register it changes and puts them all back on exit,
; along with palette A, so the machine's own console comes back.
;
; Built as a CP/M .COM. With -DSIM it renders three rows across the middle,
; which is enough to prove the plumbing under z88dk-ticks.
; ============================================================================

IFDEF SIM
        INCLUDE "mandel_deep_data_sim.inc"
ELSE
        INCLUDE "mandel_deep_data.inc"
ENDIF

IFDEF SIM
        DEFC   BDOS = SIMRET            ; the simulator has no BDOS
ELSE
        DEFC   BDOS = 0005h
ENDIF

; Per-image setup. FMOVECR 1.0 into FP6, double it twice to make 4.0.

SIMRET: RET                             ; stands in for BDOS in the simulator

_tr_init:
        LD      (SAVESP), SP            ; a protocol fault unwinds to here
        CALL    _fpu_start
        LD      A, L
        OR      A
        JP      NZ, ERR_NOFPU
        CALL    XO_INIT
        JP      C, ERR_NOVID

; --- keep every video register this is about to change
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
        JP      C, ERR_VID
        LD      HL, XR_COLOR_A_ADDR
        LD      IX, PAL_SRC
        LD      BC, 256
        CALL    XO_XR_BLOCK
        JP      C, ERR_VID
        LD      DE, 0
        CALL    XO_CLEAR
        JP      C, ERR_VID

        LD      HL, 0                   ; the overlay, at its default address
        CALL    XO_TEXT_ON
        JP      C, ERR_VID
        LD      A, 00Fh
        CALL    XO_TEXT_COLOUR
        LD      D, 0
        LD      E, 1
        CALL    XO_TEXT_AT
        LD      HL, OVL_TITLE
        CALL    XO_TEXT_STR


        CALL    FPU_LOCK_GET            ; held for the whole image; it is a
        JP      C, ERR_FPU              ; flag, not an interrupt mask

; --- per image: FP6 = 4.0, FP7 = x_step
        LD      A, 1
        LD      (STAGE), A
        LD      HL, SEQ_INIT
        LD      B, 3
        CALL    FPU_SEQ_RR_I
        JP      C, ERR_FPU
        CALL    TICKZERO
        LD      HL, 0                   ; the card is ready
        RET


; ============================ the C side ====================================
; Three things the tracer in mandel_trace.c cannot do for itself. Each takes
; its arguments from globals rather than the stack: every entry point is then
; a plain no-argument call and the compiler's parameter convention never
; comes into it.

; tr_pixel() - iterate the point at tr_x, tr_y and answer its colour.
; The tracer asks for points in whatever order the rectangles fall, so both
; coordinates are looked up fresh. They come from tables rather than being
; stepped along a row, which is what makes an arbitrary order cost nothing.
_tr_pixel:
        LD      HL, (_tr_y)             ; ci, eight bytes an entry
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        LD      DE, CI_TAB
        ADD     HL, DE
        LD      DE, CMD_LD_CI3
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        JP      C, ERR_FPU
        LD      HL, (_tr_x)             ; cr
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        LD      DE, CR_TAB
        ADD     HL, DE
        LD      DE, CMD_LD_CR2
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        JP      C, ERR_FPU
        CALL    PIXEL
        LD      L, A
        LD      H, 0
        RET

; tr_span() - put tr_src on the screen at row tr_y, columns tr_x0 to tr_x1.
; Two pixels share a word, so the run is written in whole words and the byte
; beside each end goes out as well. That is correct and not a compromise: the
; source always holds the current colour of both, so whichever of the pair is
; settled last writes the pair out right.
_tr_span:
        LD      HL, (_tr_x0)
        SRL     H
        RR      L
        LD      (TS_W0), HL
        LD      HL, (_tr_x1)
        SRL     H
        RR      L
        LD      DE, (TS_W0)
        OR      A
        SBC     HL, DE
        INC     HL
        LD      (TS_N), HL
        LD      HL, (_tr_y)
        CALL    XO_ROW_ADDR
        LD      DE, (TS_W0)
        ADD     HL, DE
        LD      DE, 1
        CALL    XO_VRAM_SETW
        LD      BC, (TS_N)
        LD      HL, (_tr_src)
        CALL    XO_VRAM_BLOCK
        RET

; tr_esc() - has Escape been pressed. Latches, so one press is enough.
_tr_esc:
        LD      A, (WASCAN)
        OR      A
        JR      NZ, TE_YES
        CALL    CHKESC
        JR      NZ, TE_NO
        LD      A, 1
        LD      (WASCAN), A
TE_YES:
        LD      HL, 1
        RET
TE_NO:
        LD      HL, 0
        RET

_tr_tick:
        JP      TICKADD

_tr_count:
        LD      HL, PIXCNT              ; one more point actually computed
        INC     (HL)
        RET     NZ
        INC     HL
        INC     (HL)
        RET     NZ
        INC     HL
        INC     (HL)
        RET     NZ
        INC     HL
        INC     (HL)
        RET

_tr_banner:
        LD      DE, MSG_HDR
        CALL    PRSTR
        LD      HL, MAXITER
        CALL    PRDEC16
        LD      DE, MSG_HDR2
        JP      PRSTR

_tr_done:
        CALL    FPU_LOCK_PUT
        CALL    WAITKEY
        JP      RESTORE

; tr_mem() - say how much memory this program wants and how much CP/M left,
; and refuse to run rather than write over the system. The band buffer is the
; only thing here that scales with the picture, so this is the number that
; decides how big a band can be.
_tr_mem:
        LD      DE, MSG_WANT
        CALL    PRSTR
        LD      HL, (_tr_top)
        CALL    PRDEC16
        LD      DE, MSG_HAVE
        CALL    PRSTR
        LD      HL, (0006h)
        CALL    PRDEC16
        LD      DE, MSG_NL2
        CALL    PRSTR
IFNDEF SIM
        LD      HL, (0006h)
        LD      DE, 256                 ; leave the stack somewhere to live
        OR      A
        SBC     HL, DE
        LD      DE, (_tr_top)
        OR      A
        SBC     HL, DE
        JR      C, TM_SHORT
ENDIF
        LD      HL, 0
        RET
TM_SHORT:
        LD      DE, MSG_SHORT
        CALL    PRSTR
        LD      HL, 1
        RET

MSG_WANT:  DEFB 13,10,"memory: this program ends at $"
MSG_HAVE:  DEFB ", CP/M starts at $"
MSG_NL2:   DEFB 13,10,"$"
MSG_SHORT: DEFB "Not enough room. Rebuild with a smaller BANDROWS.",13,10,"$"

; MARK - one character to the console, so a silent exit says where it got to.
MARK:
        PUSH    AF
        PUSH    BC
        PUSH    DE
        PUSH    HL
        LD      E, A
        LD      C, 2
        CALL    0005h
        POP     HL
        POP     DE
        POP     BC
        POP     AF
        RET

TS_W0:  DEFW    0
TS_N:   DEFW    0
PIXCNT: DEFB    0, 0, 0, 0


_tr_report:
        CALL    TICKADD
        LD      DE, MSG_PTS
        CALL    PRSTR
        LD      HL, PIXCNT
        CALL    PRDEC32
        LD      DE, MSG_ITERS
        CALL    PRSTR
        LD      HL, ITERS
        CALL    PRDEC32
        LD      DE, MSG_TIME
        CALL    PRSTR
        LD      HL, TICKS
        CALL    PRSECS
        LD      DE, MSG_NL
        JP      PRSTR

MSG_PTS:  DEFB 13,10,"points computed: $"
MSG_TIME: DEFB 13,10,"time: $"

; ============================ one pixel =====================================
; The kernel is shared with the boundary tracer; see mandel_kernel.inc for
; what the host has to provide.
        INCLUDE "mandel_kernel.inc"
; PUT3 - HL (0 to 999) as three digits at DE.
PUT3:
        LD      B, 0
PUT3_H:
        LD      A, H
        OR      A
        JR      NZ, PUT3_HS
        LD      A, L
        CP      100
        JR      C, PUT3_HW
PUT3_HS:
        LD      A, L
        SUB     100
        LD      L, A
        LD      A, H
        SBC     A, 0
        LD      H, A
        INC     B
        JR      PUT3_H
PUT3_HW:
        LD      A, B
        ADD     A, '0'
        LD      (DE), A
        INC     DE
        LD      B, 0
PUT3_T:
        LD      A, L
        CP      10
        JR      C, PUT3_TW
        SUB     10
        LD      L, A
        INC     B
        JR      PUT3_T
PUT3_TW:
        LD      A, B
        ADD     A, '0'
        LD      (DE), A
        INC     DE
        LD      A, L
        ADD     A, '0'
        LD      (DE), A
        RET
RESTORE:
        LD      HL, XR_PB_GFX_CTRL      ; blank B before moving its pointers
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
        LD      HL, XR_COLOR_A_ADDR     ; the colours the console expects
        LD      IX, PAL_DEF
        LD      BC, 256
        CALL    XO_XR_BLOCK
        LD      HL, XR_PB_GFX_CTRL      ; only now let B draw again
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
        CALL    XO_XR_WR
DONE:
        LD      SP, (SAVESP)
        RET

ERR_NOROOM:
        LD      DE, MSG_NOROOM
        CALL    PRSTR
        LD      SP, (SAVESP)
        RET

ERR_NOFPU:
        LD      DE, MSG_NOFPU
        JP      PRSTR
ERR_NOVID:
        LD      DE, MSG_NOVID
        JP      PRSTR
ERR_VID:
        LD      (FERR), A
        CALL    FPU_LOCK_PUT
        CALL    RESTORE
        LD      DE, MSG_VERR
        CALL    PRSTR
        LD      A, (FERR)
        CALL    PRHEX8
        LD      DE, MSG_NL
        CALL    PRSTR
        LD      SP, (SAVESP)
        RET
ERR_FPU:
        LD      (FERR), A
        CALL    FPU_LOCK_PUT
        CALL    RESTORE
        LD      DE, MSG_FERR
        CALL    PRSTR
        LD      A, (FERR)
        CALL    PRHEX8
        LD      DE, MSG_STAGE
        CALL    PRSTR
        LD      A, (STAGE)
        CALL    PRHEX8
        LD      DE, MSG_NL
        CALL    PRSTR
        LD      SP, (SAVESP)
        RET

; TICKADD - add the time since the last call into the 32-bit TICKS.
;
; The card's timer is 16 bits of 0.1 ms, so it goes round every 6.5536
; seconds. Differences are what is accumulated, never readings, so a wrap
; between two calls costs nothing as long as only one wrap can have happened:
; the caller has to come back inside 6.5 seconds. Here that means every 32
; pixels, which is well under the timer's wrap.
;
; The shallow version timed a whole row at once, which was right when a row
; took a second and a quarter. At this depth a row is about thirty seconds,
; and the first deep run on the board duly reported four rows in 0.4 seconds.
TICKADD:
        PUSH    AF
        PUSH    BC
        PUSH    DE
        PUSH    HL
        CALL    RDTIME
        LD      DE, (T_PREV)
        LD      (T_PREV), HL
        OR      A
        SBC     HL, DE                  ; the gap, wrap and all
        EX      DE, HL
        LD      HL, (TICKS + 0)
        ADD     HL, DE
        LD      (TICKS + 0), HL
        JR      NC, TA_NC
        LD      HL, (TICKS + 2)
        INC     HL
        LD      (TICKS + 2), HL
TA_NC:
        POP     HL
        POP     DE
        POP     BC
        POP     AF
        RET

; TICKZERO - start the clock. TICKS stays where it is; this only takes the
; first reading, so the first TICKADD does not count the time before it.
TICKZERO:
        CALL    RDTIME
        LD      (T_PREV), HL
        RET

; HL = XM_TIMER on the Xosera card, 0.1 ms a count. Reading the high byte
; latches the low, so the pair cannot tear.
RDTIME:
        LD      A, XM_TIMER
        CALL    XO_REG_RD
        EX      DE, HL
        RET

; ============================================================================
; CHKESC - has Escape been pressed? Z set if it has, NZ if not.
;
; BDOS function 6 with E = $FF reads the console without waiting and without
; the Ctrl-C handling that functions 1, 2 and 9 carry. That matters twice
; over: those abort the program on a stray Ctrl-C, which silently killed two
; runs of the attractor demo partway, and they are no use for a cancel key
; anyway because they block. Function 6 returns 0 when nothing was typed.
; ============================================================================
; WAITKEY - wait for any key without the Ctrl-C handling of function 1.
;
; This sits immediately before the screen is put back, so a Ctrl-C here used
; to warm-boot and leave the display stranded in bitmap mode: the machine
; looks broken and the console is still there underneath, invisible. Function
; 6 with E = $FF returns 0 when nothing has been typed, so spinning on it
; waits without ever handing CP/M a reason to end the program.
WAITKEY:
        LD      E, 0FFh
        LD      C, 6
        CALL    BDOS
        OR      A
        JR      Z, WAITKEY
        RET

CHKESC:
        PUSH    HL
        PUSH    DE
        PUSH    BC
        LD      E, 0FFh
        LD      C, 6
        CALL    BDOS
        CP      01Bh                    ; Escape
        POP     BC
        POP     DE
        POP     HL
        RET

; Print a $-terminated string a character at a time through function 6,
; which does no keyboard polling. See CHKESC.
PRSTR:
        LD      A, (DE)
        CP      '$'
        RET     Z
        PUSH    DE
        LD      E, A
        LD      C, 6
        CALL    BDOS
        POP     DE
        INC     DE
        JR      PRSTR

; HL in decimal, for the row count on a cancelled run.
PRDEC16:
        LD      (NUM + 0), HL
        LD      HL, 0
        LD      (NUM + 2), HL
        LD      HL, NUM
        JP      PRDEC32

; Print the 32-bit value at HL in decimal, by repeated division by ten.
PRDEC32:
        LD      DE, NUM
        LD      BC, 4
        LDIR
        LD      IX, DIGITS
        LD      C, 0
PD_LOOP:
        CALL    DIV10_32
        ADD     A, '0'
        LD      (IX + 0), A
        INC     IX
        INC     C
        LD      HL, (NUM + 0)
        LD      DE, (NUM + 2)
        LD      A, H
        OR      L
        OR      D
        OR      E
        JR      NZ, PD_LOOP
PD_OUT:
        DEC     IX
        LD      A, (IX + 0)
        PUSH    BC
        LD      E, A
        LD      C, 6
        CALL    BDOS
        POP     BC
        DEC     C
        JR      NZ, PD_OUT
        RET

; (NUM..NUM+3) /= 10, remainder in A. Shifts the dividend left through A and
; subtracts, building the quotient into the bits the shift frees up.
; PRSECS - print the 32-bit count at HL as seconds, to one decimal place.
;
; The card's timer counts tenths of a millisecond. That is the unit it counts
; in, not one anyone reads: ten thousand of them make a second. So this drops
; three digits and prints what is left with a point before the last one.
PRSECS:
        LD      DE, NUM
        LD      BC, 4
        LDIR
        CALL    DIV10_32                ; tenths of a ms to ms
        CALL    DIV10_32                ; to hundredths of a second
        CALL    DIV10_32                ; to tenths of a second
        LD      IX, DIGITS
        LD      C, 0
PS_LOOP:
        CALL    DIV10_32                ; C survives this; only B is used
        ADD     A, '0'
        LD      (IX + 0), A
        INC     IX
        INC     C
        LD      A, C
        CP      1
        JR      NZ, PS_MORE
        LD      A, '.'                  ; the point goes straight after the
        LD      (IX + 0), A             ; tenths, which came out first
        INC     IX
        INC     C
PS_MORE:
        LD      HL, (NUM + 0)
        LD      DE, (NUM + 2)
        LD      A, H
        OR      L
        OR      D
        OR      E
        JR      NZ, PS_LOOP
        LD      A, C                    ; under a second: still print the 0,
        CP      2                       ; so a short run reads 0.4 and not .4
        JR      NZ, PS_OUT
        LD      A, '0'
        LD      (IX + 0), A
        INC     IX
        INC     C
PS_OUT:
        DEC     IX                      ; built least significant first, so
        LD      A, (IX + 0)             ; it prints back to front
        PUSH    BC
        LD      E, A
        LD      C, 2
        CALL    BDOS
        POP     BC
        DEC     C
        JR      NZ, PS_OUT
        RET

DIV10_32:
        XOR     A
        LD      B, 32
DV_LOOP:
        PUSH    BC
        OR      A
        LD      HL, NUM
        RL      (HL)
        INC     HL
        RL      (HL)
        INC     HL
        RL      (HL)
        INC     HL
        RL      (HL)
        RLA
        CP      10
        JR      C, DV_NEXT
        SUB     10
        LD      HL, NUM
        SET     0, (HL)
DV_NEXT:
        POP     BC
        DJNZ    DV_LOOP
        RET

PRHEX8:
        PUSH    AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL    PRNIB
        POP     AF
PRNIB:
        AND     00Fh
        ADD     A, 090h
        DAA
        ADC     A, 040h
        DAA
        LD      E, A
        LD      C, 6
        JP      BDOS

        INCLUDE "mc68882_f32.asm"
; The FPU driver declares SECTION code_compiler for itself, so everything
; included after it lands in the compiler's own section rather than this
; program's. Measured on the board: with the video library in there, XO_INIT
; never returned, while the same call from a short test program that does not
; include the driver answered first time. Put the section back.
        SECTION code_user
        INCLUDE "xosera.z80"
        INCLUDE "xopal_default.inc"

; --- the command word runs -------------------------------------------------
; Most significant byte first, as FPU_SEQ_RR reads them.
; Per pass: cells between computed cells, screen pixels a cell covers, and
; the spacing the pass before used, which is what tells this one what to skip.
PASSTAB: DEFB   4, 8, 0
         DEFB   2, 4, 4
         DEFB   1, 2, 2
MSG_HDR:  DEFB  13,10,"Mandelbrot deep zoom on the MC68882, double precision.",13,10,"320x240, up to $"
MSG_HDR2: DEFB  " iterations a pixel, drawn coarse first.",13,10,"Escape stops it, and what is on screen is a whole picture.",13,10,"$"
MSG_DOT:  DEFB  ".$"
MSG_PROG:  DEFB   "pass "
PRG_PASS:  DEFB   "1"
           DEFB   " of 4   row "
PRG_AT:    DEFB   "000"
           DEFB   " of "
PRG_TOT:   DEFB   "000   ", 0
SPINCH:    DEFB   '-', 05Ch, '|', '/'
SPINIX:    DEFB   0
SPINBUF:   DEFB   0, 0
MSG_NOROOM: DEFB 13,10,"Not enough free memory for the working grid.",13,10,"$"
MSG_PASS: DEFB  13,10,"that pass is done, sharpening:",13,10,"$"
MSG_NL:   DEFB  13,10,"$"
MSG_ITERS: DEFB 13,10,"iterations: $"
MSG_TICKS: DEFB 13,10,"time:       $"
MSG_MS:   DEFB  " seconds",13,10,"$"
MSG_CAN:  DEFB  13,10,"Stopped with Escape after $"
MSG_ROWS: DEFB  " rows.","$"
MSG_WAIT: DEFB  13,10,"Press a key to put the console back.",13,10,"$"
MSG_NOFPU: DEFB 13,10,"No FPU answered. Is the card in?",13,10,"$"
MSG_NOVID: DEFB 13,10,"No Xosera answered at base A0.",13,10,"$"
MSG_FERR: DEFB  13,10,"FPU error $$"
MSG_VERR: DEFB  13,10,"Video error $$"
MSG_STAGE: DEFB " at stage $$"

SAVESP:  DEFW   0
CIPTR:   DEFW   0
BUFPTR:  DEFW   0
ROWNO:   DEFW   0
COLCNT:  DEFW   0
T_PREV:  DEFW   0
SV_GFX:  DEFW   0
SV_TILE: DEFW   0
SV_DISP: DEFW   0
SV_LLEN: DEFW   0
SV_PBGFX: DEFW  0
SV_PBTILE: DEFW 0
SV_PBDISP: DEFW 0
SV_PBLLEN: DEFW 0
WASCAN:  DEFB   0
PASSNO:  DEFB   0
GSTEP:   DEFB   0
GBLK:    DEFB   0
GSKIP:   DEFB   0
GX:      DEFB   0
GY:      DEFB   0
GPTR:    DEFW   0
CRPTR:   DEFW   0
PRG_ROW: DEFW   0
SCRROW:  DEFW   0
BLKN:    DEFB   0
FERR:    DEFB   0
STAGE:   DEFB   0
TICKS:   DEFB   0, 0, 0, 0
NUM:     DEFB   0, 0, 0, 0
DIGITS:  DEFS   12
ROWBUF:  DEFS   GCOLS

; The coarse passes' 160x120 grid, one byte a cell. It sits past the end of
; everything else and is never initialised, so it adds nothing to the file:
; 19,200 bytes of empty space would otherwise be sent down the wire every
; time the program is loaded. CP/M leaves memory from here up to the system
; free, and the grid needs 19,200 of it.
GRID:    EQU    $

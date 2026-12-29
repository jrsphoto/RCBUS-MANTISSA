; xcbench.asm - the assembly half of xcbench.c: the same jobs, looped here
; and calling xosera.z80 directly. The library's labels are private to the
; file that includes it, so this includes the C library and takes its place
; on the zcc line.
        INCLUDE "xosera_c.asm"

        SECTION code_user
        PUBLIC  _a_pixels, _a_runs, _a_fastruns, _a_box, _a_rows
        PUBLIC  _a_clear, _a_text

; 1000 pixels: rows 0 to 4, columns 0 to 199.
_a_pixels:
        CALL    XC_SYNC
        LD      DE, 0
AP_ROW: LD      HL, 0
AP_PIX: LD      A, 7
        CALL    XO_PIXEL                ; keeps HL and DE
        INC     HL
        LD      A, L
        CP      200
        JR      NZ, AP_PIX
        INC     DE
        LD      A, E
        CP      5
        JR      NZ, AP_ROW
        RET

; 1000 runs 40 pixels wide: rows 0 to 199, five times. XO_SPAN is given a
; row number, as xo_hline is.
_a_runs:
        CALL    XO_SPAN_SETUP
        LD      A, 7
        CALL    XO_SPAN_COLOUR
        LD      C, 5
AR_TOP: LD      B, 0
AR_ROW: PUSH    BC
        LD      HL, 21
        LD      DE, 60
        CALL    XO_SPAN
        POP     BC
        INC     B
        LD      A, B
        CP      200
        JR      NZ, AR_ROW
        DEC     C
        JR      NZ, AR_TOP
        JR      AB_DONE

; The same, stepping the row's address, which is how a filled shape is drawn.
_a_fastruns:
        CALL    XO_SPAN_SETUP
        LD      A, 7
        CALL    XO_SPAN_COLOUR
        LD      C, 5
AF_TOP: PUSH    BC
        LD      HL, 0
        CALL    XO_ROW_ADDR
        POP     BC
        LD      B, 200
AF_ROW: PUSH    BC
        PUSH    HL
        LD      B, H
        LD      C, L
        LD      HL, 21
        LD      DE, 60
        CALL    XO_SPAN_D
        POP     HL
        LD      DE, (XO_MODE_LLEN)
        ADD     HL, DE
        POP     BC
        DJNZ    AF_ROW
        DEC     C
        JR      NZ, AF_TOP
AB_DONE:
        LD      A, 1
        LD      (XC_BUSY), A
        RET

; One 40x40 box as 40 runs, the assembly library having no box call.
_a_box:
        CALL    XO_SPAN_SETUP
        LD      A, 7
        CALL    XO_SPAN_COLOUR
        LD      HL, 60
        CALL    XO_ROW_ADDR
        LD      B, 40
AX_ROW: PUSH    BC
        PUSH    HL
        LD      B, H
        LD      C, L
        LD      HL, 21
        LD      DE, 60
        CALL    XO_SPAN_D
        POP     HL
        LD      DE, (XO_MODE_LLEN)
        ADD     HL, DE
        POP     BC
        DJNZ    AX_ROW
        JR      AB_DONE

; void a_rows(buf) - 240 rows from the same buffer.
_a_rows:
        CALL    XC_SYNC
        LD      DE, 0
AW_ROW: PUSH    HL
        PUSH    DE
        CALL    XO_ROW_BLIT
        POP     DE
        POP     HL
        INC     DE
        LD      A, E
        CP      240
        JR      NZ, AW_ROW
        RET

_a_clear:
        XOR     A
        CALL    XO_BLIT_FILL
        JP      XO_BLIT_WAIT

; void a_text(s) - the string at row 5, column 0.
_a_text:
        PUSH    HL
        LD      D, 5
        LD      E, 0
        CALL    XO_TEXT_AT
        POP     HL
        JP      XO_TEXT_STR

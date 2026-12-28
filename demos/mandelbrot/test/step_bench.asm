; One question, nothing else in the program to contaminate it: what does a
; Mandelbrot step cost on the card, three ways, with the chip put back to a
; known state before each.
;
;   way 0  the driver waits for the chip between every command word
;   way 1  words written back to back, then one proper wait before the escape
;          test, which is what makes it safe: the test reads a response, and
;          a response nobody has read yet is the answer to the wrong question
;   way 2  as way 1, and the escape test only every fourth step
        SECTION code_compiler
        PUBLIC  _cl_start, _cl_run, _cl_zr, _cl_zi, _cl_point, _mb_now
        PUBLIC  _cl_outs, _cl_ins

CL_PRED_OGT     EQU     002h
CMD_LD_D0       EQU     05400h
CMD_LD_D1       EQU     05480h
CMD_LD_D2       EQU     05500h
CMD_LD_D3       EQU     05580h
CMD_LD_D7       EQU     05780h
CMD_ST_D0       EQU     07400h
CMD_ST_D1       EQU     07480h

_cl_start:
        CALL    FPU_INIT
        LD      H, 0
        LD      L, A
        RET     C
        LD      HL, 0
        RET

; cl_outs(n) - 20n writes to the Command CIR, and cl_ins(n) 20n reads of the
; Response CIR, to price the two directions of the bus separately. Both
; ignore the protocol, which is why the caller reinitialises the chip after:
; the only question here is what a bus cycle to this card costs.
_cl_outs:
        XOR     A
CL_OL:
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        OUT     (FPU_CMD_H), A
        OUT     (FPU_CMD_L), A
        DEC     HL
        LD      A, H
        OR      L
        JR      NZ, CL_OL
        RET

_cl_ins:
CL_IL:
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        IN      A, (FPU_RESP_H)
        IN      A, (FPU_RESP_L)
        DEC     HL
        LD      A, H
        OR      L
        JR      NZ, CL_IL
        RET

_mb_now:
        CALL    XO_TIMER
        RET

_cl_point:
        LD      DE, CL_CR
        LD      BC, 16
        LDIR
        RET

; cl_run(n) with the way in CL_WAY. Returns 0, or 1 if it escaped.
_cl_run:
        LD      (CL_N), HL
        LD      A, 4
        LD      (CL_SKIP), A
        CALL    FPU_LOCK_GET
        LD      HL, 0FFFFh
        RET     C
        LD      HL, CL_CR
        LD      DE, CMD_LD_D2
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, CL_CI
        LD      DE, CMD_LD_D3
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, CL_FOUR
        LD      DE, CMD_LD_D7
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, CL_ZERO
        LD      DE, CMD_LD_D0
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, CL_ZERO
        LD      DE, CMD_LD_D1
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, 0
        LD      (CL_ESC), HL
CL_LOOP:
        LD      HL, (CL_N)
        LD      A, H
        OR      L
        JP      Z, CL_DONE
        DEC     HL
        LD      (CL_N), HL
        LD      A, (CL_WAY)
        OR      A
        JR      NZ, CL_FAST

        LD      HL, SEQ_A               ; way 0: the driver waits every word
        LD      B, 7
        CALL    FPU_SEQ_RR_I
        CALL    CL_TEST
        LD      HL, SEQ_B
        LD      B, 5
        CALL    FPU_SEQ_RR_I
        JP      CL_LOOP

CL_FAST:
        LD      HL, SEQ_A               ; ways 1 and 2: no waiting between
        LD      B, 7                    ; words
        CALL    CL_BLAST
        LD      A, (CL_WAY)
        CP      2
        JR      NZ, CL_FT
        LD      A, (CL_SKIP)            ; way 2: test every fourth step
        DEC     A
        LD      (CL_SKIP), A
        JR      NZ, CL_FNT
        LD      A, 4
        LD      (CL_SKIP), A
CL_FT:
        CALL    CL_DRAIN                ; the responses the blast left unread
        CALL    CL_TEST
CL_FNT:
        LD      HL, SEQ_B
        LD      B, 5
        CALL    CL_BLAST
        JP      CL_LOOP

; Write B words with no waiting at all.
CL_BLAST:
        LD      A, (HL)
        OUT     (FPU_CMD_H), A
        INC     HL
        LD      A, (HL)
        OUT     (FPU_CMD_L), A
        INC     HL
        DJNZ    CL_BLAST
        RET

; Wait until the chip is idle and expecting nothing, so the next thing that
; reads a response gets the answer to its own question.
CL_DRAIN:
        LD      B, 0
CL_DR1:
        IN      A, (FPU_RESP_H)
        LD      C, A
        IN      A, (FPU_RESP_L)
        BIT     7, C                    ; come again
        JR      NZ, CL_DR2
        LD      D, A
        LD      A, C
        AND     0FEh
        CP      008h                    ; the null primitive
        JR      NZ, CL_DR2
        BIT     1, D                    ; nothing executing, nothing expected
        RET     NZ
CL_DR2:
        DJNZ    CL_DR1
        RET

CL_TEST:
        LD      L, CL_PRED_OGT
        CALL    FPU_TEST_COND_I
        OR      A
        RET     Z
        LD      HL, 1
        LD      (CL_ESC), HL
        LD      HL, 0
        LD      (CL_N), HL              ; stop
        RET

CL_DONE:
        CALL    CL_DRAIN
        LD      HL, CL_ZRV
        LD      DE, CMD_ST_D0
        LD      C, 8
        CALL    FPU_FAST_STORE_I
        LD      HL, CL_ZIV
        LD      DE, CMD_ST_D1
        LD      C, 8
        CALL    FPU_FAST_STORE_I
        CALL    FPU_LOCK_PUT
        LD      HL, (CL_ESC)
        RET

        PUBLIC  _cl_way
_cl_way:
        LD      A, L
        LD      (CL_WAY), A
        RET

_cl_zr:         LD      HL, CL_ZRV
                RET
_cl_zi:         LD      HL, CL_ZIV
                RET

        INCLUDE "mc68882.z80"
        INCLUDE "xosera.z80"

        SECTION rodata_compiler
SEQ_A:  DEFB    003h, 000h              ; fmove fp0 -> fp6
        DEFB    007h, 023h              ; fmul  fp1 -> fp6   fp6 = zr*zi
        DEFB    000h, 023h              ; fmul  fp0 -> fp0   fp0 = zr^2
        DEFB    004h, 0A3h              ; fmul  fp1 -> fp1   fp1 = zi^2
        DEFB    002h, 000h              ; fmove fp0 -> fp4
        DEFB    006h, 022h              ; fadd  fp1 -> fp4   fp4 = zr^2+zi^2
        DEFB    01Eh, 038h              ; fcmp  fp7 against fp4
SEQ_B:  DEFB    004h, 028h              ; fsub  fp1 -> fp0   fp0 = zr^2-zi^2
        DEFB    008h, 022h              ; fadd  fp2 -> fp0   fp0 = zr'
        DEFB    01Bh, 022h              ; fadd  fp6 -> fp6   fp6 = 2*zr*zi
        DEFB    00Fh, 022h              ; fadd  fp3 -> fp6   fp6 = zi'
        DEFB    018h, 080h              ; fmove fp6 -> fp1   zi' into place
CL_ZERO: DEFB   000h,000h,000h,000h,000h,000h,000h,000h
CL_FOUR: DEFB   000h,000h,000h,000h,000h,000h,010h,040h

        SECTION bss_compiler
CL_N:   DEFS    2
CL_WAY: DEFS    1
CL_SKIP: DEFS   1
CL_ESC: DEFS    2
CL_CR:  DEFS    8
CL_CI:  DEFS    8
CL_ZRV: DEFS    8
CL_ZIV: DEFS    8

; Board benchmark: one Mandelbrot step at 64 bits, kept in the chip's
; registers, and the Xosera timer to time it. Called from C.
        SECTION code_compiler
        PUBLIC  _mb_fpu_iters, _mb_now, _mb_fpu_ok
        PUBLIC  _mb_polls_lo, _mb_polls_hi, _mb_words_lo, _mb_words_hi
        PUBLIC  _mb_ports, _mb_nulls
        PUBLIC  _mb_run, _mb_zr, _mb_zi, _mb_mode, _mb_point
        PUBLIC  _mb_fpu_iters_c

MB_PRED_OGT     EQU     002h            ; the driver's PRED_OGT
CMD_ST_D0       EQU     07400h
CMD_ST_D1       EQU     07480h
MB_CA_BIT       EQU     7               ; same as the driver's RESP_CA_BIT
MB_PF_BIT       EQU     1               ; same as the driver's NULL_PF_BIT
CMD_LD_D0       EQU     05400h
CMD_LD_D1       EQU     05480h
CMD_LD_D2       EQU     05500h
CMD_LD_D3       EQU     05580h
CMD_LD_D7       EQU     05780h

; mb_now() - the Xosera timer, in tenths of a millisecond.
_mb_now:
        CALL    XO_TIMER
        RET

; mb_fpu_ok() - start the chip. 0 if it answered.
_mb_fpu_ok:
        CALL    FPU_INIT
        LD      H, 0
        LD      L, A
        RET C
        LD      HL, 0
        RET

; mb_fpu_iters(n) - n Mandelbrot steps with every value in FP0 to FP7.
; HL = n on entry (fastcall). Returns the number actually run.
_mb_fpu_iters:
        LD      (MB_N), HL
        LD      HL, 0
        LD      (MB_DONE), HL
        CALL    FPU_LOCK_GET            ; held across the whole run: taking it
        RET     C                       ; per operation would cost 13 us each

        LD      HL, MB_CRV              ; per-pixel setup, outside the loop
        LD      DE, CMD_LD_D2
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, MB_CIV
        LD      DE, CMD_LD_D3
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_FOUR
        LD      DE, CMD_LD_D7
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_ZERO
        LD      DE, CMD_LD_D0
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_ZERO
        LD      DE, CMD_LD_D1
        LD      C, 8
        CALL    FPU_FAST_LOAD_I

MB_LOOP:
        LD      HL, (MB_N)
        LD      A, H
        OR      L
        JR      Z, MB_OUT
        DEC     HL
        LD      (MB_N), HL

        LD      HL, SEQ_A               ; the squares, their sum, the compare
        LD      B, 7
        CALL    MB_CALL_SEQ
        LD      L, PRED_OGT
        CALL    FPU_TEST_COND_I
        OR      A
        JR      NZ, MB_OUT              ; escaped
        LD      HL, SEQ_B               ; the two new coordinates
        LD      B, 5
        CALL    MB_CALL_SEQ

        LD      HL, (MB_DONE)
        INC     HL
        LD      (MB_DONE), HL
        JP      MB_LOOP
MB_CALL_SEQ:
        LD      A, (MB_USEC)
        OR      A
        JP      NZ, MB_SEQ
        JP      FPU_SEQ_RR_I

MB_OUT:
        CALL    FPU_LOCK_PUT
        LD      HL, (MB_DONE)
        RET


; ----------------------------------------------------------------------
; MB_SEQ - the driver's FPU_SEQ_RR_I with a tally. Not a second copy of the
; protocol for its own sake: the question is where the 127 us an iteration
; that the board costs over the simulator actually goes, and the only way to
; tell the chip's own thinking time from the Z180's polling is to count the
; polls. If a word needs the slow path this gives up rather than reproducing
; the general path, since that would not be measuring the same thing.
; Entry: HL = table of words, B = count.
; ----------------------------------------------------------------------
MB_SEQ:
        LD      C, 200
MB_SQ_POLL:
        PUSH    HL                      ; the tally, outside the timed work
        LD      HL, (MB_POLLS)          ; as far as that is possible: four
        INC     HL                      ; instructions a pass, and the same
        LD      (MB_POLLS), HL          ; four on both sides of the question
        LD      A, H
        OR      L
        JR      NZ, MB_SQ_NC
        LD      HL, (MB_POLLS + 2)
        INC     HL
        LD      (MB_POLLS + 2), HL
MB_SQ_NC:
        POP     HL
        IN      A, (FPU_RESP_H)
        LD      D, A
        IN      A, (FPU_RESP_L)
        LD      E, A
        LD      A, D
        BIT     MB_CA_BIT, A
        JR      NZ, MB_SQ_WAIT
        AND     0FEh
        CP      008h
        SCF
        RET     NZ                      ; a dialog or a fault: not our case
        BIT     MB_PF_BIT, E
        JR      NZ, MB_SQ_SEND
MB_SQ_WAIT:
        DEC     C
        JR      NZ, MB_SQ_POLL
        SCF
        RET
MB_SQ_SEND:
        LD      A, (HL)
        OUT     (FPU_CMD_H), A
        INC     HL
        LD      A, (HL)
        OUT     (FPU_CMD_L), A
        INC     HL
        PUSH    HL
        LD      HL, (MB_WORDS)
        INC     HL
        LD      (MB_WORDS), HL
        LD      A, H
        OR      L
        JR      NZ, MB_SQ_WC
        LD      HL, (MB_WORDS + 2)
        INC     HL
        LD      (MB_WORDS + 2), HL
MB_SQ_WC:
        POP     HL
        DJNZ    MB_SEQ
        XOR     A
        RET

_mb_polls_lo:   LD      HL, (MB_POLLS)
                RET
_mb_polls_hi:   LD      HL, (MB_POLLS + 2)
                RET
_mb_words_lo:   LD      HL, (MB_WORDS)
                RET
_mb_words_hi:   LD      HL, (MB_WORDS + 2)
                RET

; The counted version of the loop, otherwise identical.
_mb_fpu_iters_c:
        LD      (MB_CFLAG), HL          ; reuse the main loop with the tally on
        LD      A, 1
        LD      (MB_USEC), A
        LD      HL, (MB_CFLAG)
        CALL    _mb_fpu_iters
        PUSH    HL
        XOR     A
        LD      (MB_USEC), A
        POP     HL
        RET


; mb_ports(n) - n pairs of response reads with the chip idle, to price the
; bus on its own. Nothing is decided on what comes back; this is the cost of
; asking, with no chip work behind it. Ten pairs an inner pass so the loop's
; own counting is a tenth of what is measured rather than all of it.
_mb_ports:
MB_PO:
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
        JR      NZ, MB_PO
        RET

; mb_nulls(n) - n fmove fp0,fp0 sent the way the loop sends them, lock held.
; The cheapest operation the chip has, so the difference between this and a
; multiply is the chip's own arithmetic and nothing else.
_mb_nulls:
        LD      (MB_NN), HL
        CALL    FPU_LOCK_GET
        RET     C
MB_NL:
        LD      HL, (MB_NN)
        LD      A, H
        OR      L
        JR      Z, MB_NLD
        DEC     HL
        LD      (MB_NN), HL
        LD      HL, SEQ_NULL
        LD      B, 1
        CALL    FPU_SEQ_RR_I
        JP      MB_NL
MB_NLD:
        CALL    FPU_LOCK_PUT
        LD      HL, 0
        RET


; ----------------------------------------------------------------------
; mb_run(n) - n Mandelbrot steps, then zr and zi read back out, so the two
; ways of driving the chip can be compared value for value and not just by
; whether they look plausible.
;
; MB_MODE picks how the command words go out:
;   0  through the driver, which waits for the chip between every word
;   1  written back to back with no wait at all
;
; Mode 1 is the question this exists to answer. The MC68882, unlike the
; 68881, can hold two instructions at once, so it may accept the next command
; while still working on the last. If it does, 12 waits an iteration become
; none. If it does not, it answers come-again and the values come back wrong,
; which is exactly what comparing against mode 0 catches.
; ----------------------------------------------------------------------
_mb_run:
        LD      (MB_N), HL
        CALL    FPU_LOCK_GET
        RET     C
        LD      HL, MB_CRV
        LD      DE, CMD_LD_D2
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, MB_CIV
        LD      DE, CMD_LD_D3
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_FOUR
        LD      DE, CMD_LD_D7
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_ZERO
        LD      DE, CMD_LD_D0
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
        LD      HL, V_ZERO
        LD      DE, CMD_LD_D1
        LD      C, 8
        CALL    FPU_FAST_LOAD_I
MB_RL:
        LD      HL, (MB_N)
        LD      A, H
        OR      L
        JR      Z, MB_RD
        DEC     HL
        LD      (MB_N), HL
        LD      A, (MB_MODE)
        CP      1
        JR      Z, MB_RL_FAST
        CP      2
        JR      Z, MB_RL_TEST
        CP      3
        JR      Z, MB_RL_FTEST
        LD      HL, SEQ_A               ; the whole step, compare included,
        LD      B, 12                   ; as one run of words
        CALL    FPU_SEQ_RR_I
        JP      MB_RL

; Mode 2: the same words, and then the escape test the chip answers. The only
; difference from mode 0, so the gap between them is what asking the chip
; "has it escaped" costs and nothing else.
MB_RL_TEST:
        LD      HL, SEQ_A
        LD      B, 7                    ; up to and including the compare
        CALL    FPU_SEQ_RR_I
        LD      L, MB_PRED_OGT
        CALL    FPU_TEST_COND_I
        LD      HL, SEQ_B
        LD      B, 5
        CALL    FPU_SEQ_RR_I
        JP      MB_RL

; Mode 3: no waiting between words, and the escape test every fourth step.
MB_RL_FTEST:
        LD      HL, SEQ_A
        LD      B, 7
        CALL    MB_SEND_FAST
        LD      A, (MB_SKIP)
        DEC     A
        LD      (MB_SKIP), A
        JR      NZ, MB_RL_F3
        LD      A, 4
        LD      (MB_SKIP), A
        LD      L, MB_PRED_OGT
        CALL    FPU_TEST_COND_I
MB_RL_F3:
        LD      HL, SEQ_B
        LD      B, 5
        CALL    MB_SEND_FAST
        JP      MB_RL

MB_SEND_FAST:
        LD      A, (HL)
        OUT     (FPU_CMD_H), A
        INC     HL
        LD      A, (HL)
        OUT     (FPU_CMD_L), A
        INC     HL
        DJNZ    MB_SEND_FAST
        RET
MB_RL_FAST:
        LD      HL, SEQ_A               ; the same words, no waiting at all
        LD      B, 12
MB_RF1:
        LD      A, (HL)
        OUT     (FPU_CMD_H), A
        INC     HL
        LD      A, (HL)
        OUT     (FPU_CMD_L), A
        INC     HL
        DJNZ    MB_RF1
        JP      MB_RL
MB_RD:
        LD      A, 1                    ; so every run starts the same way
        LD      (MB_SKIP), A
        LD      HL, MB_ZRV              ; read the two coordinates back out
        LD      DE, CMD_ST_D0
        LD      C, 8
        CALL    FPU_FAST_STORE_I
        LD      HL, MB_ZIV
        LD      DE, CMD_ST_D1
        LD      C, 8
        CALL    FPU_FAST_STORE_I
        CALL    FPU_LOCK_PUT
        LD      HL, 0
        RET

; mb_mode(m) - 0 waits for the chip between words, 1 does not.
_mb_mode:
        LD      A, L
        LD      (MB_MODE), A
        RET

; mb_point(p) - p points at 16 bytes, cr then ci, IEEE double.
_mb_point:
        LD      DE, MB_CRV
        LD      BC, 16
        LDIR
        RET

_mb_zr:         LD      HL, MB_ZRV
                RET
_mb_zi:         LD      HL, MB_ZIV
                RET

        INCLUDE "mc68882.z80"
        INCLUDE "xosera.z80"

        SECTION rodata_compiler
SEQ_NULL: DEFB  000h, 000h            ; fmove fp0 -> fp0, the cheapest there is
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

; -0.2 + 0.1i, inside the main body of the set, so the loop never escapes
; and both sides run the same count. IEEE double, little endian: these go
; to the chip with FMOVE.D, which is the chip's own format, NOT the
; compiler's MBF64. Loading MBF bytes here was the first fault in this
; benchmark and it showed up as the escape test firing on step one.
V_CR:   DEFB    09Ah, 099h, 099h, 099h, 099h, 099h, 0C9h, 0BFh
V_CI:   DEFB    09Ah, 099h, 099h, 099h, 099h, 099h, 0B9h, 03Fh
V_ZERO: DEFB    000h, 000h, 000h, 000h, 000h, 000h, 000h, 000h
V_FOUR: DEFB    000h, 000h, 000h, 000h, 000h, 000h, 010h, 040h

        SECTION bss_compiler
MB_N:   DEFS    2
MB_DONE: DEFS   2
MB_POLLS: DEFS  4
MB_WORDS: DEFS  4
MB_USEC: DEFS   1
MB_CFLAG: DEFS  2
MB_NN:  DEFS    2
MB_MODE: DEFS   1
MB_ZRV: DEFS    8
MB_ZIV: DEFS    8
MB_CRV: DEFS    8
MB_CIV: DEFS    8
MB_SKIP: DEFS   1

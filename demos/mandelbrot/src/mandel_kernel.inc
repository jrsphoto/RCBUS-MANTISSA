; ============================================================================
; mandel_kernel.inc - one Mandelbrot point on the MC68882, and nothing else.
;
; Two programs iterate points: the four-pass renderer in mandel_deep.z80 and
; the boundary tracer in mandel_trace_sup.asm. They disagree about which
; points are worth computing and agree about everything else, so the kernel
; lives here and they both include it.
;
; The caller provides, before including this:
;   MAXITER     the iteration limit, from the generated data file
;   STAGE       one byte, where the kernel leaves a progress code for errors
;   ERR_FPU     where to jump if the driver reports a protocol fault
; and must have called FPU_LOCK_GET and run SEQ_INIT once for the image.
;
; All eight FPU registers stay loaded across the whole picture. That is the
; point of the design: an operand that never leaves the chip never crosses
; the 8-bit port, and the port is most of the cost.
;   FP0 zr   FP1 zi   FP2 cr   FP3 ci   FP4/FP5 scratch   FP6 4.0
; ============================================================================

CMD_CR_ONE_6    EQU     05F32h          ; FMOVECR #$32 (1.0), FP6
CMD_DBL_6       EQU     01B22h          ; FADD.X FP6, FP6
CMD_LD_CI3      EQU     05580h          ; FMOVE.D <ea>, FP3    ci
CMD_LD_CR2      EQU     05500h          ; FMOVE.D <ea>, FP2    cr

; PIXEL - iterate the point whose cr is in FP2 and ci in FP3, and answer its
; colour in A. It does not touch cr or ci, so the caller is free to load them
; from anywhere, in any order.
PIXEL:
        LD      A, 5
        LD      (STAGE), A
        LD      HL, SEQ_ZERO            ; zr = zi = 0, from the constant ROM
        LD      B, 2
        CALL    FPU_SEQ_RR_I
        JP      C, ERR_FPU
        LD      HL, 0
        LD      (ITER), HL

ITLOOP:
        LD      A, 6
        LD      (STAGE), A
        LD      HL, SEQ_A               ; magnitude, then compare with 4.0
        LD      B, 6
        CALL    FPU_SEQ_RR_I
        JP      C, ERR_FPU
        LD      A, 7
        LD      (STAGE), A
        LD      L, PRED_OGT             ; the test belongs here, before any
        CALL    FPU_TEST_COND_I         ; later operation rewrites the codes
        JP      C, ERR_FPU
        OR      A
        JR      NZ, ESCAPED

        LD      A, 8
        LD      (STAGE), A
        LD      HL, SEQ_B               ; z = z^2 + c
        LD      B, 7
        CALL    FPU_SEQ_RR_I
        JP      C, ERR_FPU

        LD      HL, ITERS               ; one more iteration, 32-bit
        INC     (HL)
        JR      NZ, NOCARRY
        INC     HL
        INC     (HL)
        JR      NZ, NOCARRY
        INC     HL
        INC     (HL)
        JR      NZ, NOCARRY
        INC     HL
        INC     (HL)
NOCARRY:
        LD      HL, (ITER)
        INC     HL
        LD      (ITER), HL
        LD      DE, MAXITER
        OR      A
        SBC     HL, DE                  ; HL goes, but ITLOOP reloads it
        JP      C, ITLOOP

; The iteration count is the colour index, but past 255 it no longer fits in
; one, so the palette cycles: 0 to 254 go round and 255 is kept for a point
; that never escaped. An escape at exactly 255 is moved to 254 so it cannot
; be mistaken for the interior.
ESCAPED:
        LD      HL, (ITER)
        LD      DE, MAXITER
        OR      A
        SBC     HL, DE
        LD      A, 255                  ; never escaped: the interior
        JR      NC, ES_PUT
        LD      A, (ITER)               ; escaped: the low byte, and 255 is
        CP      255                     ; spoken for
        JR      NZ, ES_PUT
        LD      A, 254
ES_PUT:
        RET

SEQ_INIT:                               ; once per image: FP6 = 4.0
        DEFB    05Fh, 032h              ; FMOVECR #$32 (1.0), FP6
        DEFB    01Bh, 022h              ; FADD.X FP6, FP6    2.0
        DEFB    01Bh, 022h              ; FADD.X FP6, FP6    4.0
SEQ_ZERO:                               ; once per pixel
        DEFB    05Ch, 00Fh              ; FMOVECR #$0F (0.0), FP0
        DEFB    05Ch, 08Fh              ; FMOVECR #$0F (0.0), FP1
SEQ_A:                                  ; magnitude, then the comparison
        DEFB    002h, 000h              ; FMOVE.X FP0, FP4     fp4 = zr
        DEFB    012h, 023h              ; FMUL.X  FP4, FP4     fp4 = zr^2
        DEFB    006h, 080h              ; FMOVE.X FP1, FP5     fp5 = zi
        DEFB    016h, 0A3h              ; FMUL.X  FP5, FP5     fp5 = zi^2
        DEFB    016h, 022h              ; FADD.X  FP5, FP4     zr^2 + zi^2
        DEFB    01Ah, 038h              ; FCMP.X  FP6, FP4     against 4.0
SEQ_B:                                  ; z = z^2 + c
        DEFB    000h, 0A3h              ; FMUL.X  FP0, FP1     fp1 = zr*zi
        DEFB    004h, 0A2h              ; FADD.X  FP1, FP1     2*zr*zi
        DEFB    00Ch, 0A2h              ; FADD.X  FP3, FP1     zi_new, + ci
        DEFB    016h, 028h              ; FSUB.X  FP5, FP4     back to zr^2
        DEFB    016h, 028h              ; FSUB.X  FP5, FP4     minus zi^2
        DEFB    00Ah, 022h              ; FADD.X  FP2, FP4     + cr
        DEFB    010h, 000h              ; FMOVE.X FP4, FP0     zr_new

ITER:    DEFW   0                       ; this point's count
ITERS:   DEFB   0, 0, 0, 0              ; every point's, for the report

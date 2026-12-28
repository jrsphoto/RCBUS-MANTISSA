; ============================================================================
; mc68882_f64.asm - z88dk sccz80 double backend on the MC68882
; ============================================================================
; The 64-bit half of decision D15, which left the question open until the
; 32-bit one had real figures. It does for `double` what mc68882_f32.asm does
; for `float`, and the two are alternatives: a program links one or the other,
; never both, and the names they export are deliberately the same so C code
; moves between them without an edit.
;
; Why this exists at all. Single precision runs out at about 80,000x on a
; Mandelbrot zoom: two neighbouring pixels get handed the same number and come
; out the same colour, and the picture turns into flat rectangles. No amount of
; speed fixes that, because it is the size of the number and not the speed of
; the machine. The chip holds every value in 80 bits internally whatever is
; fed to it, so a double costs four more bytes on the bus and nothing in the
; chip.
;
; ## What the compiler does, measured rather than assumed
;
; `zcc +cpm` has no IEEE 64-bit mode. Its only 64-bit mode is `mbf64`, which
; is Microsoft Binary Format, and the modes that say `ieee` are all 32-bit.
; That was read out of the compiler itself:
;
;   fp-mode=z80 ieee mbf32 mbf40 mbf64 z88 am9511   ("ieee" = 32 bit doubles)
;
; z88dk's own mbf64 library does not link on CP/M at all. It calls `msbios`
; into a Microsoft BASIC ROM for every operation, and a CP/M machine has no
; such ROM, so `--math-mbf64` fails at link with ___mbf64_FPADD and msbios
; undefined. Every l_f64_* slot is therefore free, and this file fills all of
; them.
;
; ## Where the format conversion goes, and why it has to go there
;
; The compiler writes double constants as MBF64 and there is no switch that
; changes it. So MBF64 is the format in memory, and the chip is fed IEEE.
;
; The obvious plan is to keep the accumulator in IEEE and convert only when a
; value is loaded or stored. It does not work, and the reason is worth writing
; down because it is not visible until you look at what the compiler emits for
; a function call:
;
;   main    ld hl,i_2 / call l_f64_dldpsh / call _twice
;   twice   ld hl,2 / add hl,sp / call l_f64_dldpsh
;
; The argument is pushed straight out of the accumulator, and the callee reads
; it back with the same l_f64_load that reads a variable. The same eight bytes
; are written by one and read by the other, so the accumulator, the stack and
; memory must all hold the identical format. Converting at the accumulator
; would convert a passed argument twice.
;
; So: memory, the float stack and the accumulator are all MBF64, and each
; arithmetic operation converts its operands on the way to the chip and the
; result on the way back. Three conversions an operation.
;
; That cost is real and it is why the kernel API exists. An inner loop that
; keeps its values in FP0 to FP7 and only reads out an integer at the end pays
; the conversion twice a pixel instead of three times an operation, which for
; the Mandelbrot iteration is the difference between the card being worth
; having here and not. Anything that matters for speed should use that path;
; this file is for the C that surrounds it.
;
; ## MBF64, read off the library's own l_f64_uint2f rather than guessed
;
;   byte 7      the exponent, excess 128. Zero means the value is zero,
;               whatever the rest of the bytes hold.
;   byte 6 b7   the sign. The mantissa's leading 1 is implicit and sits in
;               exactly this bit, so the sign takes its place.
;   bytes 6-0   the mantissa, 56 bits counting that implicit 1.
;
;   value = (-1)^sign * field / 2^56 * 2^(exponent - 128)
;
; The mantissa is normalised to [0.5, 1) where IEEE uses [1, 2). That single
; difference is the whole of the exponent arithmetic below: one power of two
; moves from the mantissa to the exponent, so the biases differ by 1023 - 128
; minus that one, which is 894.
;
; MBF64 carries 56 mantissa bits against IEEE double's 53, so it is the more
; precise of the two. Going to IEEE drops 3 bits and coming back is exact.
; test/mbf64.py holds the same arithmetic in Python and was checked against
; three constants the compiler itself emitted before any of this was written.
;
; ## Building
;
;   zcc +cpm -Cc-fp-mode=mbf64 -pragma-define:CLIB_64BIT_FLOATS=1 \
;            prog.c mc68882_f64.asm -o prog
;
; Not --math-mbf64: that would also pull in -lmbf64, which is the library that
; does not link.
;
; Errors: an sccz80 float operation has nowhere to report one, so the driver's
; code is latched in ___mc68882_errno for C to read through fpu_errno(), and a
; failed operation answers zero. A number too big or too small for MBF to hold
; latches MCD_ERR_RANGE and answers the largest MBF or zero.
; ============================================================================

        SECTION code_compiler

        PUBLIC  l_f64_add, l_f64_sub, l_f64_mul, l_f64_div
        PUBLIC  l_f64_eq, l_f64_ne, l_f64_lt, l_f64_le, l_f64_gt, l_f64_ge
        PUBLIC  l_f64_yes, l_f64_no
        PUBLIC  l_f64_load, l_f64_store, dstore
        PUBLIC  l_f64_dpush, l_f64_dldpsh, l_f64_dpush2, l_f64_dpush3
        PUBLIC  l_f64_swap, l_f64_negate
        PUBLIC  l_f64_sint2f, l_f64_uint2f, l_f64_schar2f, l_f64_uchar2f
        PUBLIC  l_f64_slong2f, l_f64_ulong2f
        PUBLIC  l_f64_f2sint, l_f64_f2uint, l_f64_f2slong, l_f64_f2ulong
        PUBLIC  ___mbf64_FA
        PUBLIC  _fpu_start, _fpu_errno
        PUBLIC  MBF64_TO_IEEE, MBF64_FROM_IEEE
        PUBLIC  sqrt, _sqrt, sin, _sin, cos, _cos, tan, _tan
        PUBLIC  atan, _atan, asin, _asin, acos, _acos
        PUBLIC  exp, _exp, log, _log, log10, _log10, log2, _log2
        PUBLIC  sinh, _sinh, cosh, _cosh, tanh, _tanh
        PUBLIC  exp2, _exp2, exp10, _exp10, fabs, _fabs
        INCLUDE "mc68882.z80"

; Register to register, FP1 into FP0: opclass 000, source in bits 12-10,
; destination in bits 9-7, opmode in bits 6-0.
CMD_ADD_RR      EQU     00422h          ; FP0 = FP0 + FP1
CMD_SUB_RR      EQU     00428h          ; FP0 = FP0 - FP1
CMD_MUL_RR      EQU     00423h          ; FP0 = FP0 * FP1
CMD_DIV_RR      EQU     00420h          ; FP0 = FP0 / FP1
CMD_CMP_RR      EQU     00438h          ; condition codes from FP0 - FP1

; Transfers in double format: opclass 010 in, 011 out, format 101 in bits
; 12-10. The driver already knows this length as DOUBLE_BYTE_LEN.
CMD_LD_D0       EQU     05400h          ; FMOVE.D <ea>, FP0
CMD_LD_D1       EQU     05480h          ; FMOVE.D <ea>, FP1
CMD_ST_D0       EQU     07400h          ; FMOVE.D FP0, <ea>

MCD_ERR_RANGE   EQU     0F0h            ; past what MBF64 can hold; well clear
                                        ; of the driver's own small codes

; ----------------------------------------------------------------------------
; fpu_start() - point the driver at the card and reset it. C calls this once
; before any floating point. Returns 0 if the FPU answered, else the error.
; ----------------------------------------------------------------------------
_fpu_start:
        LD      A, 040h
        CALL    FPU_SET_BASE
        JR      C, MCD_ST_BAD
        CALL    FPU_INIT
        JR      C, MCD_ST_BAD
        LD      HL, 0
        RET
MCD_ST_BAD:
        LD      (___mc68882_errno), A
        LD      L, A
        LD      H, 0
        RET

; fpu_errno() - the last driver error, and clears it.
_fpu_errno:
        LD      A, (___mc68882_errno)
        LD      L, A
        LD      H, 0
        XOR     A
        LD      (___mc68882_errno), A
        RET

; ============================================================================
; The two conversions. Both take HL = source, DE = destination, eight bytes
; each, and clobber AF, BC, DE and HL.
;
; They are also exported to C as mbf64_to_ieee(dst, src) and
; mbf64_from_ieee(dst, src) so that a program using the kernel API can hand
; the chip a value it got from C, and get one back, without a second copy of
; this arithmetic living in the demo.
; ============================================================================

; ----------------------------------------------------------------------------
; MCD_M2I - MBF64 at HL to IEEE double at DE.
;
; The three bits that do not fit are dropped rather than rounded. Rounding
; would mean a carry through seven bytes that can overflow the mantissa into
; the exponent, for a correction of under one unit in the last place of a
; format that already has three bits fewer than the one it came from. If that
; ever matters it is the rounding mode in the FPCR that should be set, not
; this; see F10.
; ----------------------------------------------------------------------------
MBF64_TO_IEEE:
MCD_M2I:
        PUSH    DE
        LD      DE, MCD_W
        LD      BC, 8
        LDIR
        POP     DE
        LD      A, (MCD_W + 7)          ; exponent zero means the value is zero
        OR      A
        JR      Z, MCD_M2I_ZERO

        LD      A, (MCD_W + 6)          ; the sign, out of the mantissa's way
        AND     080h
        LD      (MCD_SGN), A
        LD      A, (MCD_W + 6)
        AND     07Fh                    ; and the implicit 1 is simply dropped:
        LD      (MCD_W + 6), A          ; the 52 IEEE keeps are the ones below it

        LD      A, (MCD_W + 7)          ; [0.5,1) against [1,2) is one power of
        LD      L, A                    ; two, so 1023 - 128 - 1
        LD      H, 0
        LD      BC, 894
        ADD     HL, BC
        LD      (MCD_EXP), HL

        LD      B, 3                    ; the mantissa, three bits right
MCD_M2I_SH:
        LD      A, (MCD_W + 6)          ; LD does not touch the flags, so the
        SRL     A                       ; carry runs the length of the number
        LD      (MCD_W + 6), A
        LD      A, (MCD_W + 5)
        RRA
        LD      (MCD_W + 5), A
        LD      A, (MCD_W + 4)
        RRA
        LD      (MCD_W + 4), A
        LD      A, (MCD_W + 3)
        RRA
        LD      (MCD_W + 3), A
        LD      A, (MCD_W + 2)
        RRA
        LD      (MCD_W + 2), A
        LD      A, (MCD_W + 1)
        RRA
        LD      (MCD_W + 1), A
        LD      A, (MCD_W + 0)
        RRA
        LD      (MCD_W + 0), A
        DJNZ    MCD_M2I_SH

        LD      HL, (MCD_EXP)           ; byte 6 is the exponent's low nibble
        LD      A, L                    ; over the mantissa's top four bits
        AND     00Fh
        RRCA
        RRCA
        RRCA
        RRCA
        LD      C, A
        LD      A, (MCD_W + 6)          ; its high nibble is zero after the
        OR      C                       ; shift, so this is a plain OR
        LD      (MCD_W + 6), A

        LD      A, L                    ; and byte 7 is the sign over the rest
        RRCA
        RRCA
        RRCA
        RRCA
        AND     00Fh
        LD      C, A
        LD      A, H
        RLCA
        RLCA
        RLCA
        RLCA
        AND     070h
        OR      C
        LD      C, A
        LD      A, (MCD_SGN)
        OR      C
        LD      (MCD_W + 7), A
        JR      MCD_COPYOUT

MCD_M2I_ZERO:
        LD      B, 8                    ; an IEEE zero is eight zero bytes
MCD_M2I_Z1:
        XOR     A
        LD      (DE), A
        INC     DE
        DJNZ    MCD_M2I_Z1
        RET

; The work area back out to the caller's buffer, which is still in DE.
MCD_COPYOUT:
        LD      HL, MCD_W
        LD      BC, 8
        LDIR
        RET

; ----------------------------------------------------------------------------
; MCD_I2M - IEEE double at HL to MBF64 at DE.
;
; Exact: MBF has three mantissa bits spare. What it does not have is IEEE's
; range, so a number too large saturates to the largest MBF and one too small,
; a denormal included, answers zero. Either latches MCD_ERR_RANGE. An infinity
; or a NaN has no MBF form at all and saturates, which is the least wrong of
; the available answers.
; ----------------------------------------------------------------------------
MBF64_FROM_IEEE:
MCD_I2M:
        PUSH    DE
        LD      DE, MCD_W
        LD      BC, 8
        LDIR
        POP     DE

        LD      A, (MCD_W + 7)
        AND     080h
        LD      (MCD_SGN), A

        LD      A, (MCD_W + 7)          ; the 11-bit exponent out of bytes 7-6
        AND     07Fh
        LD      L, A
        LD      H, 0
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        ADD     HL, HL
        LD      A, (MCD_W + 6)
        RRCA
        RRCA
        RRCA
        RRCA
        AND     00Fh
        OR      L
        LD      L, A

        LD      A, H                    ; an exponent of zero is either a true
        OR      L                        ; zero, which MBF has, or a denormal,
        JR      NZ, MCD_I2M_RANGE        ; which it has not
        LD      HL, MCD_W               ; so look at the mantissa to tell them
        LD      B, 7                    ; apart: all zero and it is a zero
MCD_I2M_Z0:
        LD      A, (HL)
        OR      A
        JR      NZ, MCD_I2M_SMALL       ; a denormal, and out of range
        INC     HL
        DJNZ    MCD_I2M_Z0
        LD      A, (MCD_W + 6)          ; byte 6's low nibble is mantissa too
        AND     00Fh
        JR      NZ, MCD_I2M_SMALL
        JP      MCD_I2M_ZEROOK
MCD_I2M_RANGE:
        LD      BC, 894                 ; the same 1023 - 128 - 1, back again
        OR      A
        SBC     HL, BC
        JR      C, MCD_I2M_SMALL
        LD      A, H
        OR      A
        JR      NZ, MCD_I2M_BIG         ; past 255, infinities and NaNs with it
        LD      A, L
        OR      A
        JR      Z, MCD_I2M_SMALL
        LD      (MCD_W + 7), A          ; the MBF exponent, in its place already

        LD      A, (MCD_W + 6)          ; the implicit 1 back, at bit 52
        AND     00Fh
        OR      010h
        LD      (MCD_W + 6), A

        LD      B, 3                    ; the mantissa, three bits left
MCD_I2M_SH:
        LD      A, (MCD_W + 0)
        ADD     A, A
        LD      (MCD_W + 0), A
        LD      A, (MCD_W + 1)
        ADC     A, A
        LD      (MCD_W + 1), A
        LD      A, (MCD_W + 2)
        ADC     A, A
        LD      (MCD_W + 2), A
        LD      A, (MCD_W + 3)
        ADC     A, A
        LD      (MCD_W + 3), A
        LD      A, (MCD_W + 4)
        ADC     A, A
        LD      (MCD_W + 4), A
        LD      A, (MCD_W + 5)
        ADC     A, A
        LD      (MCD_W + 5), A
        LD      A, (MCD_W + 6)
        ADC     A, A
        LD      (MCD_W + 6), A
        DJNZ    MCD_I2M_SH

        LD      A, (MCD_W + 6)          ; that implicit 1 is now bit 55, which
        AND     07Fh                    ; is where the sign lives
        LD      C, A
        LD      A, (MCD_SGN)
        OR      C
        LD      (MCD_W + 6), A
        JP      MCD_COPYOUT

MCD_I2M_SMALL:
        LD      A, MCD_ERR_RANGE
        LD      (___mc68882_errno), A
MCD_I2M_ZEROOK:
        LD      B, 8
MCD_I2M_S1:
        XOR     A
        LD      (DE), A
        INC     DE
        DJNZ    MCD_I2M_S1
        RET

MCD_I2M_BIG:
        LD      A, MCD_ERR_RANGE
        LD      (___mc68882_errno), A
        LD      B, 6                    ; the largest MBF: every mantissa bit
MCD_I2M_B1:                             ; set and the exponent at its top
        LD      A, 0FFh
        LD      (DE), A
        INC     DE
        DJNZ    MCD_I2M_B1
        LD      A, (MCD_SGN)
        OR      07Fh
        LD      (DE), A
        INC     DE
        LD      A, 0FFh
        LD      (DE), A
        RET


; ============================================================================
; The binary operations.
;
; On entry the right operand is in FA and the left is on the stack above both
; return addresses, which is what the compiler's l_f64_dldpsh put there. The
; operation has to drop it and leave the result in FA.
; ============================================================================

; ----------------------------------------------------------------------------
; MCD_FETCH - both operands converted into the IEEE staging buffers, and the
; left one taken off the stack with both return addresses kept in order.
; ----------------------------------------------------------------------------
MCD_FETCH:
        LD      HL, ___mbf64_FA
        LD      DE, MCD_RIGHT
        CALL    MCD_M2I
        LD      HL, 4                   ; past the return into the binding and
        ADD     HL, SP                  ; the one into the C code
        LD      DE, MCD_LEFT
        CALL    MCD_M2I
        POP     BC                      ; return into the binding
        POP     DE                      ; the C caller's return
        LD      HL, 8
        ADD     HL, SP
        LD      SP, HL
        PUSH    DE
        PUSH    BC
        RET

; MCD_SETUP - left into FP0, right into FP1. Carry set on a driver error.
MCD_SETUP:
        LD      HL, MCD_LEFT
        LD      DE, CMD_LD_D0
        LD      C, DOUBLE_BYTE_LEN
        CALL    FPU_FAST_LOAD_I
        RET     C
        LD      HL, MCD_RIGHT
        LD      DE, CMD_LD_D1
        LD      C, DOUBLE_BYTE_LEN
        JP      FPU_FAST_LOAD_I

l_f64_add:
        CALL    MCD_FETCH
        LD      BC, CMD_ADD_RR
        JR      MCD_BINOP
l_f64_sub:
        CALL    MCD_FETCH
        LD      BC, CMD_SUB_RR
        JR      MCD_BINOP
l_f64_mul:
        CALL    MCD_FETCH
        LD      BC, CMD_MUL_RR
        JR      MCD_BINOP
l_f64_div:
        CALL    MCD_FETCH
        LD      BC, CMD_DIV_RR
MCD_BINOP:
        LD      (MCD_CMD), BC
        CALL    FPU_LOCK_GET
        JR      C, MCD_B_ERR
        CALL    MCD_SETUP
        JR      C, MCD_B_UNLOCK
        LD      DE, (MCD_CMD)
        CALL    FPU_OP_RR_I
        JR      C, MCD_B_UNLOCK
        LD      HL, MCD_LEFT            ; the left buffer is free again
        LD      DE, CMD_ST_D0
        LD      C, DOUBLE_BYTE_LEN
        CALL    FPU_FAST_STORE_I
        JR      C, MCD_B_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, MCD_LEFT
        LD      DE, ___mbf64_FA
        JP      MCD_I2M
MCD_B_UNLOCK:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCD_B_ERR:
        LD      (___mc68882_errno), A
        JP      MCD_FA_ZERO

; ============================================================================
; The comparisons. FCMP leaves the condition codes from left - right and the
; predicate turns them into 1 or 0. sccz80 wants the answer in HL and also in
; the carry flag, which is what l_f64_yes and l_f64_no are for.
; ============================================================================
l_f64_eq:
        CALL    MCD_FETCH
        LD      A, PRED_EQ
        JR      MCD_CMP
l_f64_ne:
        CALL    MCD_FETCH
        LD      A, PRED_NE
        JR      MCD_CMP
l_f64_lt:
        CALL    MCD_FETCH
        LD      A, PRED_OLT
        JR      MCD_CMP
l_f64_le:
        CALL    MCD_FETCH
        LD      A, PRED_OLE
        JR      MCD_CMP
l_f64_gt:
        CALL    MCD_FETCH
        LD      A, PRED_OGT
        JR      MCD_CMP
l_f64_ge:
        CALL    MCD_FETCH
        LD      A, PRED_OGE
MCD_CMP:
        LD      (MCD_PRED), A           ; A does not survive FPU_LOCK_GET
        CALL    FPU_LOCK_GET
        JR      C, MCD_C_ERR
        CALL    MCD_SETUP
        JR      C, MCD_C_UNLOCK
        LD      DE, CMD_CMP_RR
        CALL    FPU_OP_RR_I
        JR      C, MCD_C_UNLOCK
        LD      A, (MCD_PRED)
        LD      L, A
        CALL    FPU_TEST_COND_I
        JR      C, MCD_C_UNLOCK
        LD      (MCD_PRED), A
        CALL    FPU_LOCK_PUT
        LD      A, (MCD_PRED)
        OR      A
        JR      Z, l_f64_no
        JR      l_f64_yes
MCD_C_UNLOCK:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCD_C_ERR:
        LD      (___mc68882_errno), A
        JR      l_f64_no

l_f64_yes:
        LD      HL, 1
        SCF
        RET
l_f64_no:
        LD      HL, 0
        AND     A
        RET

; ============================================================================
; Moving values about. None of this needs the chip: the bytes are MBF in
; memory, on the stack and in the accumulator alike, so these are copies.
; ============================================================================
l_f64_load:
        LD      DE, ___mbf64_FA
        LD      BC, 8
        LDIR
        RET

; Also known as dstore, which is what scanf calls, and which overrides the one
; in z80_crt0s.lib.
l_f64_store:
dstore:
        LD      DE, ___mbf64_FA
        LD      BC, 8
        EX      DE, HL
        LDIR
        EX      DE, HL
        RET

; The accumulator goes on the stack UNDER the return addresses, because the
; compiler has already put those there and still needs them. Written out three
; times rather than shared, which is what z88dk's own bindings do: a shared
; version would have to move its own return address out of the way as well,
; and IX and IY both belong to the caller.
l_f64_dldpsh:
        LD      DE, ___mbf64_FA
        LD      BC, 8
        LDIR
l_f64_dpush:
        POP     DE                      ; under one return address
        LD      HL, (___mbf64_FA + 6)
        PUSH    HL
        LD      HL, (___mbf64_FA + 4)
        PUSH    HL
        LD      HL, (___mbf64_FA + 2)
        PUSH    HL
        LD      HL, (___mbf64_FA + 0)
        PUSH    HL
        EX      DE, HL
        JP      (HL)
l_f64_dpush2:
        POP     DE                      ; under two
        POP     BC
        LD      HL, (___mbf64_FA + 6)
        PUSH    HL
        LD      HL, (___mbf64_FA + 4)
        PUSH    HL
        LD      HL, (___mbf64_FA + 2)
        PUSH    HL
        LD      HL, (___mbf64_FA + 0)
        PUSH    HL
        PUSH    BC
        EX      DE, HL
        JP      (HL)
l_f64_dpush3:
        POP     DE                      ; under three
        POP     BC
        POP     AF
        LD      HL, (___mbf64_FA + 6)
        PUSH    HL
        LD      HL, (___mbf64_FA + 4)
        PUSH    HL
        LD      HL, (___mbf64_FA + 2)
        PUSH    HL
        LD      HL, (___mbf64_FA + 0)
        PUSH    HL
        PUSH    AF
        PUSH    BC
        EX      DE, HL
        JP      (HL)

l_f64_swap:
        LD      HL, 2
        ADD     HL, SP
        LD      DE, ___mbf64_FA
        LD      B, 8
MCD_SW1:
        LD      C, (HL)
        LD      A, (DE)
        LD      (HL), A
        LD      A, C
        LD      (DE), A
        INC     HL
        INC     DE
        DJNZ    MCD_SW1
        RET

l_f64_negate:
        LD      HL, ___mbf64_FA + 7     ; a zero stays zero: flipping the sign
        LD      A, (HL)                 ; of one would make a number out of it
        OR      A
        RET     Z
        LD      HL, ___mbf64_FA + 6
        LD      A, (HL)
        XOR     080h
        LD      (HL), A
        RET

MCD_FA_ZERO:
        XOR     A
        LD      HL, ___mbf64_FA
        LD      B, 8
MCD_FZ1:
        LD      (HL), A
        INC     HL
        DJNZ    MCD_FZ1
        RET

; ============================================================================
; Integers in and out. These stay on the Z180 on purpose.
;
; Going out, C requires truncation toward zero and the chip rounds to nearest
; until the FPCR says otherwise, which is F10; the shift below truncates for
; free. Going in, a 16 or 32 bit integer normalises in a handful of shifts.
; Either way the chip would cost two transfers and a command to do the same
; job, so there is nothing to win by asking it.
;
; Adapted from z88dk's own mbf64 bindings, which work on these bytes directly
; and are correct; what they cannot do is the arithmetic, because that is the
; part that needs the ROM this machine has not got.
; ============================================================================
l_f64_uchar2f:
l_f64_uint2f:
        LD      C, 0
        JR      MCD_I2F
l_f64_schar2f:
l_f64_sint2f:
        LD      C, 0
        BIT     7, H
        JR      Z, MCD_I2F
        CALL    MCD_NEGHL
        LD      C, 080h
MCD_I2F:
        LD      B, 080h + 16
        LD      A, H
        OR      L
        JP      Z, MCD_FA_ZERO
MCD_I2F_1:
        BIT     7, H
        JR      NZ, MCD_I2F_2
        ADD     HL, HL
        DEC     B
        JR      MCD_I2F_1
MCD_I2F_2:
        LD      A, H
        AND     07Fh                    ; the leading 1 is implicit, and the
        OR      C                       ; sign goes where it was
        LD      H, A
        LD      (___mbf64_FA + 5), HL
        LD      HL, 0
        LD      (___mbf64_FA + 0), HL
        LD      (___mbf64_FA + 2), HL
        LD      A, 0
        LD      (___mbf64_FA + 4), A
        LD      A, B
        LD      (___mbf64_FA + 7), A
        RET

MCD_NEGHL:
        LD      A, H
        CPL
        LD      H, A
        LD      A, L
        CPL
        LD      L, A
        INC     HL
        RET

; 32-bit in: DEHL, D the top byte.
l_f64_ulong2f:
        LD      C, 0
        JR      MCD_L2F
l_f64_slong2f:
        LD      C, 0
        BIT     7, D
        JR      Z, MCD_L2F
        CALL    MCD_NEGDEHL
        LD      C, 080h
MCD_L2F:
        LD      B, 080h + 32
        LD      A, D
        OR      E
        OR      H
        OR      L
        JP      Z, MCD_FA_ZERO
MCD_L2F_1:
        BIT     7, D
        JR      NZ, MCD_L2F_2
        ADD     HL, HL
        RL      E
        RL      D
        DEC     B
        JR      MCD_L2F_1
MCD_L2F_2:
        LD      A, D
        AND     07Fh
        OR      C
        LD      D, A
        LD      (___mbf64_FA + 5), DE   ; the top two bytes of the mantissa
        LD      (___mbf64_FA + 3), HL   ; and the two below them
        LD      HL, 0
        LD      (___mbf64_FA + 0), HL
        LD      A, 0
        LD      (___mbf64_FA + 2), A
        LD      A, B
        LD      (___mbf64_FA + 7), A
        RET

MCD_NEGDEHL:
        LD      A, H
        CPL
        LD      H, A
        LD      A, L
        CPL
        LD      L, A
        LD      A, D
        CPL
        LD      D, A
        LD      A, E
        CPL
        LD      E, A
        INC     L
        RET     NZ
        INC     H
        RET     NZ
        INC     E
        RET     NZ
        INC     D
        RET

; Out: DEHL, truncated toward zero, zero if it will not fit.
l_f64_f2sint:
l_f64_f2uint:
l_f64_f2slong:
l_f64_f2ulong:
        LD      HL, 0
        LD      DE, 0
        LD      A, (___mbf64_FA + 7)
        AND     A
        RET     Z
        CP      080h + 32
        RET     NC                      ; too big to be an answer
        LD      DE, (___mbf64_FA + 5)
        LD      HL, (___mbf64_FA + 3)
        LD      C, D                    ; the sign, before it is overwritten
        SET     7, D                    ; and the implicit 1 back in its place
MCD_F2I_1:
        SRL     D
        RR      E
        RR      H
        RR      L
        INC     A
        CP      080h + 32
        JR      NZ, MCD_F2I_1
        RL      C
        RET     NC
        JP      MCD_NEGDEHL

; ============================================================================
; The one-instruction maths. Every one is a single MC68882 opmode applied to
; FP0 in place: no polynomial and no table. The argument arrives in FA and the
; answer goes back there, which is the 64-bit convention; there is no fastcall
; form, because with eight bytes there is nothing to pass it in.
;
; Not here: pow, which is exp(y * log x) with the zero and negative cases to
; get right, and floor and ceil, which need the rounding mode set in the FPCR
; first. Same three as the 32-bit backend, same reasons.
; ============================================================================
sqrt:
        LD      A, OPM_FSQRT
        JR      MCD_UNARY
sin:
        LD      A, OPM_FSIN
        JR      MCD_UNARY
cos:
        LD      A, OPM_FCOS
        JR      MCD_UNARY
tan:
        LD      A, OPM_FTAN
        JR      MCD_UNARY
atan:
        LD      A, OPM_FATAN
        JR      MCD_UNARY
asin:
        LD      A, OPM_FASIN
        JR      MCD_UNARY
acos:
        LD      A, OPM_FACOS
        JR      MCD_UNARY
exp:
        LD      A, OPM_FETOX
        JR      MCD_UNARY
log:
        LD      A, OPM_FLOGN
        JR      MCD_UNARY
log10:
        LD      A, OPM_FLOG10
        JR      MCD_UNARY
log2:
        LD      A, OPM_FLOG2
        JR      MCD_UNARY
sinh:
        LD      A, OPM_FSINH
        JR      MCD_UNARY
cosh:
        LD      A, OPM_FCOSH
        JR      MCD_UNARY
tanh:
        LD      A, OPM_FTANH
        JR      MCD_UNARY
exp2:
        LD      A, OPM_FTWOTOX
        JR      MCD_UNARY
exp10:
        LD      A, OPM_FTENTOX
        JR      MCD_UNARY

; fabs does not need the chip at all: clear one bit.
fabs:
        LD      HL, ___mbf64_FA + 6
        LD      A, (HL)
        AND     07Fh
        LD      (HL), A
        RET

        defc    _sqrt  = sqrt
        defc    _sin   = sin
        defc    _cos   = cos
        defc    _tan   = tan
        defc    _atan  = atan
        defc    _asin  = asin
        defc    _acos  = acos
        defc    _exp   = exp
        defc    _log   = log
        defc    _log10 = log10
        defc    _log2  = log2
        defc    _sinh  = sinh
        defc    _cosh  = cosh
        defc    _tanh  = tanh
        defc    _exp2  = exp2
        defc    _exp10 = exp10
        defc    _fabs  = fabs

MCD_UNARY:
        LD      (MCD_OPM), A
        LD      HL, ___mbf64_FA
        LD      DE, MCD_LEFT
        CALL    MCD_M2I
        CALL    FPU_LOCK_GET
        JP      C, MCD_U_ERR
        LD      HL, MCD_LEFT
        LD      DE, CMD_LD_D0
        LD      C, DOUBLE_BYTE_LEN
        CALL    FPU_FAST_LOAD_I
        JR      C, MCD_U_UNLOCK
        LD      A, (MCD_OPM)
        LD      E, A
        LD      D, 0                    ; FP0 to FP0
        CALL    FPU_OP_RR_I
        JR      C, MCD_U_UNLOCK
        LD      HL, MCD_LEFT
        LD      DE, CMD_ST_D0
        LD      C, DOUBLE_BYTE_LEN
        CALL    FPU_FAST_STORE_I
        JR      C, MCD_U_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, MCD_LEFT
        LD      DE, ___mbf64_FA
        JP      MCD_I2M
MCD_U_UNLOCK:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCD_U_ERR:
        LD      (___mc68882_errno), A
        JP      MCD_FA_ZERO

; ----------------------------------------------------------------------------
        SECTION bss_compiler
___mbf64_FA:            DEFS    8       ; the compiler's floating accumulator
MCD_LEFT:               DEFS    8       ; and the IEEE staging buffers
MCD_RIGHT:              DEFS    8
MCD_W:                  DEFS    8       ; both conversions work in here
MCD_EXP:                DEFS    2
MCD_SGN:                DEFS    1
MCD_PRED:               DEFS    1
MCD_OPM:                DEFS    1
MCD_CMD:                DEFS    2
___mc68882_errno:       DEFS    1

; ============================================================================
; mc68882_f32.asm - z88dk sccz80 float backend on the MC68882
; ============================================================================
; Decision D15: 32-bit single precision, which is the MC68882's own format, so
; numbers cross to the chip byte for byte with no conversion. The compiler has
; no IEEE 64-bit mode; its 64-bit mode writes Microsoft Binary Format, which
; measured 792 T-states a number to convert. 64-bit gets revisited once this
; one has real figures on the board.
;
; It replaces z88dk's `math32`. The compiler emits the same `l_f32_*` calls
; whatever provides them, so nothing in the compiler changes:
;
;   zcc +cpm -Cc-fp-mode=ieee -pragma-define:CLIB_32BIT_FLOATS=1 \
;            prog.c mc68882_f32.asm -o prog
;
; The sccz80 convention, read off the code the compiler generates:
;
;   binary op    DEHL = the right operand; the left sits on the stack just
;                above the return address, 4 bytes little endian. The result
;                comes back in DEHL and the binding drops the stack operand.
;   comparison   the same going in; HL = 1 for true, 0 for false.
;   IX           belongs to the caller. The driver preserves IX and IY, and
;                nothing here uses them.
;
; Underneath is software/driver/mc68882.z80, used only through
; the entry points its own header documents, so the signed driver is untouched.
;
; Each operation takes the FPU lock once and moves its operands through the
; driver's FPU_FAST_LOAD_I and FPU_FAST_STORE_I, with the command words built
; here at assembly time. The figures are in docs/performance.md.
;
; Errors: an sccz80 float operation has nowhere to report one, so the driver's
; code is latched in ___mc68882_errno for C to read through fpu_errno(). A
; failed operation answers zero.
; ============================================================================

        SECTION code_compiler

        PUBLIC  l_f32_add, l_f32_sub, l_f32_mul, l_f32_div
        PUBLIC  l_f32_eq, l_f32_ne, l_f32_lt, l_f32_le, l_f32_gt, l_f32_ge
        PUBLIC  l_f32_sint2f, l_f32_uint2f, l_f32_slong2f, l_f32_ulong2f
        PUBLIC  l_f32_schar2f, l_f32_uchar2f
        PUBLIC  l_f32_f2sint, l_f32_f2uint, l_f32_f2slong, l_f32_f2ulong
        PUBLIC  l_f32_f2long, l_f32_swap
        PUBLIC  _fpu_start, _fpu_errno
        PUBLIC  sqrt, sqrt_fastcall, _sqrt, _sqrtf, _sqrt_fastcall
        PUBLIC  sin, sin_fastcall, _sin, _sinf, _sin_fastcall
        PUBLIC  cos, cos_fastcall, _cos, _cosf, _cos_fastcall
        PUBLIC  tan, tan_fastcall, _tan, _tanf, _tan_fastcall
        PUBLIC  atan, atan_fastcall, _atan, _atanf, _atan_fastcall
        PUBLIC  exp, exp_fastcall, _exp, _expf, _exp_fastcall
        PUBLIC  log, log_fastcall, _log, _logf, _log_fastcall
        PUBLIC  log10, log10_fastcall, _log10, _log10f, _log10_fastcall
        PUBLIC  log2, log2_fastcall, _log2, _log2f, _log2_fastcall
        PUBLIC  fabs, fabs_fastcall, _fabs, _fabsf, _fabs_fastcall
        PUBLIC  asin, asin_fastcall, _asin, _asinf, _asin_fastcall
        PUBLIC  acos, acos_fastcall, _acos, _acosf, _acos_fastcall
        PUBLIC  sinh, sinh_fastcall, _sinh, _sinhf, _sinh_fastcall
        PUBLIC  cosh, cosh_fastcall, _cosh, _coshf, _cosh_fastcall
        PUBLIC  tanh, tanh_fastcall, _tanh, _tanhf, _tanh_fastcall
        PUBLIC  exp2, exp2_fastcall, _exp2, _exp2f, _exp2_fastcall
        PUBLIC  exp10, exp10_fastcall, _exp10, _exp10f, _exp10_fastcall
        INCLUDE "mc68882.z80"

; Register to register, source FP1 into destination FP0: opclass 000,
; source register in bits 12-10, destination in bits 9-7, opmode in bits 6-0.
CMD_ADD_RR      EQU     00422h          ; FP0 = FP0 + FP1
CMD_SUB_RR      EQU     00428h          ; FP0 = FP0 - FP1
CMD_MUL_RR      EQU     00423h          ; FP0 = FP0 * FP1
CMD_DIV_RR      EQU     00420h          ; FP0 = FP0 / FP1
CMD_CMP_RR      EQU     00438h          ; condition codes from FP0 - FP1

; Transfer commands, prebuilt for FPU_FAST_LOAD_I and FPU_FAST_STORE_I:
; opclass 010 in for a load and 011 out for a store, format in bits 12-10,
; destination register in bits 9-7, FMOVE in the opmode.
CMD_LD_S0       EQU     04400h          ; FMOVE.S <ea>, FP0
CMD_LD_S1       EQU     04480h          ; FMOVE.S <ea>, FP1
CMD_ST_S0       EQU     06400h          ; FMOVE.S FP0, <ea>
CMD_LD_L0       EQU     04000h          ; FMOVE.L <ea>, FP0
CMD_ST_L0       EQU     06000h          ; FMOVE.L FP0, <ea>
CMD_LD_W0       EQU     05000h          ; FMOVE.W <ea>, FP0
CMD_ST_W0       EQU     07000h          ; FMOVE.W FP0, <ea>

; ----------------------------------------------------------------------------
; fpu_start() - point the driver at the card and reset it. C calls this once
; before any floating point. Returns 0 if the FPU answered, else the error.
; ----------------------------------------------------------------------------
_fpu_start:
        LD      A, 040h
        CALL    FPU_SET_BASE
        JR      C, MCF_ST_BAD
        CALL    FPU_INIT
        JR      C, MCF_ST_BAD
        LD      HL, 0
        RET
MCF_ST_BAD:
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

; ----------------------------------------------------------------------------
; MCF_FETCH - common entry work for every binary binding.
;
; On entry DEHL holds the right operand and the stack is
;       SP+0    return into the binding
;       SP+2    the C caller's return
;       SP+4    the left operand, 4 bytes little endian
;
; It stows both operands and drops the left one from the stack.
; ----------------------------------------------------------------------------
MCF_FETCH:
        LD      (MCF_RIGHT + 0), HL
        LD      (MCF_RIGHT + 2), DE
        POP     BC                      ; return into the binding
        POP     DE                      ; the C caller's return
        POP     HL
        LD      (MCF_LEFT + 0), HL
        POP     HL
        LD      (MCF_LEFT + 2), HL
        PUSH    DE                      ; the C caller's return goes back
        PUSH    BC
        RET

; ----------------------------------------------------------------------------
; MCF_SETUP - left into FP0, right into FP1. Carry set on a driver error.
; ----------------------------------------------------------------------------
MCF_SETUP:
        LD      HL, MCF_LEFT
        LD      DE, CMD_LD_S0
        LD      C, 4
        CALL    FPU_FAST_LOAD_I
        RET     C
        LD      HL, MCF_RIGHT
        LD      DE, CMD_LD_S1
        LD      C, 4
        JP      FPU_FAST_LOAD_I

; ----------------------------------------------------------------------------
; Binary arithmetic. BC carries the command word in.
; ----------------------------------------------------------------------------
l_f32_add:
        CALL    MCF_FETCH
        LD      BC, CMD_ADD_RR
        JR      MCF_BINOP
l_f32_sub:
        CALL    MCF_FETCH
        LD      BC, CMD_SUB_RR
        JR      MCF_BINOP
l_f32_mul:
        CALL    MCF_FETCH
        LD      BC, CMD_MUL_RR
        JR      MCF_BINOP
l_f32_div:
        CALL    MCF_FETCH
        LD      BC, CMD_DIV_RR
MCF_BINOP:
        LD      (MCF_CMD), BC           ; B is about to become a format
        CALL    FPU_LOCK_GET
        JR      C, MCF_B_ERR
        CALL    MCF_SETUP
        JR      C, MCF_B_UNLOCK
        LD      DE, (MCF_CMD)
        CALL    FPU_OP_RR_I
        JR      C, MCF_B_UNLOCK
        LD      HL, MCF_RESULT
        LD      DE, CMD_ST_S0
        LD      C, 4
        CALL    FPU_FAST_STORE_I
        JR      C, MCF_B_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, (MCF_RESULT + 0)
        LD      DE, (MCF_RESULT + 2)
        RET
MCF_B_UNLOCK:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCF_B_ERR:
        LD      (___mc68882_errno), A
        LD      HL, 0
        LD      D, H
        LD      E, L
        RET

; ----------------------------------------------------------------------------
; Comparisons. FCMP leaves the condition codes from left - right, then the
; predicate turns them into 1 or 0.
; ----------------------------------------------------------------------------
l_f32_eq:
        CALL    MCF_FETCH
        LD      A, PRED_EQ
        JR      MCF_CMP
l_f32_ne:
        CALL    MCF_FETCH
        LD      A, PRED_NE
        JR      MCF_CMP
l_f32_lt:
        CALL    MCF_FETCH
        LD      A, PRED_OLT
        JR      MCF_CMP
l_f32_le:
        CALL    MCF_FETCH
        LD      A, PRED_OLE
        JR      MCF_CMP
l_f32_gt:
        CALL    MCF_FETCH
        LD      A, PRED_OGT
        JR      MCF_CMP
l_f32_ge:
        CALL    MCF_FETCH
        LD      A, PRED_OGE
MCF_CMP:
        LD      (MCF_PRED), A           ; A does not survive FPU_LOCK_GET
        CALL    FPU_LOCK_GET
        JR      C, MCF_C_ERR2
        CALL    MCF_SETUP
        JR      C, MCF_C_UNLOCK2
        LD      DE, CMD_CMP_RR
        CALL    FPU_OP_RR_I
        JR      C, MCF_C_UNLOCK2
        LD      A, (MCF_PRED)
        LD      L, A                    ; the internal entry wants it in L
        CALL    FPU_TEST_COND_I
        JR      C, MCF_C_UNLOCK2
        LD      L, A
        LD      H, 0
        JP      FPU_LOCK_PUT            ; leaves HL alone, and returns
MCF_C_UNLOCK2:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCF_C_ERR2:
        LD      (___mc68882_errno), A
        LD      HL, 0
        RET

; ----------------------------------------------------------------------------
; Integer conversions, done by the chip. The driver takes the format as a
; number, so the integer goes in as FMT_WORD or FMT_LONG and comes back out
; as FMT_SINGLE, and the other way round.
; ----------------------------------------------------------------------------
; A = the source format, HL -> the integer. Exit: DEHL = the float.
MCF_I2F:
        CALL    FPU_LOCK_GET            ; BC, DE and HL all survive this
        JP      C, MCF_I_ERR
        CALL    FPU_FAST_LOAD_I
        JP      C, MCF_I_UNLOCK
        LD      HL, MCF_RESULT
        LD      DE, CMD_ST_S0
        LD      C, 4
        CALL    FPU_FAST_STORE_I
        JP      C, MCF_I_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, (MCF_RESULT + 0)
        LD      DE, (MCF_RESULT + 2)
        RET
MCF_I_UNLOCK:
        PUSH    AF
        CALL    FPU_LOCK_PUT
        POP     AF
MCF_I_ERR:
        LD      (___mc68882_errno), A
        LD      HL, 0
        LD      D, H
        LD      E, L
        RET

l_f32_sint2f:                           ; HL = signed int
        LD      (MCF_INT), HL
        LD      HL, MCF_INT
        LD      DE, CMD_LD_W0
        LD      C, 2
        JP      MCF_I2F

l_f32_schar2f:                          ; L = signed char
        LD      H, 0
        BIT     7, L
        JR      Z, MCF_SC
        DEC     H                       ; sign extend to a word
MCF_SC:
        LD      (MCF_INT), HL
        LD      HL, MCF_INT
        LD      DE, CMD_LD_W0
        LD      C, 2
        JP      MCF_I2F

l_f32_uchar2f:                          ; L = unsigned char
        LD      H, 0
        LD      (MCF_INT), HL
        LD      HL, MCF_INT
        LD      DE, CMD_LD_W0
        LD      C, 2
        JP      MCF_I2F

l_f32_uint2f:                           ; HL = unsigned int, so widen to long
        LD      (MCF_INT + 0), HL
        LD      HL, 0
        LD      (MCF_INT + 2), HL
        LD      HL, MCF_INT
        LD      DE, CMD_LD_L0
        LD      C, 4
        JP      MCF_I2F

l_f32_slong2f:                          ; DEHL = signed long
        LD      (MCF_INT + 0), HL
        LD      (MCF_INT + 2), DE
        LD      HL, MCF_INT
        LD      DE, CMD_LD_L0
        LD      C, 4
        JP      MCF_I2F

l_f32_ulong2f:                          ; DEHL = unsigned long
        LD      (MCF_INT + 0), HL
        LD      (MCF_INT + 2), DE
        BIT     7, D
        JR      NZ, MCF_UL_BIG
        LD      HL, MCF_INT
        LD      DE, CMD_LD_L0
        LD      C, 4
        JP      MCF_I2F
MCF_UL_BIG:
        ; Above 2^31 a long word is negative to the chip, so halve it, convert,
        ; and double the answer. The low bit is lost, which costs nothing: a
        ; single precision float has no room for it at this magnitude.
        SRL     D
        RR      E
        RR      H
        RR      L
        LD      (MCF_INT + 0), HL
        LD      (MCF_INT + 2), DE
        CALL    FPU_LOCK_GET
        JP      C, MCF_I_ERR
        LD      HL, MCF_INT
        LD      DE, CMD_LD_L0
        LD      C, 4
        CALL    FPU_FAST_LOAD_I
        JP      C, MCF_I_UNLOCK
        LD      HL, MCF_TWO
        LD      DE, CMD_LD_S1
        LD      C, 4
        CALL    FPU_FAST_LOAD_I
        JP      C, MCF_I_UNLOCK
        LD      DE, CMD_MUL_RR
        CALL    FPU_OP_RR_I
        JP      C, MCF_I_UNLOCK
        LD      HL, MCF_RESULT
        LD      DE, CMD_ST_S0
        LD      C, 4
        CALL    FPU_FAST_STORE_I
        JP      C, MCF_I_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, (MCF_RESULT + 0)
        LD      DE, (MCF_RESULT + 2)
        RET

; A = the destination format. Entry: DEHL = the float.
MCF_F2I:
        LD      (MCF_FBUF + 0), HL
        LD      (MCF_FBUF + 2), DE
        LD      DE, (MCF_TMPC)
        LD      (MCF_CMD), DE           ; the store command the caller picked
        LD      (MCF_LEN), A
        CALL    FPU_LOCK_GET
        JP      C, MCF_I_ERR
        LD      HL, MCF_FBUF
        LD      DE, CMD_LD_S0
        LD      C, 4
        CALL    FPU_FAST_LOAD_I
        JP      C, MCF_I_UNLOCK
        LD      HL, MCF_INT
        LD      DE, (MCF_CMD)
        LD      A, (MCF_LEN)
        LD      C, A
        CALL    FPU_FAST_STORE_I
        JP      C, MCF_I_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, (MCF_INT + 0)
        LD      DE, (MCF_INT + 2)
        RET

l_f32_f2sint:
l_f32_f2uint:
        PUSH    HL
        LD      HL, CMD_ST_W0
        LD      (MCF_TMPC), HL
        POP     HL
        LD      A, 2
        JP      MCF_F2I

l_f32_f2long:
l_f32_f2slong:
l_f32_f2ulong:
        PUSH    HL
        LD      HL, CMD_ST_L0
        LD      (MCF_TMPC), HL
        POP     HL
        LD      A, 4
        JP      MCF_F2I

; ----------------------------------------------------------------------------
; The one-instruction maths. Every one of these is a single MC68882 opmode
; applied to FP0 in place, so the chip does the whole job: no polynomial, no
; table. Entry and exit are z88dk fastcall, DEHL in and DEHL out.
;
; Not here yet, and each needs more than one instruction: pow, which is
; exp(y * log x) with the zero and negative cases to get right, and floor and
; ceil, which need the rounding mode set in FPCR before FINT.
; ----------------------------------------------------------------------------
; The opmodes live in the driver's constant block, which is their one home.

sqrt_fastcall:
        LD      A, OPM_FSQRT
        JP      MCF_UNARY
sqrt:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FSQRT
        JP      MCF_UNARY
        defc    _sqrt = sqrt
        defc    _sqrtf = sqrt
        defc    _sqrt_fastcall = sqrt_fastcall

sin_fastcall:
        LD      A, OPM_FSIN
        JP      MCF_UNARY
sin:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FSIN
        JP      MCF_UNARY
        defc    _sin = sin
        defc    _sinf = sin
        defc    _sin_fastcall = sin_fastcall

cos_fastcall:
        LD      A, OPM_FCOS
        JP      MCF_UNARY
cos:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FCOS
        JP      MCF_UNARY
        defc    _cos = cos
        defc    _cosf = cos
        defc    _cos_fastcall = cos_fastcall

tan_fastcall:
        LD      A, OPM_FTAN
        JP      MCF_UNARY
tan:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FTAN
        JP      MCF_UNARY
        defc    _tan = tan
        defc    _tanf = tan
        defc    _tan_fastcall = tan_fastcall

atan_fastcall:
        LD      A, OPM_FATAN
        JP      MCF_UNARY
atan:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FATAN
        JP      MCF_UNARY
        defc    _atan = atan
        defc    _atanf = atan
        defc    _atan_fastcall = atan_fastcall

exp_fastcall:
        LD      A, OPM_FETOX
        JP      MCF_UNARY
exp:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FETOX
        JP      MCF_UNARY
        defc    _exp = exp
        defc    _expf = exp
        defc    _exp_fastcall = exp_fastcall

log_fastcall:
        LD      A, OPM_FLOGN
        JP      MCF_UNARY
log:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FLOGN
        JP      MCF_UNARY
        defc    _log = log
        defc    _logf = log
        defc    _log_fastcall = log_fastcall

log10_fastcall:
        LD      A, OPM_FLOG10
        JP      MCF_UNARY
log10:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FLOG10
        JP      MCF_UNARY
        defc    _log10 = log10
        defc    _log10f = log10
        defc    _log10_fastcall = log10_fastcall

log2_fastcall:
        LD      A, OPM_FLOG2
        JP      MCF_UNARY
log2:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FLOG2
        JP      MCF_UNARY
        defc    _log2 = log2
        defc    _log2f = log2
        defc    _log2_fastcall = log2_fastcall

fabs_fastcall:
        LD      A, OPM_FABS
        JP      MCF_UNARY
fabs:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FABS
        JP      MCF_UNARY
        defc    _fabs = fabs
        defc    _fabsf = fabs
        defc    _fabs_fastcall = fabs_fastcall

asin_fastcall:
        LD      A, OPM_FASIN
        JP      MCF_UNARY
asin:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FASIN
        JP      MCF_UNARY
        defc    _asin = asin
        defc    _asinf = asin
        defc    _asin_fastcall = asin_fastcall

acos_fastcall:
        LD      A, OPM_FACOS
        JP      MCF_UNARY
acos:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FACOS
        JP      MCF_UNARY
        defc    _acos = acos
        defc    _acosf = acos
        defc    _acos_fastcall = acos_fastcall

sinh_fastcall:
        LD      A, OPM_FSINH
        JP      MCF_UNARY
sinh:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FSINH
        JP      MCF_UNARY
        defc    _sinh = sinh
        defc    _sinhf = sinh
        defc    _sinh_fastcall = sinh_fastcall

cosh_fastcall:
        LD      A, OPM_FCOSH
        JP      MCF_UNARY
cosh:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FCOSH
        JP      MCF_UNARY
        defc    _cosh = cosh
        defc    _coshf = cosh
        defc    _cosh_fastcall = cosh_fastcall

tanh_fastcall:
        LD      A, OPM_FTANH
        JP      MCF_UNARY
tanh:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FTANH
        JP      MCF_UNARY
        defc    _tanh = tanh
        defc    _tanhf = tanh
        defc    _tanh_fastcall = tanh_fastcall

exp2_fastcall:
        LD      A, OPM_FTWOTOX
        JP      MCF_UNARY
exp2:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FTWOTOX
        JP      MCF_UNARY
        defc    _exp2 = exp2
        defc    _exp2f = exp2
        defc    _exp2_fastcall = exp2_fastcall

exp10_fastcall:
        LD      A, OPM_FTENTOX
        JP      MCF_UNARY
exp10:
        POP     BC                      ; the caller's return address
        POP     HL                      ; the argument, low word
        POP     DE                      ; the argument, high word
        PUSH    BC
        LD      A, OPM_FTENTOX
        JP      MCF_UNARY
        defc    _exp10 = exp10
        defc    _exp10f = exp10
        defc    _exp10_fastcall = exp10_fastcall

; A = the opmode, DEHL = the argument. Source and destination are both FP0,
; so the command word is just the opmode: opclass 000, both register fields 0.
MCF_UNARY:
        LD      (MCF_FMT), A
        LD      (MCF_FBUF + 0), HL
        LD      (MCF_FBUF + 2), DE
        CALL    FPU_LOCK_GET
        JP      C, MCF_I_ERR
        LD      HL, MCF_FBUF
        LD      DE, CMD_LD_S0
        LD      C, 4
        CALL    FPU_FAST_LOAD_I
        JP      C, MCF_I_UNLOCK
        LD      A, (MCF_FMT)
        LD      E, A
        LD      D, 0
        CALL    FPU_OP_RR_I
        JP      C, MCF_I_UNLOCK
        LD      HL, MCF_RESULT
        LD      DE, CMD_ST_S0
        LD      C, 4
        CALL    FPU_FAST_STORE_I
        JP      C, MCF_I_UNLOCK
        CALL    FPU_LOCK_PUT
        LD      HL, (MCF_RESULT + 0)
        LD      DE, (MCF_RESULT + 2)
        RET

; ----------------------------------------------------------------------------
; ----------------------------------------------------------------------------
; Exchange DEHL with the operand on the stack.
; ----------------------------------------------------------------------------
l_f32_swap:
        POP     BC                      ; the return address
        LD      (MCF_FBUF + 0), HL
        LD      (MCF_FBUF + 2), DE
        POP     HL
        LD      (MCF_INT + 0), HL       ; low word off the stack
        POP     HL
        LD      (MCF_INT + 2), HL       ; high word off the stack
        LD      HL, (MCF_FBUF + 2)
        PUSH    HL                      ; the old DEHL goes back, high first
        LD      HL, (MCF_FBUF + 0)
        PUSH    HL
        PUSH    BC                      ; the return address on top
        LD      HL, (MCF_INT + 0)
        LD      DE, (MCF_INT + 2)
        RET

; ----------------------------------------------------------------------------
        SECTION rodata_compiler
MCF_TWO:        DEFB    000h, 000h, 000h, 040h  ; 2.0f, IEEE single

        SECTION bss_compiler
MCF_LEFT:               DEFS    4
MCF_RIGHT:              DEFS    4
MCF_RESULT:             DEFS    4
MCF_INT:                DEFS    4
MCF_FBUF:               DEFS    4
MCF_FMT:                DEFS    1
MCF_FMT2:               DEFS    1
MCF_PRED:               DEFS    1
MCF_CMD:                DEFS    2
MCF_TMPC:               DEFS    2
MCF_LEN:                DEFS    1
___mc68882_errno:       DEFS    1

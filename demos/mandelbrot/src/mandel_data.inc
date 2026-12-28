; Generated; 78x30, 60 iterations,
; x from -2.2 to 0.8, y from -1.2 to 1.2. IEEE-754 single, little endian.
; The Z180 does no floating point at all in this demo, so every value it needs
; is built here rather than computed at run time.
MCOLS           EQU     78
MROWS           EQU     30
MAXITER         EQU     60

X_MIN:  DEFB    0CDh, 0CCh, 00Ch, 0C0h   ; -2.2
X_STEP: DEFB    0D9h, 089h, 01Dh, 03Dh   ; 0.038461538
CI_TAB:
        DEFB    09Ah, 099h, 099h, 0BFh   ; row  0, ci = -1.200000
        DEFB    029h, 05Ch, 08Fh, 0BFh   ; row  1, ci = -1.120000
        DEFB    0B8h, 01Eh, 085h, 0BFh   ; row  2, ci = -1.040000
        DEFB    08Fh, 0C2h, 075h, 0BFh   ; row  3, ci = -0.960000
        DEFB    0AEh, 047h, 061h, 0BFh   ; row  4, ci = -0.880000
        DEFB    0CDh, 0CCh, 04Ch, 0BFh   ; row  5, ci = -0.800000
        DEFB    0ECh, 051h, 038h, 0BFh   ; row  6, ci = -0.720000
        DEFB    00Ah, 0D7h, 023h, 0BFh   ; row  7, ci = -0.640000
        DEFB    029h, 05Ch, 00Fh, 0BFh   ; row  8, ci = -0.560000
        DEFB    08Fh, 0C2h, 0F5h, 0BEh   ; row  9, ci = -0.480000
        DEFB    0CDh, 0CCh, 0CCh, 0BEh   ; row 10, ci = -0.400000
        DEFB    00Ah, 0D7h, 0A3h, 0BEh   ; row 11, ci = -0.320000
        DEFB    08Fh, 0C2h, 075h, 0BEh   ; row 12, ci = -0.240000
        DEFB    00Ah, 0D7h, 023h, 0BEh   ; row 13, ci = -0.160000
        DEFB    00Ah, 0D7h, 0A3h, 0BDh   ; row 14, ci = -0.080000
        DEFB    000h, 000h, 000h, 000h   ; row 15, ci =  0.000000
        DEFB    00Ah, 0D7h, 0A3h, 03Dh   ; row 16, ci =  0.080000
        DEFB    00Ah, 0D7h, 023h, 03Eh   ; row 17, ci =  0.160000
        DEFB    08Fh, 0C2h, 075h, 03Eh   ; row 18, ci =  0.240000
        DEFB    00Ah, 0D7h, 0A3h, 03Eh   ; row 19, ci =  0.320000
        DEFB    0CDh, 0CCh, 0CCh, 03Eh   ; row 20, ci =  0.400000
        DEFB    08Fh, 0C2h, 0F5h, 03Eh   ; row 21, ci =  0.480000
        DEFB    029h, 05Ch, 00Fh, 03Fh   ; row 22, ci =  0.560000
        DEFB    00Ah, 0D7h, 023h, 03Fh   ; row 23, ci =  0.640000
        DEFB    0ECh, 051h, 038h, 03Fh   ; row 24, ci =  0.720000
        DEFB    0CDh, 0CCh, 04Ch, 03Fh   ; row 25, ci =  0.800000
        DEFB    0AEh, 047h, 061h, 03Fh   ; row 26, ci =  0.880000
        DEFB    08Fh, 0C2h, 075h, 03Fh   ; row 27, ci =  0.960000
        DEFB    0B8h, 01Eh, 085h, 03Fh   ; row 28, ci =  1.040000
        DEFB    029h, 05Ch, 08Fh, 03Fh   ; row 29, ci =  1.120000

; cpmhelp.asm - the timer and the Escape check, for a demo written in C.
;
; Two demos build a software-float version in C and need these two calls and
; nothing else from assembly. It lives here rather than in either demo's
; output/ because both use it unchanged; each build.sh copies it into its own
; build folder the way it copies the Xosera library.

        SECTION code_user
        PUBLIC  _xtimer
        PUBLIC  _chkesc

; Xosera XM_TIMER: reading the high byte latches the low, so no tearing.
_xtimer:
        IN      A, (0A4h)
        LD      H, A
        IN      A, (0A5h)
        LD      L, A
        RET

; chkesc() - 1 if Escape has been pressed, 0 if not. Does not wait.
;
; BDOS function 6 with E = $FF reads the console without waiting and without
; the Ctrl-C handling that functions 1, 2 and 9 carry. Those abort the
; program outright on a stray Ctrl-C, and they block, so neither is any use
; for a cancel key.
_chkesc:
        LD      E, 0FFh
        LD      C, 6
        CALL    0005h
        LD      HL, 0
        CP      01Bh
        RET     NZ
        INC     L
        RET

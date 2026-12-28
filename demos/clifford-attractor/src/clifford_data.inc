; Generated. Command words and parameters
; for the Clifford attractor; IEEE-754 single, little endian.
;
; x' = sin(a*y) + c*cos(a*x)
; y' = sin(b*x) + d*cos(b*y)
;
; a = -1.4, b = 1.6, c = 1, d = 0.7
; so |x| <= |c|+1 = 2 and |y| <= |d|+1 = 1.7, which is what the
; pixel mapping below is built around.

NPOINTS         EQU     200000
SEQ_N           EQU     20
SEQ_Y_N         EQU     2

; FMOVE.W FP7 -> <ea>: opclass 011, format 100 (word), register 7.
CMD_OUT_W7      EQU     07380h
; FMOVE.S <ea> -> FPn, for the four parameters and nothing else.
CMD_LD_A2       EQU     04500h
CMD_LD_B3       EQU     04580h
CMD_LD_C4       EQU     04600h
CMD_LD_D5       EQU     04680h
; FMOVECR 0.0 into x and y, once at the start.
CMD_ZERO_0      EQU     05C0Fh
CMD_ZERO_1      EQU     05C8Fh

; The pixel mapping, worked out here so the Z180 only shifts and adds.
; px = ((100x + 200) * 205) >> 8 spans 0 to 320 across 320 pixels
; py = ((100y + 170) * 181) >> 8 spans 0 to 239
X_BIAS          EQU     200
X_GAIN          EQU     205
Y_BIAS          EQU     170
Y_GAIN          EQU     181

PARAM_A: DEFB    033h, 033h, 0B3h, 0BFh
PARAM_B: DEFB    0CDh, 0CCh, 0CCh, 03Fh
PARAM_C: DEFB    000h, 000h, 080h, 03Fh
PARAM_D: DEFB    033h, 033h, 033h, 03Fh

SEQ_PT:                  ; one point, every word register to register
        DEFB    003h, 000h              ; fp6 = x
        DEFB    00Fh, 023h              ; fp6 = b*x
        DEFB    01Bh, 00Eh              ; fp6 = sin(b*x)
        DEFB    007h, 080h              ; fp7 = y
        DEFB    00Fh, 0A3h              ; fp7 = b*y
        DEFB    01Fh, 09Dh              ; fp7 = cos(b*y)
        DEFB    017h, 0A3h              ; fp7 = d*cos(b*y)
        DEFB    01Fh, 022h              ; fp6 = y_new, parked
        DEFB    007h, 080h              ; fp7 = y, still the old one
        DEFB    00Bh, 0A3h              ; fp7 = a*y
        DEFB    01Fh, 08Eh              ; fp7 = sin(a*y); old y is spent now
        DEFB    000h, 080h              ; fp1 = x, reusing y as a third temporary
        DEFB    008h, 0A3h              ; fp1 = a*x
        DEFB    004h, 09Dh              ; fp1 = cos(a*x)
        DEFB    010h, 0A3h              ; fp1 = c*cos(a*x)
        DEFB    007h, 0A2h              ; fp7 = x_new
        DEFB    01Ch, 000h              ; x = x_new
        DEFB    018h, 080h              ; y = y_new; fp6 free again
        DEFB    05Fh, 034h              ; fp6 = 100.0 from the constant ROM, no transfer
        DEFB    01Bh, 0A3h              ; fp7 = 100*x_new, ready to come out as an integer

SEQ_PT_Y:                ; and the second coordinate on its way out
        DEFB    007h, 080h              ; fp7 = y_new
        DEFB    01Bh, 0A3h              ; fp7 = 100*y_new

; 256 colours for the density plot, 0x0RGB, high byte first.

; 256 colours for the density plot, 0x0RGB, high byte first.
; The ramp is logarithmic, not linear. Two hundred thousand points over
; roughly thirty thousand pixels averages about seven hits each, so a linear
; ramp puts nearly the whole picture in its first three percent and the
; result is one flat shade of blue. log(1+n) spreads the range that the
; counts actually occupy: a single hit already shows, and the dense
; filaments reach orange and white.
PAL_SRC:
        DEFB    000h, 000h
        DEFB    000h, 009h
        DEFB    000h, 00Ch
        DEFB    000h, 00Fh
        DEFB    002h, 00Fh
        DEFB    003h, 00Fh
        DEFB    005h, 00Fh
        DEFB    006h, 00Fh
        DEFB    007h, 00Fh
        DEFB    008h, 00Fh
        DEFB    009h, 00Fh
        DEFB    00Ah, 00Fh
        DEFB    00Bh, 00Fh
        DEFB    00Bh, 00Fh
        DEFB    00Ch, 00Fh
        DEFB    00Fh, 00Fh
        DEFB    00Fh, 00Eh
        DEFB    00Fh, 00Eh
        DEFB    00Fh, 01Dh
        DEFB    00Fh, 01Dh
        DEFB    00Fh, 02Ch
        DEFB    00Fh, 02Ch
        DEFB    00Fh, 02Ch
        DEFB    00Fh, 03Bh
        DEFB    00Fh, 03Bh
        DEFB    00Fh, 03Bh
        DEFB    00Fh, 04Ah
        DEFB    00Fh, 04Ah
        DEFB    00Fh, 04Ah
        DEFB    00Fh, 04Ah
        DEFB    00Fh, 059h
        DEFB    00Fh, 059h
        DEFB    00Fh, 059h
        DEFB    00Fh, 059h
        DEFB    00Fh, 068h
        DEFB    00Fh, 068h
        DEFB    00Fh, 068h
        DEFB    00Fh, 068h
        DEFB    00Fh, 077h
        DEFB    00Fh, 077h
        DEFB    00Fh, 077h
        DEFB    00Fh, 077h
        DEFB    00Fh, 077h
        DEFB    00Fh, 086h
        DEFB    00Fh, 086h
        DEFB    00Fh, 086h
        DEFB    00Fh, 086h
        DEFB    00Fh, 086h
        DEFB    00Fh, 086h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 095h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0A4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B4h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B5h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0B6h
        DEFB    00Fh, 0C6h
        DEFB    00Fh, 0C6h
        DEFB    00Fh, 0C6h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C7h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C8h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0C9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0D9h
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DAh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DBh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0DCh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0ECh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EDh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0EEh
        DEFB    00Fh, 0FFh

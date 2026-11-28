; Interrupts, keyboard and SAA1099.
; - IM 1: the handler counts frame interrupts (status F9 bit 3 = 0) at 7001 and line interrupts
;   (bit 0 = 0, line 100 set in F9) at 7002; each interrupt stores the keyboard row of SHIFT Z X C V
;   (port FE with A8 = 0: bits 4..0) at 7003 + frame count (the checks press Z = bit 1).
; - SAA1099: channel 0, amplitude F/F, octave 4, frequency 128 -> 8 MHz / 512 * 16 / (511 - 128) = 652.7 Hz.
	include "sam.h.asm"
SAA_D	equ 0x00FF	; out (c): data
SAA_A	equ 0x01FF	; out (c): register address (A8 = 1)
	org 0
	di
	ld sp,0x8000
	jp start
	ds 0x38-$, 0		; (--raw does not pad an org gap)
	push af
	push bc
	push hl
	in a,(LINEINT)		; status: bit 0 = line, bit 3 = frame (0 = active)
	ld c,a
	bit 0,c
	jr nz,.nl
	ld hl,0x7002
	inc (hl)
.nl	bit 3,c
	jr nz,.nf
	ld hl,0x7001
	inc (hl)
	ld a,(hl)
	add a,3			; 7003 + frame count
	ld l,a
	ld h,0x70
	ld bc,0x00FE		; A15..8 = 0: all rows; A8 = 0 -> row 0 is in
	ld b,0xFE		; only A8 = 0
	in a,(c)
	and 0x1F
	ld (hl),a
.nf	pop hl
	pop bc
	pop af
	ei
	ret
start	ld hl,0x7000
	ld b,64
	xor a
.clr	ld (hl),a
	inc hl
	djnz .clr
	ld hl,saa
.saa	ld a,(hl)
	inc hl
	cp 0xFF
	jr z,.sd
	ld bc,SAA_A
	out (c),a
	ld a,(hl)
	inc hl
	ld bc,SAA_D
	out (c),a
	jr .saa
.sd	ld a,100
	out (LINEINT),a		; line interrupt on line 100
	boot_end
	ld a,0x5A
	ld (DONE),a
	im 1
	ei
.loop	jr .loop
saa	db 0x1C, 0x02		; reset the generators
	db 0x1C, 0x00
	db 0x00, 0xFF		; amplitude channel 0
	db 0x08, 128		; frequency channel 0
	db 0x10, 0x04		; octave channel 0 = 4
	db 0x14, 0x01		; frequency enable channel 0
	db 0x15, 0x00		; noise off
	db 0x1C, 0x01		; sound enable
	db 0xFF

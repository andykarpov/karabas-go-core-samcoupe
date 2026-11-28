; Mode 3 (512 x 192, 2 bits / pixel): 4 vertical bars of 128 pixels, bar p = pixel value p (byte p * 0x55),
; the palette CLUT[n] = n * 9 & 0x7F as in mode4.asm, border = index 0. Screen in pages 2 / 3.
	include "sam.h.asm"
	org 0
	di
	ld sp,0x8000
	ld a,2
	out (HMPR),a		; C = page 2, D = page 3
	ld hl,clut
	ld b,0
.cl	ld a,(hl)
	ld c,CLUT
	out (c),a
	inc hl
	inc b
	ld a,b
	cp 16
	jr nz,.cl
	ld hl,0x8000
	ld d,192
.ln	ld b,0
.bx	ld a,b			; byte b of the line: pixels 4b..4b+3, bar p = b / 32
	rlca
	rlca
	rlca
	and 3
	ld c,a			; p * 0x55 = p * 0x40 + p * 0x10 + p * 4 + p
	rlca
	rlca
	or c
	ld c,a
	rlca
	rlca
	rlca
	rlca
	or c
	ld (hl),a
	inc hl
	inc b
	ld a,b
	cp 128
	jr nz,.bx
	dec d
	jr nz,.ln
	xor a
	out (BORDER),a
	ld a,0x40 | 2		; mode 3, page 2
	out (VMPR),a
	boot_end		; screen on (the set-up above ran at the 24 MHz of turbo_boot)
	ld a,0x5A
	ld (DONE),a
.loop	jr .loop
clut	db 0, 9, 18, 27, 36, 45, 54, 63, 72, 81, 90, 99, 108, 117, 126, 7

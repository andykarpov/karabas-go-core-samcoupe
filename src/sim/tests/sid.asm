; SID on port D4 (register = A12..8, written only outside the ZX screen mode 1: MiSTer disables it there):
; voice 1 triangle, Fn = 0x4189 -> 1 MHz * 0x4189 / 2^24 = 1000.0 Hz, attack 0, sustain 15, volume 15.
	include "sam.h.asm"
SID	equ 0xD4
	org 0
	di
	ld sp,0x8000
	ld a,0x60		; mode 4 (the SID is off in mode 1)
	out (VMPR),a
	ld hl,regs
.w	ld b,(hl)		; register -> A12..8
	inc hl
	ld a,b
	cp 0xFF
	jr z,.d
	ld a,(hl)
	inc hl
	ld c,SID
	out (c),a
	jr .w
.d	boot_end
	ld a,0x5A
	ld (DONE),a
.loop	jr .loop
regs	db 0, 0x89		; freq lo
	db 1, 0x41		; freq hi
	db 5, 0x00		; attack / decay
	db 6, 0xF0		; sustain / release
	db 24, 0x0F		; volume 15, no filter
	db 4, 0x11		; triangle + gate
	db 0xFF

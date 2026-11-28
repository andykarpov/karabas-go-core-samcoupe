; WD1793 of drive 1 through the block interface: restore, read track 0 side 0 sector 1 to 6000,
; seek track 2, read side 1 sector 5 to 6200 (side = A2 of the port written: E4..E7).
; 7001 / 7002 = status after each read, 7003 / 7004 = bytes read (low byte of the count).
; Runs at the 24 MHz of turbo_boot (no boot_end: the screen stays off).
	include "sam.h.asm"
FCMD	equ 0xE0
FTRK	equ 0xE1
FSEC	equ 0xE2
FDAT	equ 0xE3
	org 0
	di
	ld sp,0x8000
	ld hl,0x7000
	ld b,16
	xor a
.clr	ld (hl),a
	inc hl
	djnz .clr
	ld bc,0			; wait ~70 ms: the image is mounted and scanned
.dly	dec bc
	ld a,b
	or c
	jr nz,.dly
	xor a
	out (FCMD),a		; restore
	call wait
	ld a,1
	out (FSEC),a
	ld a,0x80
	out (FCMD),a		; read sector
	ld hl,0x6000
	call rdsec
	ld (0x7001),a
	ld a,e
	ld (0x7003),a
	ld a,2
	out (FDAT),a
	ld a,0x10
	out (FCMD),a		; seek track 2
	call wait
	ld a,5
	out (FSEC | 4),a	; sector 5, side 1
	ld a,0x80
	out (FCMD | 4),a	; read sector, side 1
	ld hl,0x6200
	call rdsec
	ld (0x7002),a
	ld a,e
	ld (0x7004),a
	ld a,0x5A
	ld (DONE),a
.loop	jr .loop

wait	in a,(FCMD)		; wait for busy (bit 0) to go 1 then 0, at most ~64k polls
	ld bc,0
.w	in a,(FCMD)
	bit 0,a
	ret z
	dec bc
	ld a,b
	or c
	jr nz,.w
	ret

rdsec	ld de,0			; DE = bytes read; returns A = final status
.r	in a,(FCMD)
	bit 1,a			; DRQ
	jr z,.nd
	in a,(FDAT)
	ld (hl),a
	inc hl
	inc de
	jr .r
.nd	bit 0,a			; busy
	jr nz,.r
	ret

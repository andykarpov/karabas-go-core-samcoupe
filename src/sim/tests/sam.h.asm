; SAM Coupé ports and helpers for the own test ROMs (sjasmplus). A test ROM runs from reset at 0000
; (LMPR = 0: ROM0 at 0000-3FFF, RAM page 1 at 4000-7FFF; HMPR = 0: pages 0 / 1 at 8000 / C000).
CLUT	equ 0xF8	; out (c): B = palette index (addr 11..8), A = {G1 R1 B1 I G0 R0 B0}
LINEINT	equ 0xF9	; write: line interrupt line; read: status
LMPR	equ 0xFA
HMPR	equ 0xFB
VMPR	equ 0xFC	; bits 6..5 = mode - 1, bits 4..0 = page
BORDER	equ 0xFE
DONE	equ 0x7000	; a test writes 0x5A here when it finished its set-up (the checks dump it)

; MiSTer turbo_boot: after reset the CPU runs at 24 MHz with the screen off (soff) until port FE has
; been read twice (the ROM reads the keyboard). A test sets up at 24 MHz, then ends the boot mode.
	macro boot_end
	in a,(BORDER)
	in a,(BORDER)
	endm

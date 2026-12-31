;; The SUB edge of sub_bufs_cpc on the CPC 6128 (#427): loaded and run at
;; 0xA2FC, its 0x400 bytes ending at 0xA6FB, load_limit - 1, the last byte
;; AMSDOS loads (doc/design/SINGLE-USE-BLOBS.md).  The SUB loaded after it, below,
;; sits right below it: its AMSDOS buffer, at its own LOAD_ADDRESS, would
;; reach into this one if AMSDOS used it.
;; The boot stage (engine/loader-cpc-banked/boot.asm) runs it with the
;; firmware and both ROMs off, interrupts disabled, mode 1 and RAM
;; configuration 0xC0, after the SUB top.  It shows "THIS IS EDGE SUB" in
;; white on magenta on the screen at 0xC000 and waits for a key, reading
;; the keyboard itself; then it returns.  No firmware: it copies the font
;; from the lower ROM (with a routine run from the screen RAM, outside the
;; ROM's range), and keeps interrupts disabled.  The code of the window SUB
;; of sub_bufs_128 (#422), padded to SIZE, with its inks moved to the end:
;; the last byte loaded, 0xA6FB, is pen 2's colour.

	org	__ORG

	defc	SIZE		= 0x400		; the binary, padded

sub_start:
	defc	SCREEN		= 0xC000
	defc	FONT_ROM	= 0x3800	; lower ROM: the character matrices

	;; the screen at 0xC000 from its start (CRTC R12, R13)
	ld	bc, 0xBC0C
	out	(c), c
	ld	bc, 0xBD30
	out	(c), c
	ld	bc, 0xBC0D
	out	(c), c
	ld	bc, 0xBD00
	out	(c), c

	;; the inks: border and pen 0 black, pen 1 bright white, pen 2 magenta
	ld	hl, inks
	ld	d, 4
ink_loop:
	ld	b, 0x7F
	ld	a, (hl)
	inc	hl
	out	(c), a			; select the pen (0x10: the border)
	ld	a, (hl)
	inc	hl
	out	(c), a			; its hardware colour
	dec	d
	jr	nz, ink_loop

	;; the font of characters 0x20-0x5F, copied by font_copy run from the
	;; screen RAM: with the lower ROM on, code at 0x0000-0x3FFF is not
	;; reachable, and this SUB may be there
	ld	hl, font_copy
	ld	de, SCREEN
	ld	bc, font_copy_end - font_copy
	ldir
	call	SCREEN

	;; clear the screen (pen 0), then the messages
	ld	hl, SCREEN
	ld	de, SCREEN + 1
	ld	bc, 0x3FFF
	ld	(hl), 0
	ldir

	ld	a, 0x0F			; paper pen 2
	ld	bc, 0x0B0A		; row 11, column 10
	ld	de, msg_blank
	call	print_at
	ld	a, 0x0F
	ld	bc, 0x0C0A
	ld	de, msg_sub
	call	print_at
	ld	a, 0x0F
	ld	bc, 0x0D0A
	ld	de, msg_blank
	call	print_at
	xor	a			; paper pen 0
	ld	bc, 0x100A
	ld	de, msg_wait
	call	print_at

	;; wait for no key, a key, and no key again
wait_up:
	call	any_key
	jr	nz, wait_up
wait_down:
	call	any_key
	jr	z, wait_down
wait_up2:
	call	any_key
	jr	nz, wait_up2
	ret

;; copied to the screen RAM and run there
font_copy:
	ld	bc, 0x7F89		; mode 1, lower ROM on, upper ROM off
	out	(c), c
	ld	hl, FONT_ROM + 0x20 * 8
	ld	de, font
	ld	bc, 0x40 * 8
	ldir
	ld	bc, 0x7F8D		; mode 1, both ROMs off
	out	(c), c
	ret
font_copy_end:

;; prints the string at DE, ended by 0, at row B, column C, white (pen 1) on
;; the paper A gives: 0x0F pen 2, 0x00 pen 0
print_at:
	ld	(pa_mask1 + 1), a
	ld	(pa_mask2 + 1), a
	ld	hl, SCREEN
	ld	a, b
	or	a
	jr	z, pa_column
pa_row:
	push	bc
	ld	bc, 80
	add	hl, bc
	pop	bc
	djnz	pa_row
pa_column:
	ld	b, 0
	add	hl, bc
	add	hl, bc			; 2 bytes per column in mode 1
pa_char:
	ld	a, (de)
	or	a
	ret	z
	inc	de
	push	de
	push	hl
	sub	0x20
	ld	l, a
	ld	h, 0
	add	hl, hl
	add	hl, hl
	add	hl, hl
	ld	bc, font
	add	hl, bc
	ex	de, hl			; DE = the character's matrix
	pop	hl
	push	hl
	ld	b, 8
pa_line:
	ld	a, (de)
	inc	de
	push	bc
	ld	c, a
	;; mode 1: bits 7-4 the low bit of pixels 0-3, bits 3-0 the high bit:
	;; the ink (pen 1) in bits 7-4, the paper (pen 2) in bits 3-0
	and	0xF0
	ld	b, a
	ld	a, c
	cpl
	rrca
	rrca
	rrca
	rrca
	and	0x0F
pa_mask1:
	and	0x0F
	or	b
	ld	(hl), a			; pixels 0-3
	inc	hl
	ld	a, c
	add	a, a
	add	a, a
	add	a, a
	add	a, a
	ld	b, a
	ld	a, c
	cpl
	and	0x0F
pa_mask2:
	and	0x0F
	or	b
	ld	(hl), a			; pixels 4-7
	dec	hl
	ld	a, h
	add	a, 0x08			; the next pixel line
	ld	h, a
	pop	bc
	djnz	pa_line
	pop	hl
	inc	hl
	inc	hl
	pop	de
	jr	pa_char

;; Z set when no key is down: keyboard lines 0-9, read through the PSG's
;; port A (register 14)
any_key:
	ld	bc, 0xF40E		; PPI port A: PSG register 14
	out	(c), c
	ld	bc, 0xF6C0		; PSG: select the register
	out	(c), c
	ld	bc, 0xF600		; PSG: inactive
	out	(c), c
	ld	bc, 0xF792		; PPI: port A input
	out	(c), c
	ld	d, 0x40			; PSG read, keyboard line 0
	ld	e, 0xFF
ak_line:
	ld	b, 0xF6
	out	(c), d
	ld	b, 0xF4
	in	a, (c)			; a bit 0: that key is down
	and	e
	ld	e, a
	inc	d
	ld	a, d
	cp	0x4A
	jr	nz, ak_line
	ld	bc, 0xF782		; PPI: port A output, as the firmware
	out	(c), c
	ld	bc, 0xF600
	out	(c), c
	ld	a, e
	cp	0xFF
	ret

msg_blank:
	defm	"                    ", 0
msg_sub:
	defm	"  THIS IS EDGE SUB  ", 0
msg_wait:
	defm	"** PRESS ANY KEY **", 0

	;; padded to SIZE, so that the inks, read when the SUB starts, end at
	;; its last byte, 0xA6FB (the LOAD_ADDRESS in Game.gdata is
	;; 0xA6FC - SIZE): a load that stops short leaves pen 2 wrong
pad_start:
	defs	SIZE - ( pad_start - sub_start ) - 0x40 * 8 - 8

font:
	defs	0x40 * 8

inks:
	defb	0x10, 0x54		; border: black
	defb	0x00, 0x54		; pen 0: black
	defb	0x01, 0x4B		; pen 1: bright white
	defb	0x02, 0x58		; pen 2: magenta, the SUB's last byte

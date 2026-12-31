;; The SUB top of sub_bufs_cpc on the CPC 6128 (#427): 0x60 bytes, under one
;; 128-byte AMSDOS record, loaded and run at 0xFFA0, its last byte at
;; 0xFFFF, in the screen of the firmware.  The boot stage gives AMSDOS's
;; CAS IN OPEN this SUB's LOAD_ADDRESS as its 2K buffer, which would wrap
;; past 0xFFFF onto the boot stage at 0x0000-0x079F if AMSDOS used it
;; (doc/design/SINGLE-USE-BLOBS.md).
;; Run by the boot stage first of the SUBs, with the firmware and both ROMs
;; off and interrupts disabled: it turns pen 0 (the paper of the firmware's
;; screen) and the border red, with the colour at its last byte, 0xFFFF,
;; and waits for a key, reading the keyboard itself; then it returns.

	org	__ORG

sub_start:

	defc	SIZE		= 0x60		; the binary, padded

	;; pen 0 and the border bright red
	ld	bc, 0x7F00
	out	(c), c			; select pen 0
	ld	a, (colour)
	out	(c), a			; its hardware colour
	ld	c, 0x10
	out	(c), c			; select the border
	out	(c), a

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

	;; padded to SIZE, so that the colour ends at the SUB's last byte,
	;; 0xFFFF: a load that stops short leaves pen 0 and the border wrong
sub_end:
	defs	SIZE - ( sub_end - sub_start ) - 1
colour:
	defb	0x4C			; bright red

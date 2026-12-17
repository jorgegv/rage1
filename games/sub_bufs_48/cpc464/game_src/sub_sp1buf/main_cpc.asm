;; The SUB sp1buf of sub_bufs_48 on the CPC 464 (#364): the BASIC loader
;; (engine/loader-cpc-flat/loader.bas.in) CALLs it with the firmware alive,
;; before it RUNs the main binary.  Like the ZX SUB it clears the screen and
;; shows "This is SP1BUF SUB"; then, instead of waiting for a key, it waits
;; 3 seconds on the firmware clock (tier C cannot press keys) and returns.

	org	__ORG

	defc	TXT_OUTPUT	= 0xBB5A	; A = character
	defc	TXT_SET_CURSOR	= 0xBB75	; H = column, L = row (from 1)
	defc	TXT_CLEAR_WINDOW = 0xBB6C
	defc	TXT_SET_PEN	= 0xBB90	; A = pen
	defc	TXT_SET_PAPER	= 0xBB96	; A = pen
	defc	SCR_SET_INK	= 0xBC32	; A = pen, B, C = colours
	defc	SCR_SET_BORDER	= 0xBC38	; B, C = colours
	defc	KL_TIME_PLEASE	= 0xBD0D	; DEHL = time, in 1/300 s

	; border and pen 0 black, pen 1 bright white, pen 2 blue
	ld	bc, 0x0000
	call	SCR_SET_BORDER
	xor	a
	ld	bc, 0x0000
	call	SCR_SET_INK
	ld	a, 1
	ld	bc, 0x1a1a
	call	SCR_SET_INK
	ld	a, 2
	ld	bc, 0x0101
	call	SCR_SET_INK
	xor	a
	call	TXT_SET_PAPER
	call	TXT_CLEAR_WINDOW

	; white on blue, in the middle of the screen
	ld	a, 1
	call	TXT_SET_PEN
	ld	a, 2
	call	TXT_SET_PAPER
	ld	hl, 0x0b0b
	ld	de, msg_blank
	call	print_at
	ld	hl, 0x0b0c
	ld	de, msg_sub
	call	print_at
	ld	hl, 0x0b0d
	ld	de, msg_blank
	call	print_at
	xor	a
	call	TXT_SET_PAPER
	ld	hl, 0x0a10
	ld	de, msg_wait
	call	print_at

	; 3 seconds: 900 ticks of the 300 Hz firmware clock (the low 16 bits
	; of the time are enough: their difference is right across a wrap)
	call	KL_TIME_PLEASE
	ld	(start_time), hl
wait:
	call	KL_TIME_PLEASE
	ld	de, (start_time)
	or	a
	sbc	hl, de
	ld	de, 900
	or	a
	sbc	hl, de
	jr	c, wait
	ret

; prints the string at DE, ended by 0, at column H, row L
print_at:
	push	de
	call	TXT_SET_CURSOR
	pop	hl
print_loop:
	ld	a, (hl)
	or	a
	ret	z
	call	TXT_OUTPUT
	inc	hl
	jr	print_loop

start_time:
	defw	0
msg_blank:
	defm	"                    ", 0
msg_sub:
	defm	" This is SP1BUF SUB ", 0
msg_wait:
	defm	"** Running for 3 s **", 0

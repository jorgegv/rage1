;; The SUB codebuf of sub_bufs_128 on the CPC 6128 (#419), at 0x8000, where
;; the program of map S starts (its name: the main program's code area).
;; The BASIC loader (engine/loader-cpc-flat/loader.bas.in) CALLs it with the
;; firmware alive, after the SUBs before it in GAME_CONFIG and before it
;; RUNs the boot stage, which is loaded over it.  As the CPC 464 SUB of
;; sub_bufs_48 (#396) it clears the screen, shows "This is CODEBUF SUB"
;; and waits for a key; then it returns.

	org	__ORG

	defc	TXT_OUTPUT	= 0xBB5A	; A = character
	defc	TXT_SET_CURSOR	= 0xBB75	; H = column, L = row (from 1)
	defc	TXT_CLEAR_WINDOW = 0xBB6C
	defc	TXT_SET_PEN	= 0xBB90	; A = pen
	defc	TXT_SET_PAPER	= 0xBB96	; A = pen
	defc	SCR_SET_INK	= 0xBC32	; A = pen, B, C = colours
	defc	SCR_SET_BORDER	= 0xBC38	; B, C = colours
	defc	KM_READ_CHAR	= 0xBB09	; carry set: A = a character
	defc	KM_WAIT_KEY	= 0xBB18	; waits for a key, A = its character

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
	ld	hl, 0x0c10
	ld	de, msg_wait
	call	print_at

	; empty the key buffer, so a key typed before the SUB ran does not
	; count, then wait for a key
flush:
	call	KM_READ_CHAR
	jr	c, flush
	jp	KM_WAIT_KEY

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

msg_blank:
	defm	"                     ", 0
msg_sub:
	defm	" This is CODEBUF SUB ", 0
msg_wait:
	defm	"** Press any key **", 0

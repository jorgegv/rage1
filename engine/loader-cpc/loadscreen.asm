;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; RAGE1 - Retro Adventure Game Engine, release 1
;; (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
;;
;; This code is published under a GNU GPL license version 3 or later.  See
;; LICENSE file in the distribution for details.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; loadscreen.asm - the loading screen stage of a CPC game with a
;; LOADING_SCREEN (#381), both CPC platforms.
;;
;; It is the file GAME on the disc and the first file on the tape: RUN"GAME
;; (or RUN" from the tape) loads it at LS_ORG, below the program, and runs
;; it.  RUN" has just reset the screen (mode 1, default inks, cleared), so
;; the screen is shown here, before the rest loads:
;;   0. disc: restarts the firmware with its ROMs and gives AMSDOS back its
;;      drive, as boot.asm and z88dk's CPC startup do (RUN" leaves the CAS
;;      calls on the tape); tape (-DLS_TAPE): turns the cassette messages
;;      off, so that the files after it load with no "Press PLAY then any
;;      key:" and no text over the screen;
;;   1. the mode of the screen, the border and its pens in the inks of the
;;      screen (loadscreen_inks.inc, written by datagen: defc LS_MODE =
;;      <mode>, then defb <pen 0>, ...: 16 pens in mode 0, 4 in mode 1, 2 in
;;      mode 2, LOADING_SCREEN CPC_MODE=..., #442; the border is pen 0's
;;      ink);
;;   2. loads the file SCREEN (16K) into the screen at 0xC000, where it
;;      shows as it loads;
;;   3. loads the file MAIN at LS_NEXT and jumps there: on cpc464 the
;;      program (its startup restarts the firmware, which clears the
;;      screen); on cpc6128 the boot stage, built without its firmware
;;      restart (boot.asm, BOOT_NO_RESTART), so the screen stays while it
;;      loads the bank and SUB files.
;;      LOADING_SCREEN ... WAIT_ANY_KEY (#436): built with -DLS_WAIT_KEY
;;      (cpc464 only: on cpc6128 the boot stage waits, after the bank
;;      files), it first waits for a key and then for no key, as the ZX
;;      engine does (input_wait_key, input_wait_nokey), with the firmware's
;;      key state (KM TEST KEY on keys 0-79: any key, joystick included).
;; SCREEN is closed with CAS IN ABANDON, so that the disc motor stays on and
;; opening MAIN does not wait a second for it; so is MAIN when more files
;; follow (-DLS_BOOT_STAGE, cpc6128: the boot stage turns the motor off).
;; On cpc464 MAIN is the last file, and CAS IN CLOSE turns the motor off.
;; A file missing or unreadable: it stops there, with the firmware on.
;;
;; Built by Makefile-cpc-flat and Makefile-cpc-banked with z88dk-z80asm,
;; -DLS_ORG, -DLS_NEXT (and -DLS_TAPE for the tape, -DLS_WAIT_KEY for
;; WAIT_ANY_KEY, -DLS_BOOT_STAGE on cpc6128), from the repository root,
;; with -I to the directory of loadscreen_inks.inc.

	org	LS_ORG

	defc	CAS_IN_OPEN	= 0xBC77	; B name length, HL name, DE 2K buffer
	defc	CAS_IN_DIRECT	= 0xBC83	; HL address: reads the whole file
	defc	CAS_IN_CLOSE	= 0xBC7A	; on disc it turns the motor off
	defc	CAS_IN_ABANDON	= 0xBC7D	; the same, but the motor stays on
	defc	CAS_NOISY	= 0xBC6B	; A not 0: no cassette messages
	defc	MC_START_PROGRAM = 0xBD16	; C ROM, HL entry: restarts the firmware
	defc	KL_ROM_WALK	= 0xBCCB	; starts the background ROMs
	defc	SCR_SET_MODE	= 0xBC0E	; A mode
	defc	SCR_SET_INK	= 0xBC32	; A pen, B and C the ink
	defc	SCR_SET_BORDER	= 0xBC38	; B and C the ink
	defc	KM_TEST_KEY	= 0xBB1E	; A key number: NZ if pressed

IFDEF LS_TAPE
	ld	a,1
	call	CAS_NOISY
ELSE
	ld	hl,(0xBE7D)
	ld	a,(hl)
	ld	(ls_drive + 1),a
	ld	c,0xFF			; no ROM: run ls_fw in RAM
	ld	hl,ls_fw
	call	MC_START_PROGRAM
ls_fw:
	call	KL_ROM_WALK
ls_drive:
	ld	a,0
	ld	hl,(0xBE7D)
	ld	(hl),a
ENDIF

	ld	a,LS_MODE
	call	SCR_SET_MODE
	ld	a,(ls_inks)
	ld	b,a
	ld	c,a
	call	SCR_SET_BORDER
	xor	a			; pen
ls_next_ink:
	push	af
	ld	e,a
	ld	d,0
	ld	hl,ls_inks
	add	hl,de
	ld	b,(hl)
	ld	c,b
	call	SCR_SET_INK
	pop	af
	inc	a
	cp	ls_inks_end - ls_inks
	jr	nz,ls_next_ink

	ld	b,ls_screen_name_end - ls_screen_name
	ld	hl,ls_screen_name
	ld	de,0xC000		; 2K buffer: the screen itself
	call	CAS_IN_OPEN
	jr	nc,ls_error
	ld	hl,0xC000
	call	CAS_IN_DIRECT
	jr	nc,ls_error
	call	CAS_IN_ABANDON

	ld	b,ls_main_name_end - ls_main_name
	ld	hl,ls_main_name
	ld	de,LS_NEXT		; 2K buffer: where MAIN goes
	call	CAS_IN_OPEN
	jr	nc,ls_error
	ld	hl,LS_NEXT
	call	CAS_IN_DIRECT
	jr	nc,ls_error
IFDEF LS_BOOT_STAGE
	call	CAS_IN_ABANDON
ELSE
	call	CAS_IN_CLOSE
ENDIF
IFDEF LS_WAIT_KEY
ls_wait_key:
	call	ls_any_key
	jr	z,ls_wait_key
ls_wait_nokey:
	call	ls_any_key
	jr	nz,ls_wait_nokey
ENDIF
	jp	LS_NEXT

ls_error:
	jr	ls_error

IFDEF LS_WAIT_KEY
	;; NZ if any key 0-79 is pressed (KM TEST KEY keeps B)
ls_any_key:
	ld	b,80
ls_any_next:
	ld	a,b
	dec	a
	call	KM_TEST_KEY
	ret	nz
	djnz	ls_any_next
	ret
ENDIF

ls_screen_name:
	defm	"SCREEN"
ls_screen_name_end:
ls_main_name:
	defm	"MAIN"
ls_main_name_end:
ls_inks:
	INCLUDE	"loadscreen_inks.inc"
ls_inks_end:

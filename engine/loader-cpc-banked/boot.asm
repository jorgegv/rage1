;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; RAGE1 - Retro Adventure Game Engine, release 1
;; (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
;;
;; This code is published under a GNU GPL license version 3 or later.  See
;; LICENSE file in the distribution for details.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; boot.asm - boot stage of the cpc6128 (cpc-banked) build, memory map S
;; (doc/obsolete/MULTIPLATFORM-PLAN.md section 5.2, #408).
;;
;; This is the disc file GAME: AMSDOS loads it at BOOT_ORG (RUN"GAME), below
;; its own RAM at 0xA700, with the main program (org MAIN_ORG, 0x8000),
;; ZX0-packed (#515), as its payload, and runs it with the firmware still on.
;; It:
;;   0. restarts the firmware with its ROMs, as z88dk's CPC startup does, so
;;      that the CAS calls read the disc, not the tape; built with
;;      -DBOOT_NO_RESTART it does not, and turns the cassette messages off
;;      instead, so that the files after it load with no "Press PLAY then
;;      any key:": the GAME of the tape (#380), whose CAS calls already read
;;      the tape, and the MAIN that the loading screen stage runs (#381,
;;      engine/loader-cpc/loadscreen.asm), which has restarted the firmware
;;      itself and shows the screen this must not clear;
;;   1. loads each bank file GAME.B<n> (an AMSDOS file, load address 0x4000)
;;      straight into RAM bank n, paged at 0x4000 (gate array RAM
;;      configuration 0xC0+n) while the firmware reads it, as z88dk's own
;;      CPC bank loader does (lib/target/cpc/classic/loader.asm);
;;      a game with SUBs (#422, doc/design/SINGLE-USE-BLOBS.md): then loads each
;;      SUB file at its LOAD_ADDRESS (boot_load_subs);
;;      built with -DBOOT_WAIT_KEY (the MAIN of a game with LOADING_SCREEN
;;      ... WAIT_ANY_KEY, #436): then waits for a key and for no key, with
;;      the loading screen still shown, as loadscreen.asm does on cpc464;
;;      each file is closed with CAS IN ABANDON, not CAS IN CLOSE: on disc
;;      CLOSE turns the drive's motor off, and the next OPEN waits a second
;;      for it (on tape they are the same routine);
;;   2. switches the interrupts, the firmware and both ROMs off, and the
;;      motor of the disc drive, which nothing would turn off later (mode 1;
;;      built with -DBOOT_LS_MODE=<mode>, the MAIN of a game whose loading
;;      screen is in mode 0 or 2, #442: that mode, so that the loading
;;      screen stays as it is until step 4);
;;      from here on the stack grows down from BOOT_ORG;
;;      a game with SUBs: then runs them (boot_run_subs);
;;   3. unpacks the payload to MAIN_ORG (the build checks that the payload
;;      ends at or below it);
;;   4. clears 0x4000-0x7FFF and shows it as the screen (CRTC R12/R13);
;;   5. puts `ei; ret` at the IM 1 vector 0x0038, until init_interrupts()
;;      installs RAGE1's handler there;
;;   6. built with -DSHARED_BTILE_CELLS_BASE=<address> (#516): copies the
;;      block of BTile cells shared by the datasets, shared_btile_cells.bin,
;;      to that address, over itself;
;;   7. jumps to MAIN_ORG, the startup crt0-cpc-banked.asm.
;; There is no disc access after this: everything is loaded here.
;;
;; Built by Makefile-cpc-banked with z88dk-z80asm, -DBOOT_ORG and -DMAIN_ORG,
;; from the repository root, with -I for the directory where the build leaves
;; main.bin.zx0 (the main program, packed), shared_btile_cells.bin (step 6)
;; and boot_banks.inc:
;;   boot_banks: defb <bank> ...	; the banks to load, from banktool
;;   defc BOOT_NUM_BANKS = <count>
;; and, with -DBOOT_SUBS (a game with SUBs), boot_subs.inc, the SUB code
;; tools/loadertool.pl writes.

	org	BOOT_ORG

	defc	CAS_IN_OPEN	= 0xBC77	; B name length, HL name, DE 2K buffer
	defc	CAS_IN_DIRECT	= 0xBC83	; HL address: reads the whole file
	defc	CAS_IN_ABANDON	= 0xBC7D	; closes the file, the disc motor stays on
	defc	MC_START_PROGRAM = 0xBD16	; C ROM, HL entry: restarts the firmware
	defc	KL_ROM_WALK	= 0xBCCB	; starts the background ROMs
	defc	CAS_NOISY	= 0xBC6B	; A not 0: no cassette messages
	defc	GA_PORT		= 0x7F		; gate array (B of the out)
	defc	FDC_MOTOR	= 0xFA7E	; bit 0: the motor of the disc drives
	defc	KM_TEST_KEY	= 0xBB1E	; A key number: NZ if pressed
IFNDEF BOOT_LS_MODE
	defc	BOOT_LS_MODE	= 1		; the screen mode at step 2
ENDIF

IFDEF BOOT_NO_RESTART
	;; the CAS calls already read the tape, or the disc
	ld	a,1
	call	CAS_NOISY
ELSE

	;; RUN" leaves the firmware without its background ROMs: the CAS calls
	;; would go to the tape.  As z88dk's CPC startup does: restart the
	;; firmware (MC START PROGRAM) into boot_fw, walk the ROMs (AMSDOS
	;; takes over the CAS jumpblock) and give AMSDOS back the drive it ran
	;; GAME from (its workspace, pointed to by 0xBE7D, starts with it)
	ld	hl,(0xBE7D)
	ld	a,(hl)
	ld	(boot_drive + 1),a
	ld	c,0xFF			; no ROM: run boot_fw in RAM
	ld	hl,boot_fw
	call	MC_START_PROGRAM
boot_fw:
	call	KL_ROM_WALK
boot_drive:
	ld	a,0
	ld	hl,(0xBE7D)
	ld	(hl),a
ENDIF

	ld	hl,boot_banks
	ld	b,BOOT_NUM_BANKS
boot_next_bank:
	ld	a,b
	or	a
	jr	z,boot_banks_done
	push	bc
	push	hl
	ld	a,(hl)			; bank number n
	add	a,'0'
	ld	(boot_bank_name_digit),a
	ld	a,(hl)
	or	0xC0			; RAM configuration n: bank n at 0x4000
	ld	c,a
	ld	b,GA_PORT
	out	(c),c
	ld	b,boot_bank_name_end - boot_bank_name
	ld	hl,boot_bank_name
	ld	de,0x4000		; 2K buffer: the bank itself, overwritten next
	call	CAS_IN_OPEN
	jr	nc,boot_error
	ld	hl,0x4000
	call	CAS_IN_DIRECT
	jr	nc,boot_error
	call	CAS_IN_ABANDON
	ld	bc,GA_PORT * 256 + 0xC0	; RAM configuration 0: base RAM
	out	(c),c
	pop	hl
	pop	bc
	inc	hl
	dec	b
	jr	boot_next_bank

	;; a bank file is missing or unreadable: stay in the firmware, with
	;; base RAM paged, rather than run a half-loaded game
boot_error:
	ld	bc,GA_PORT * 256 + 0xC0
	out	(c),c
boot_hang:
	jr	boot_hang

boot_banks_done:
IFDEF BOOT_SUBS
	call	boot_load_subs
ENDIF
IFDEF BOOT_WAIT_KEY
boot_wait_key:
	call	boot_any_key
	jr	z,boot_wait_key
boot_wait_nokey:
	call	boot_any_key
	jr	nz,boot_wait_nokey
ENDIF
	di
	ld	bc,GA_PORT * 256 + 0x8C + BOOT_LS_MODE	; the mode, lower and upper ROM off
	out	(c),c
	ld	bc,GA_PORT * 256 + 0xC0	; base RAM
	out	(c),c
	ld	bc,FDC_MOTOR		; bit 0 of C is 0: motor off (no drive: nothing)
	out	(c),c

	;; the firmware's stack is in its RAM, where a SUB may run and the
	;; program is unpacked: below BOOT_ORG nothing is left at boot
	ld	sp,BOOT_ORG
IFDEF BOOT_SUBS
	call	boot_run_subs
ENDIF

	;; the program, unpacked to MAIN_ORG
	ld	hl,boot_payload
	ld	de,MAIN_ORG
	call	dzx0_standard

	;; the screen: 0x4000-0x7FFF cleared, CRTC R12 = 0x10 (16K page 1),
	;; R13 = 0
	ld	hl,0x4000
	ld	de,0x4001
	ld	bc,0x3FFF
	ld	(hl),0
	ldir
	ld	bc,0xBC0C
	out	(c),c
	ld	bc,0xBD10
	out	(c),c
	ld	bc,0xBC0D
	out	(c),c
	ld	bc,0xBD00
	out	(c),c

	ld	hl,0xC9FB		; 0x0038: ei (0xFB), ret (0xC9)
	ld	(0x0038),hl
	im	1
IFDEF SHARED_BTILE_CELLS_BASE
	jp	boot_copy_shared
ELSE
	jp	MAIN_ORG
ENDIF

	;; dzx0_standard, for the program and for the SUBs with COMPRESS=1
	INCLUDE	"engine/loader-zx128/asmloader.dzx0.snippet.asm.in"

IFDEF BOOT_SUBS
	INCLUDE	"boot_subs.inc"
ENDIF

IFDEF BOOT_WAIT_KEY
	;; NZ if any key 0-79 is pressed (KM TEST KEY keeps B)
boot_any_key:
	ld	b,80
boot_any_next:
	ld	a,b
	dec	a
	call	KM_TEST_KEY
	ret	nz
	djnz	boot_any_next
	ret
ENDIF

boot_bank_name:
	defm	"GAME.B"
boot_bank_name_digit:
	defm	"0"
boot_bank_name_end:

	INCLUDE	"boot_banks.inc"

IFDEF SHARED_BTILE_CELLS_BASE
	;; the last step: it may overwrite the boot stage and its stack, up to
	;; the end of the block here, so the code that does it is after the
	;; block (the build checks that SHARED_BTILE_CELLS_BASE is at or below
	;; BOOT_ORG: ldir never overtakes itself).  Both are before the
	;; payload, below the screen that step 4 clears
boot_shared:
	BINARY	"shared_btile_cells.bin"
boot_copy_shared:
	ld	hl,boot_shared
	ld	de,SHARED_BTILE_CELLS_BASE
	ld	bc,boot_copy_shared - boot_shared
	ldir
	jp	MAIN_ORG
ENDIF

boot_payload:
	BINARY	"main.bin.zx0"

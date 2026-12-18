;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; RAGE1 - Retro Adventure Game Engine, release 1
;; (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
;;
;; This code is published under a GNU GPL license version 3 or later.  See
;; LICENSE file in the distribution for details.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; crt0-cpc-banked.asm - startup of the cpc6128 (cpc-banked) main program,
;; memory map S (doc/MULTIPLATFORM-PLAN.md section 5.2, #406, #408).
;;
;; The program (code, data, bss) runs at CRT_ORG_CODE (0x8000) up to 0xFFFF.
;; It is not loaded there by AMSDOS: the boot stage
;; (engine/loader-cpc-banked/boot.asm) loads the bank files, switches the
;; firmware and both ROMs off, moves the program into place, puts the screen
;; at 0x4000 and an `ei; ret` at 0x0038, and jumps here.  So there is no
;; firmware to call or give back: no z88dk firmware prologue, no exx set
;; juggling, no interposer, no return to BASIC.  init_interrupts() installs
;; RAGE1's own IM1 handler later.  The stack (REGISTER_SP) is in low memory,
;; below 0x4000.  Derived from tests/lib/cpc/ticks_crt0.asm and the spike's
;; crt0 (#406).
;;
;; z88dk v2.3 (the CI image) names the classic CRT pieces included here .asm
;; and its BSS initialiser crt0_init_bss; v2.4 names them .inc and crt0_init.
;; Makefile-cpc-banked defines CRT_CLASSIC_ASM when the z88dk in use has the
;; .asm ones, as Makefile-cpc-flat does for its ticks startup.

	MODULE	cpc_banked_crt0

	defc	crt0 = 1
	INCLUDE	"zcc_opt.def"

	EXTERN	_main

	PUBLIC	__Exit
	PUBLIC	l_dcal

	defc	TAR__no_ansifont = 1
	defc	TAR__register_sp = 0x4000	; fallback; the build sets REGISTER_SP
	defc	TAR__clib_exit_stack_size = 0
	defc	TAR__crt_enable_eidi = 0	; init_interrupts() enables them
	defc	CRT_KEY_DEL = 12
	defc	__CPU_CLOCK = 4000000
	INCLUDE	"crt/classic/crt_rules.inc"

IF !DEFINED_CRT_ORG_CODE
	defc	CRT_ORG_CODE = 0x8000
ENDIF
	org	CRT_ORG_CODE

start:
	di
IF DEFINED_CRT_CLASSIC_ASM
	INCLUDE	"crt/classic/crt_init_sp.asm"
	call	crt0_init_bss
ELSE
	INCLUDE	"crt/classic/crt_init_sp.inc"
	call	crt0_init
ENDIF
	call	_main
__Exit:					; nothing to return to: stop here
	di
	halt

l_dcal:
	jp	(hl)

	;; the clib's firmware interposer (target/cpc/cpcrslib/firmware.asm)
	;; needs these two; there is no firmware after boot, so a firmware call
	;; stops the program here
	PUBLIC	cpc_enable_fw_exx_set
	PUBLIC	cpc_enable_process_exx_set
cpc_enable_fw_exx_set:
cpc_enable_process_exx_set:
	di
	halt

IF DEFINED_CRT_CLASSIC_ASM
	INCLUDE	"crt/classic/crt_runtime_selection.asm"
	INCLUDE	"crt/classic/crt_section.asm"
ELSE
	INCLUDE	"crt/classic/crt_runtime_selection.inc"
	INCLUDE	"crt/classic/crt_section.inc"
ENDIF

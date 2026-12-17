;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;
;; RAGE1 - Retro Adventure Game Engine, release 1
;; (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
;;
;; This code is published under a GNU GPL license version 3 or later.  See
;; LICENSE file in the distribution for details.
;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; ticks_crt0.asm - startup of the CPC tier U programs, run under z88dk-ticks
;; without a CPC (doc/testing/TEST-PLAN.md §6a).  Adapted from JSP's
;; tests/cpc/ticks_crt0.asm (external/jsp).
;;
;; `make -f Makefile-cpc-flat ticks` links the game's objects, built as for its
;; .dsk (same target, clib, CFLAGS and memory map), with this startup instead
;; of z88dk's CPC one: no firmware call, no ROM, nothing to load.  The binary
;; (org CRT_ORG_CODE) is loaded into the 64K of z88dk-ticks at its origin and
;; runs from `start` until it reaches `ticks_exit` (-end ticks_exit), which
;; rt_done() jumps to (tests/lib/rt/rt.c).
;;
;; What the program sees: 64K of RAM, zeros where the binary is not; the
;; lower ROM is RAM too, so the font the engine copies from 0x3800 is whatever
;; the binary holds there; the screen at 0xC000 is plain RAM; IN returns 0xFF
;; (no key pressed) and OUT reaches no device.  Interrupts: one every N
;; T-states with z88dk-ticks -int N, into the IM 1 handler that
;; init_interrupts() installs at 0x0038.
;;
;; The clib's firmware interposer needs the two cpc_enable_* entries; there
;; is no firmware here, so a call to them sets ticks_fw_called and stops the
;; program, and the runner reports it.
;;
;; z88dk v2.3 (the CI image) names the classic CRT pieces included here .asm
;; and its BSS initialiser crt0_init_bss; v2.4 names them .inc and crt0_init.
;; The ticks rule of Makefile-cpc-flat defines TICKS_CRT_CLASSIC_ASM when the
;; z88dk in use has the .asm ones.

	MODULE	ticks_crt0

	defc	crt0 = 1
	INCLUDE	"zcc_opt.def"

	EXTERN	_main

	PUBLIC	__Exit
	PUBLIC	l_dcal
	PUBLIC	ticks_exit
	PUBLIC	ticks_fw_called

	defc	TAR__no_ansifont = 1
	defc	TAR__register_sp = 0xA000	; fallback; the build sets REGISTER_SP
	defc	TAR__clib_exit_stack_size = 0
	defc	TAR__crt_enable_eidi = 0	; init_interrupts() enables them
	defc	CRT_KEY_DEL = 12
	defc	__CPU_CLOCK = 4000000
	INCLUDE	"crt/classic/crt_rules.inc"

IF !DEFINED_CRT_ORG_CODE
	defc	CRT_ORG_CODE = 0x1200
ENDIF
	org	CRT_ORG_CODE

start:
	di
IF DEFINED_TICKS_CRT_CLASSIC_ASM
	INCLUDE	"crt/classic/crt_init_sp.asm"
	call	crt0_init_bss
ELSE
	INCLUDE	"crt/classic/crt_init_sp.inc"
	call	crt0_init
ENDIF
	call	_main
__Exit:
ticks_exit:				; z88dk-ticks -end ticks_exit stops here
	di
	jr	ticks_exit

l_dcal:
	jp	(hl)

	PUBLIC	cpc_enable_fw_exx_set
	PUBLIC	cpc_enable_process_exx_set
cpc_enable_fw_exx_set:
cpc_enable_process_exx_set:
	ld	a,1
	ld	(ticks_fw_called),a
	jr	ticks_exit

ticks_fw_called:
	defb	0

IF DEFINED_TICKS_CRT_CLASSIC_ASM
	INCLUDE	"crt/classic/crt_runtime_selection.asm"
	INCLUDE	"crt/classic/crt_section.asm"
ELSE
	INCLUDE	"crt/classic/crt_runtime_selection.inc"
	INCLUDE	"crt/classic/crt_section.inc"
ENDIF

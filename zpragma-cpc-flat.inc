////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// COMPILE TIME CRT CONFIGURATION FOR CPC-FLAT (CPC464/664) BUILD
//
// The memory map is in etc/rage1-config.yml, memory_map.cpc_flat.
// Makefile-cpc-flat passes the code origin, CRT_ORG_CODE, with
// -pragma-define; the stack top, REGISTER_SP, is passed the same way only in
// JSP builds (JSP_CPC_CFLAGS, Makefile.common): a build without JSP
// (games/cpc-hello) does not set it.  CRT_STACK_SIZE is not set, so the
// classic startup makes no heap (#340, engine/src/memory.c).

// Disable interrupts at startup (the CPC firmware is live until RAGE1's
// CPC HAL disables it; EIDI=1 ensures we start with interrupts off while
// the engine initialises hardware).
#pragma output CRT_ENABLE_EIDI        = 1

// G8: firmware-free IM1 interrupt model (banking.md §3.5).  With this set, the
// +cpc CRT installs only a do-nothing IM1 stub at 0x0038 (no AMSDOS/firmware
// ISR, so the lower ROM is never paged in during an interrupt — avoiding the R2
// lower-ROM-font masking caveat).  RAGE1 then takes full ownership of IM1 in
// init_interrupts() (engine/src/interrupts.c), poking `jp rage1_cpc_isr` over
// 0x0038; that handler divides the ~300 Hz raster interrupt by six to a 50 Hz
// tick (engine/src/cpc/rage1_cpc_isr_body.inc).  Without this pragma the CRT
// would route interrupts through firmware tickers that page the lower ROM —
// undesirable for the engine.
#pragma output CRT_DISABLE_FIRMWARE_ISR = 1

// Standard no-file-system build (same as ZX48 profile).
#pragma output CRT_ENABLE_CLOSE       = 0
#pragma output CRT_ENABLE_RESTART     = 1

#pragma output CLIB_MALLOC_HEAP_SIZE  = 0
#pragma output CLIB_STDIO_HEAP_SIZE   = 0

#pragma output CLIB_FOPEN_MAX         = -1
#pragma output CLIB_OPEN_MAX          = -1

// NOTE: __MMAP = -1 (custom mmap) is intentionally NOT set here at Phase T2.
// The +cpc CRT defines __MMAP=0 in crt_rules.inc before pragmas are applied,
// which causes a "duplicate definition" error if we try to override it.
// The +cpc CRT's built-in section layout is used for Phase T2.
//
// Phase T2 uses mmap-cpc-flat.inc as a documentation artefact and for the
// section-check tool; it is NOT fed to the linker via __MMAP=-1 at this phase.
// A proper per-platform mmap hook (e.g. via --custom-crt or a +cpc z80asm
// passthrough) will be investigated for Phase T3/B5.
//
// #pragma output __MMAP = -1   <-- blocked at Phase T2; see above

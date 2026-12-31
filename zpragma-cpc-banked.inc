////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// COMPILE TIME CRT CONFIGURATION FOR THE CPC-BANKED (CPC 6128) BUILD
//
// Memory map S (doc/obsolete/MULTIPLATFORM-PLAN.md section 5.2, #408):
//   0x0000-0x003F  restart vectors; 0x0038 = the IM 1 handler's jump
//   0x0040-0x00FF  the stack, down from 0x0100 (#415)
//   0x0100-0x3FFF  dataset buffer, JSP's tables (at the top)
//   0x4000-0x7FFF  screen, and the window the banks 4-7 are paged into
//   0x8000-0xFFFF  the program: code, data, bss
// The program starts with crt0-cpc-banked.asm, after the boot stage
// (engine/loader-cpc-banked/boot.asm) has switched the firmware off.
//
// CRT_ORG_CODE comes from etc/rage1-config.yml
// (memory_map.cpc-banked.crt_org_code), REGISTER_SP (the stack top) is
// memory_map.cpc-banked.stack_top (CPC_STACK_TOP, Makefile.common, #415):
// Makefile-cpc-banked passes them with -pragma-define, so they are not set
// here.  CRT_STACK_SIZE is memory_map.cpc-banked.stack_size.

#pragma output CRT_STACK_SIZE         = 192

// no file system, no heaps
#pragma output CRT_ENABLE_CLOSE       = 0
#pragma output CRT_ENABLE_RESTART     = 1

#pragma output CLIB_MALLOC_HEAP_SIZE  = 0
#pragma output CLIB_STDIO_HEAP_SIZE   = 0

#pragma output CLIB_FOPEN_MAX         = -1
#pragma output CLIB_OPEN_MAX          = -1

// RAGE1's own memory map for the linker, mmap-cpc-banked.inc (staged as
// ./mmap.inc).  Set MMAP, not __MMAP: crt/classic/crt_rules.inc derives
// `defc __MMAP = MMAP` from it, while setting __MMAP directly collides with
// the CRT's own definition.
#pragma output MMAP                   = -1

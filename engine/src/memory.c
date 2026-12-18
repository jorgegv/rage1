////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include <stdlib.h>
#include <stdint.h>
#include <alloc.h>

#include "rage1/memory.h"
#include "rage1/debug.h"

#include "game_data.h"

/////////////////////////////////////
//
// Memory initialization
//
/////////////////////////////////////

// more memory related code and critical data in directory
// engine/src/lowmem/

// Memory allocator settings
#define MALLOC_HEAP_SIZE        BUILD_MAX_HEAP_SPRITE_USAGE

// memory init depends on the target

// in 128K mode, heap is at the top of the 0x5B00-0x7FFF area, just below the interrupt table
#ifdef BUILD_FEATURE_ZX_TARGET_128
    #define MALLOC_HEAP_START       ((unsigned char *)(RAGE1_CONFIG_INT128_IV_TABLE_ADDR - MALLOC_HEAP_SIZE))
#endif

// in 48K mode, we define a heap in the BSS segment
#ifdef BUILD_FEATURE_ZX_TARGET_48
    #define MALLOC_HEAP_START       (&_rage1_heap[0])
    unsigned char _rage1_heap[ MALLOC_HEAP_SIZE ];
#endif

// CPC (#340): no heap.  The heap is for SP1's sprites; JSP takes them from
// its pool and nothing else in RAGE1 allocates.  z88dk's classic CPC startup
// makes none either (CLIB_MALLOC_HEAP_SIZE is 0 and CRT_STACK_SIZE is not
// set, zpragma-cpc-flat.inc).  Its heap limit 0xA600 and floating point
// accumulator 0xA680 are fixed addresses, inside the program image or JSP's
// data block depending on the mode and the program size, and its floats call
// the firmware, which JSP's block overwrites: a CPC game must not use malloc
// nor floats.  Both fail to link (#369: no heap, so no _heap; no maths
// library, so no ___fs* routines).
#if defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC_FLAT ) || \
    defined( BUILD_FEATURE_PLATFORM_CPC6128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
    #define RAGE1_NO_HEAP
#endif

// memory initialization
#ifndef RAGE1_NO_HEAP
unsigned char *_malloc_heap;
#endif
void init_memory(void) {
#ifndef RAGE1_NO_HEAP
    _malloc_heap = MALLOC_HEAP_START;
    heap_init( MALLOC_HEAP_START, MALLOC_HEAP_SIZE );
#endif

// B7 step 9.2: widen to the canonical banked-platform predicate so cpc-banked
// also initialises the current-bank state (matches memory_switch_bank()'s guard
// in 00bswitch.c). Byte-identical on ZX; compiled out on ZX48/cpc-flat.
#if defined( BUILD_FEATURE_PLATFORM_ZX128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
    // initial memory bank
    memory_current_memory_bank = 0;
#endif
}

// trampoline function to call banked functions
// void memory_call_banked_function( uint8_t function_id )
// moved to engine/lowmem so that it is linked in low memory

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _MEMORY_H
#define _MEMORY_H

#include <stdint.h>

#include "features.h"

#include "rage1/game_state.h"

// memory subsystem initialization (heap, banks. etc.)
void init_memory(void);

// B5-4: guard updated from BUILD_FEATURE_ZX_TARGET_128 to the canonical
// banked-platform condition.  ZX 128 defines both macros; the new
// condition is equivalent there (byte-identical).  cpc-flat compiles out.
#if defined( BUILD_FEATURE_PLATFORM_ZX128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )

    extern uint8_t memory_current_memory_bank;
    // returns previous memory bank
    uint8_t memory_switch_bank( uint8_t bank_num ) __z88dk_fastcall;

    // ENGINE_CODE_MEMORY_BANK: reserved memory bank for banked functions
    // in engine code.  BANKED_FUNCTION_TABLE_BASE: base address of the
    // bank-switched 16K window where the engine banked-function table
    // lives.  DATASET_LOAD_BASE: base address from which a dataset is read
    // when its bank is paged into the swap window (same physical window as
    // the banked-function table; named separately so dataset code reads
    // semantically).
    // ZX 128: all three come from etc/rage1-config.yml
    // (banking.zx128.engine_code_memory_bank and .swap_window) via -D from
    // Makefile-zx128 (#407).

    // B6-3/B6-4: cpc-banked (CPC 6128) — Shape A.  Mirrors
    // banking.cpc-banked.engine_code_memory_bank / .swap_window in
    // etc/rage1-config.yml (DC1/DC3; banking.md §6).  The swap window is
    // 0x4000 (not 0xC000 as on ZX), because the CPC screen lives at
    // 0xC000 and that window cannot be paged.  RAM bank 4 holds the
    // engine banked-function table and banked code.
    #ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
        #ifndef ENGINE_CODE_MEMORY_BANK
            #define ENGINE_CODE_MEMORY_BANK	4
        #endif
        // BANKED_FUNCTION_TABLE_BASE / DATASET_LOAD_BASE are sourced from
        // etc/rage1-config.yml (memory_map.cpc-banked.banked_function_table_base /
        // .dataset_load_base) via -D from Makefile-cpc-banked; the fixed values
        // below are fallbacks for direct builds without the -D.
        #ifndef BANKED_FUNCTION_TABLE_BASE
            #define BANKED_FUNCTION_TABLE_BASE	0x4000
        #endif
        #ifndef DATASET_LOAD_BASE
            #define DATASET_LOAD_BASE		0x4000
        #endif
    #endif

    // function type definitions
    // types for all different function signatures used must be defined here
    typedef void (*banked_function_t)( void );
    typedef void (*banked_function_a16_t)( uint16_t arg );
    typedef uint8_t (*banked_function_a16_a8_r8_t)( uint16_t arg1, uint8_t arg2 );

    // trampoline functions to call banked functions
    // functions for all different function signatures used must exist
    void memory_call_banked_function( uint8_t function_id );
    void memory_call_banked_function_a16( uint8_t function_id, uint16_t arg );
    uint8_t memory_call_banked_function_a16_a8_r8( uint8_t function_id, uint16_t arg1, uint8_t arg2 );

    //////////////////////////////////////////////////////////////////////////
    // Definitions for engine banked functions are generated automatically
    // and included from here.  Not on cpc-banked: it has no banked engine
    // code yet (plan task 5.9), its banked_code functions are linked in the
    // program and called directly, as on cpc-flat (#412)
    //////////////////////////////////////////////////////////////////////////

    #ifndef BUILD_FEATURE_PLATFORM_CPC_BANKED
        #include "banked_function_defs.h"
    #endif

#endif // BUILD_FEATURE_PLATFORM_ZX128 || BUILD_FEATURE_PLATFORM_CPC_BANKED

#endif // _MEMORY_H

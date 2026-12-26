////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// The trampoline of animation_sequence_tick(), a file of its own: only in the
// games with animated BTiles, or that call it (ENGINE_LIB_CSRC, Makefile.common)

#include <stdint.h>

#include "rage1/memory.h"

#include "game_data.h"

#if defined( BUILD_FEATURE_PLATFORM_ZX128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
uint8_t memory_call_banked_function_a16_a8_r8( uint8_t function_id, uint16_t arg1, uint8_t arg2 ) {
    // pointer to table of functions in bank
    banked_function_a16_a8_r8_t *run_function = (banked_function_a16_a8_r8_t *) BANKED_FUNCTION_TABLE_BASE;

    uint8_t previous_memory_bank;
    uint8_t retval;

    // save current memory bank, get the bank number from the codeset info
    // table and switch to the proper bank
    previous_memory_bank = memory_switch_bank( ENGINE_CODE_MEMORY_BANK );

    // call the function
    retval = run_function[ function_id ]( arg1, arg2 );

    // switch back to previous memory bank
    memory_switch_bank( previous_memory_bank );

    return retval;
}
#endif // BUILD_FEATURE_PLATFORM_ZX128 || BUILD_FEATURE_PLATFORM_CPC_BANKED

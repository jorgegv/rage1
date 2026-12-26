////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// CPC backend, as input.c (on ZX, input_zx.h or the game has it).  A file of
// its own: only in the games that call it (ENGINE_LIB_CSRC, Makefile.common)

#include "features.h"

#include "rage1/input.h"

// ASCII -> cpct_keyID lookup table for input_lookup_key().  Only the
// characters RAGE1's defaults / menus need are mapped; any other character
// resolves to keyID 0.  keyID values come from cpctelera
// keyboard.h (mirrored as CPC_Key_* in rage1/input_cpc.h).
struct cpc_ascii_keyid_s {
    uint8_t          ascii;
    input_scancode_t keyid;
};

static const struct cpc_ascii_keyid_s cpc_ascii_keyid_table[] = {
    { 'Q', CPC_Key_Q     },
    { 'A', CPC_Key_A     },
    { 'O', CPC_Key_O     },
    { 'P', CPC_Key_P     },
    { ' ', CPC_Key_Space },
    { 'H', CPC_Key_H     },
    { 'Y', CPC_Key_Y     },
    { 'N', CPC_Key_N     },
    { '0', CPC_Key_0     },
    { 13,  CPC_Key_Return },
    { 27,  CPC_Key_Esc   },
};

#define CPC_ASCII_KEYID_TABLE_SIZE \
    ( sizeof( cpc_ascii_keyid_table ) / sizeof( cpc_ascii_keyid_table[0] ) )

// ASCII -> backend scancode (cpct_keyID) for udk population / key-redefine.
// Returns 0 for any unmapped character.
input_scancode_t input_lookup_key( uint8_t ascii ) {
    uint8_t i;
    for ( i = 0; i < CPC_ASCII_KEYID_TABLE_SIZE; i++ )
        if ( cpc_ascii_keyid_table[ i ].ascii == ascii )
            return cpc_ascii_keyid_table[ i ].keyid;
    return (input_scancode_t) 0;
}

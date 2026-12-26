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

// Walk the freshly-scanned status buffer for the first pressed key and return
// its cpct_keyID ( line | (mask << 8) ), or 0 if none is pressed.  Used by
// input_capture_scancode().
static input_scancode_t cpc_first_pressed_keyid( void ) {
    uint8_t line;
    for ( line = 0; line < 10; line++ ) {
        uint8_t status = cpct_keyboardStatusBuffer[ line ];
        if ( status != 0xFF ) {
            // at least one bit is 0 (pressed); find the lowest pressed bit
            uint8_t mask = 0x01;
            uint8_t b;
            for ( b = 0; b < 8; b++ ) {
                if ( ( status & mask ) == 0 )
                    return (input_scancode_t) ( line | ( (uint16_t) mask << 8 ) );
                mask <<= 1;
            }
        }
    }
    return (input_scancode_t) 0;
}

// Blocking raw keyboard scan for key-redefine flows: spin until exactly one
// key is detected, then return its cpct_keyID.  Mirrors the ZX
// input_capture_scancode() contract (returns the udk-storable scancode).
input_scancode_t input_capture_scancode( void ) __z88dk_fastcall {
    input_scancode_t keyid;
    do {
        cpct_scanKeyboard();
        keyid = cpc_first_pressed_keyid();
    } while ( keyid == 0 );
    return keyid;
}

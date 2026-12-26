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

// Block until at least one key is pressed.
void input_wait_key( void ) {
    do {
        cpct_scanKeyboard_f();
    } while ( ! cpct_isAnyKeyPressed_f() );
}

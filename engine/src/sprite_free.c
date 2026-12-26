////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// A file of its own: only in the games that call it (ENGINE_LIB_CSRC,
// Makefile.common)

#include "rage1/gfx.h"
#include "rage1/sprite.h"

void sprite_free( gfx_sprite_t *s ) __z88dk_fastcall {
    gfx_sprite_destroy( s );
}

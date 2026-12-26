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

#include "rage1/platform.h"

#include "rage1/btile.h"
#include "rage1/game_state.h"

#include "game_data.h"

void btile_remove( uint8_t row, uint8_t col, struct btile_s *b ) {
    uint8_t dr, dc, rmax, cmax;

    rmax = b->num_rows;
    cmax = b->num_cols;
    for ( dr = 0; dr < rmax; ++dr )
        for ( dc = 0; dc < cmax; ++dc ) {
            gfx_tile_put( row + dr, col + dc, GFX_DEFAULT_BG_ATTR, ' ' );
            SET_TILE_TYPE_AT( row + dr, col + dc, TT_DECORATION );
        }
}

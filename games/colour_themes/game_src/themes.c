////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// The colour themes on the ZX: COLOR MODE=FULL RUNTIME_MONO=1 in Game.gdata

#include "rage1/platform.h"
#include "rage1/game_state.h"

#include "themes.h"

uint8_t theme;
const uint8_t num_themes = 2;
char * const theme_names[] = { "Classic", "Colour " };

void set_theme( void ) {
    // one attribute for all, or 0: each cell has its own
    game_state.default_mono_attr = theme ? 0 : ( INK_WHITE | PAPER_BLACK );
}

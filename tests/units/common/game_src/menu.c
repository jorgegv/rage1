////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Menu of the tier U base game: selects the keyboard and returns at once,
// so a test program reaches the game loop with no input.

#include "features.h"

#include "rage1/controller.h"
#include "rage1/game_state.h"

void unit_menu_screen( void ) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
}

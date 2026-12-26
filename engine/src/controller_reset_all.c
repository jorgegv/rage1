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

#include "rage1/controller.h"
#include "rage1/game_state.h"

void controller_reset_all(void) {
   game_state.controller.type = CTRL_TYPE_UNDEFINED;
}

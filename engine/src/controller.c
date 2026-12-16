////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include "rage1/input.h"

#include "rage1/controller.h"
#include "rage1/game_state.h"
#include "rage1/debug.h"

/////////////////////////////////////
//
// Controller initialization
//
/////////////////////////////////////

void init_controllers(void) {
   // default keys: compile-time backend scancodes (rage1/input_zx.h,
   // rage1/input_cpc.h), no lookup at boot
   game_state.controller.keys.up    = KBD_UP;
   game_state.controller.keys.down  = KBD_DOWN;
   game_state.controller.keys.left  = KBD_LEFT;
   game_state.controller.keys.right = KBD_RIGHT;
   game_state.controller.keys.fire  = KBD_FIRE;
#if defined( BUILD_FEATURE_INPUT_BACKEND_CPC )
   // CPC: default to keyboard control so input works out of the box. A game's
   // MENU function may still override this (e.g. a controller-select
   // screen), but a game with no MENU function no longer boots with a
   // dead controller: with CTRL_TYPE_UNDEFINED (0) input_state_read() does
   // not dispatch, so the hero could not move at all (see
   // games/minimal_audio_cpc regression).
   game_state.controller.type = CTRL_TYPE_KEYBOARD;
#else
   // ZX: undefined until the game's MENU function selects a controller
   game_state.controller.type = CTRL_TYPE_UNDEFINED;
#endif
}

uint8_t controller_read_state(void) {
#if defined( BUILD_FEATURE_INPUT_BACKEND_ZX )
   INPUT_RETURN_STATE_READ( game_state.controller.type, &game_state.controller.keys );
#else
   return input_state_read( game_state.controller.type, &game_state.controller.keys );
#endif
}

uint8_t controller_pause_key_pressed(void) {
   return input_key_pressed( INPUT_SCANCODE_PAUSE );
}

void controller_reset_all(void) {
   game_state.controller.type = CTRL_TYPE_UNDEFINED;
}

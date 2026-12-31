////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Codeset 0 of the tier U program "banking" (U-banking-04,
// doc/testing/TEST-PLAN.md 6.15). Codeset code cannot call rt (it is linked
// on its own, at 0xC000 in its bank), so each function leaves a marker in
// game_state.custom_data, reached through the codeset assets struct at
// 0xC000 (doc/manual/12-GAME-FUNCTIONS.md CUSTOM_STATE_DATA), which home code checks:
// custom_data[0]/[1] are set by the custom functions, [2]..[5] count the
// MENU, INTRO, GAME_END and GAME_OVER calls, [6]/[7] get the argument of
// the crumb action (U-banking-07).

#include <stdint.h>

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/controller.h"
#include "rage1/crumb.h"
#include "rage1/game_state.h"

#define CS_DATA		( ( ( struct codeset_assets_s * ) 0xC000 )->game_state->custom_data )

void bk_cs_f0( void ) {
    CS_DATA[ 0 ] = 0xA0;
}

void bk_cs_f1( void ) {
    CS_DATA[ 1 ] = 0xA1;
}

// the menu also does what the base game's menu does: keyboard, no wait
void bk_cs_menu( void ) {
    ( ( struct codeset_assets_s * ) 0xC000 )->game_state->controller.type = CTRL_TYPE_KEYBOARD;
    CS_DATA[ 2 ]++;
}

void bk_cs_intro( void ) {
    CS_DATA[ 3 ]++;
}

void bk_cs_game_end( void ) {
    CS_DATA[ 4 ]++;
}

void bk_cs_game_over( void ) {
    CS_DATA[ 5 ]++;
}

// crumb action of crumb type CsPill (CRUMB_TYPE ... CODESET=0): keeps the
// crumb type pointer it is called with
void bk_cs_crumb( struct crumb_info_s *c ) {
    CS_DATA[ 6 ] = ( uint16_t ) c & 0xFF;
    CS_DATA[ 7 ] = ( uint16_t ) c >> 8;
}

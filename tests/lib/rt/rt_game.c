////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// rt_reset_game(): back to the initial game state from a USER_GAME_INIT or
// USER_GAME_LOOP hook (TEST-PLAN.md 3.5). It repeats what run_main_game_loop()
// (engine/src/game_loop.c) does around the USER_GAME_INIT hook, through the
// same public engine functions; the engine is not modified. The current
// screen is exited first, so that its enemy sprites are freed before
// game_state_reset_initial() allocates the initial screen's again.

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/map.h"
#include "rage1/hero.h"
#include "rage1/inventory.h"
#ifdef BUILD_FEATURE_TRACKER
#include "rage1/tracker.h"
#endif
#include "rage1/memory.h"

#include "game_data.h"

#include "rt.h"

void rt_reset_game( void ) {
    map_exit_screen( game_state.current_screen_ptr );
    game_state_reset_initial();
#ifdef BUILD_FEATURE_SCREEN_AREA_LIVES_AREA
    hero_update_lives_display();
#endif
#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE_USE_HEALTH_DISPLAY_FUNCTION
    HERO_HEALTH_DISPLAY_FUNCTION();
#endif
#ifdef BUILD_FEATURE_INVENTORY
    inventory_show();
#endif
#ifdef BUILD_FEATURE_TRACKER
    tracker_select_song( TRACKER_IN_GAME_SONG );
    tracker_rewind();
    tracker_start();
#endif
}

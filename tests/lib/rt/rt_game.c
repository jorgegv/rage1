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
// USER_GAME_LOOP hook (TEST-PLAN.md 3.5), through public engine functions
// only; the engine is not modified.
//
// The current screen is left first, the way game_state_switch_to_next_screen()
// (engine/src/game_state.c) leaves it: hero, enemies and bullets are moved
// off-screen, and only then map_exit_screen() frees the enemy sprites (SP1's
// sp1_DeleteSpr() needs a sprite that is not displayed; freeing displayed
// sprites corrupts the screen and can hang the game). This also frees them
// before game_state_reset_initial() allocates the initial screen's again.
// Then it repeats what run_main_game_loop() (engine/src/game_loop.c) does
// around the USER_GAME_INIT hook.

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/map.h"
#include "rage1/hero.h"
#include "rage1/enemy.h"
#include "rage1/bullet.h"
#include "rage1/inventory.h"
#ifdef BUILD_FEATURE_TRACKER
#include "rage1/tracker.h"
#endif
#include "rage1/memory.h"

#include "game_data.h"

#include "rt.h"

void rt_reset_game( void ) {
    hero_move_offscreen();
    enemy_move_offscreen_all(
        game_state.current_screen_ptr->enemy_data.num_enemies,
        game_state.current_screen_ptr->enemy_data.enemies
    );
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
    bullet_move_offscreen_all();
#endif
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

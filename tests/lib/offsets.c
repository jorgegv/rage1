////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Struct field offsets and sizes for JNEXT test scripts (TEST-PLAN.md 3.6).
//
// Never linked into a game: tests/lib/offsets.sh compiles this file with the
// flags and generated headers of the build just made, and jdspp.pl reads the
// constants from its listing and emits them as script variables, e.g.
// "var OFF_HERO_LIVES = 18", used as mem[@game_state + OFF_HERO_LIVES].
//
// Every constant is "const uint16_t OFF_<NAME>" (a field offset) or
// "const uint16_t SIZE_<NAME>" (a struct size). Fields that exist only with
// some feature are guarded with the same BUILD_FEATURE_* as the struct.
// Add the fields scripts need here; the variable name is the C name.

#include <stdint.h>
#include <stddef.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/map.h"
#include "rage1/enemy.h"
#include "rage1/bullet.h"
#include "rage1/crumb.h"

#include "game_data.h"

// struct game_state_s
const uint16_t OFF_CURRENT_SCREEN	= offsetof( struct game_state_s, current_screen );
const uint16_t OFF_WARP_NEXT_SCREEN	= offsetof( struct game_state_s, warp_next_screen.num_screen );
const uint16_t OFF_CURRENT_SCREEN_PTR	= offsetof( struct game_state_s, current_screen_ptr );
const uint16_t OFF_ASSET_STATE_TABLE_PTR	= offsetof( struct game_state_s, current_screen_asset_state_table_ptr );
const uint16_t OFF_ACTIVE_DATASET	= offsetof( struct game_state_s, active_dataset );
const uint16_t OFF_HERO_X		= offsetof( struct game_state_s, hero.position.x.part.integer );
const uint16_t OFF_HERO_Y		= offsetof( struct game_state_s, hero.position.y.part.integer );
const uint16_t OFF_HERO_LIVES		= offsetof( struct game_state_s, hero.health.num_lives );
const uint16_t OFF_HERO_HEALTH		= offsetof( struct game_state_s, hero.health.health_amount );
const uint16_t OFF_HERO_FLAGS		= offsetof( struct game_state_s, hero.flags );
const uint16_t OFF_HERO_LAST_DIR	= offsetof( struct game_state_s, hero.movement.last_direction );
const uint16_t OFF_HERO_IMMUNITY_TIMER	= offsetof( struct game_state_s, hero.health.immunity_timer );
const uint16_t OFF_HERO_SPRITE		= offsetof( struct game_state_s, hero.sprite );
const uint16_t OFF_ACTIVE_BULLETS	= offsetof( struct game_state_s, bullet.active_bullets );
const uint16_t OFF_FLAGS		= offsetof( struct game_state_s, flags );
const uint16_t OFF_LOOP_FLAGS		= offsetof( struct game_state_s, loop_flags );
const uint16_t OFF_GAME_EVENTS		= offsetof( struct game_state_s, game_events );
const uint16_t OFF_USER_FLAGS		= offsetof( struct game_state_s, user_flags );
const uint16_t OFF_OWNED_ITEMS		= offsetof( struct game_state_s, inventory.owned_items );
const uint16_t OFF_ENEMIES_ALIVE	= offsetof( struct game_state_s, enemies_alive );
const uint16_t OFF_ENEMIES_KILLED	= offsetof( struct game_state_s, enemies_killed );
const uint16_t OFF_BEEPER_FX		= offsetof( struct game_state_s, beeper_fx );
const uint16_t OFF_TRACKER_FX		= offsetof( struct game_state_s, tracker_fx );
const uint16_t OFF_CONTROLLER_TYPE	= offsetof( struct game_state_s, controller.type );
const uint16_t OFF_CONTROLLER_KEYS_UP	= offsetof( struct game_state_s, controller.keys.up );
const uint16_t OFF_CONTROLLER_KEYS_DOWN	= offsetof( struct game_state_s, controller.keys.down );
const uint16_t OFF_CONTROLLER_KEYS_LEFT	= offsetof( struct game_state_s, controller.keys.left );
const uint16_t OFF_CONTROLLER_KEYS_RIGHT	= offsetof( struct game_state_s, controller.keys.right );
const uint16_t OFF_CONTROLLER_KEYS_FIRE	= offsetof( struct game_state_s, controller.keys.fire );
#ifdef BUILD_FEATURE_GAME_TIME
const uint16_t OFF_GAME_TIME		= offsetof( struct game_state_s, game_time );
#endif
#ifdef BUILD_FEATURE_CUSTOM_STATE_DATA
const uint16_t OFF_CUSTOM_DATA		= offsetof( struct game_state_s, custom_data );
#endif
const uint16_t SIZE_GAME_STATE		= sizeof( struct game_state_s );

// struct map_screen_s
const uint16_t OFF_SCREEN_NUM		= offsetof( struct map_screen_s, global_screen_num );
const uint16_t OFF_SCREEN_NUM_ENEMIES	= offsetof( struct map_screen_s, enemy_data.num_enemies );
const uint16_t OFF_SCREEN_ENEMIES	= offsetof( struct map_screen_s, enemy_data.enemies );

// struct enemy_info_s
const uint16_t OFF_ENEMY_SPRITE		= offsetof( struct enemy_info_s, sprite );
const uint16_t OFF_ENEMY_NUM_GRAPHIC	= offsetof( struct enemy_info_s, num_graphic );
const uint16_t OFF_ENEMY_X		= offsetof( struct enemy_info_s, position.x.part.integer );
const uint16_t OFF_ENEMY_Y		= offsetof( struct enemy_info_s, position.y.part.integer );
const uint16_t OFF_ENEMY_STATE_INDEX	= offsetof( struct enemy_info_s, state_index );
const uint16_t SIZE_ENEMY_INFO		= sizeof( struct enemy_info_s );

// struct bullet_state_data_s, array bullet_state_data[] (SIZE_BULLETS is 0
// without a weapon, so scripts may always use it)
const uint16_t OFF_BULLET_SPRITE	= offsetof( struct bullet_state_data_s, sprite );
const uint16_t OFF_BULLET_X		= offsetof( struct bullet_state_data_s, position.x.part.integer );
const uint16_t OFF_BULLET_Y		= offsetof( struct bullet_state_data_s, position.y.part.integer );
const uint16_t OFF_BULLET_FLAGS		= offsetof( struct bullet_state_data_s, flags );
const uint16_t SIZE_BULLET_STATE_DATA	= sizeof( struct bullet_state_data_s );
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
const uint16_t SIZE_BULLETS		= BULLET_MAX_BULLETS * sizeof( struct bullet_state_data_s );
#else
const uint16_t SIZE_BULLETS		= 0;
#endif

// struct asset_state_s, array current_screen_asset_state_table_ptr[]
const uint16_t SIZE_ASSET_STATE		= sizeof( struct asset_state_s );

// struct crumb_info_s, array all_crumb_types[]
#ifdef BUILD_FEATURE_CRUMBS
const uint16_t OFF_CRUMB_COUNTER	= offsetof( struct crumb_info_s, counter );
const uint16_t SIZE_CRUMB_INFO		= sizeof( struct crumb_info_s );
#endif

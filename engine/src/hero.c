////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

// hero.c

#include "rage1/input.h"
// G7: ZX arch include routed through the platform shim (byte-identical on ZX,
// compiles under +cpc — see rage1/platform.h).
#include "rage1/platform.h"

#include "rage1/hero.h"
#include "rage1/game_state.h"
#include "rage1/btile.h"
#include "rage1/screen.h"
#include "rage1/sprite.h"
#include "rage1/debug.h"
#include "rage1/interrupts.h"
#include "rage1/bullet.h"
#include "rage1/hotzone.h"
#include "rage1/util.h"
#include "rage1/dataset.h"
#include "rage1/memory.h"
#include "rage1/crumb.h"
#include "rage1/enemy.h"

#include "game_data.h"

/////////////////////////////
// Hero definition
/////////////////////////////

struct hero_info_s hero_startup_data = {
    NULL,	// sprite ptr - will be initialized at program startup
    HERO_SPRITE_ID,
#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE
    {	// damage mode
        HERO_NUM_LIVES,
        HERO_HEALTH_MAX,
        HERO_ENEMY_DAMAGE,
        HERO_IMMUNITY_PERIOD,
    },
#endif
    {	// animation
        HERO_SPRITE_SEQUENCE_UP,
        HERO_SPRITE_SEQUENCE_DOWN,
        HERO_SPRITE_SEQUENCE_LEFT,
        HERO_SPRITE_SEQUENCE_RIGHT,
        HERO_SPRITE_ANIMATION_DELAY,
        HERO_SPRITE_SEQUENCE_DOWN, 0, 0, NULL,
        HERO_SPRITE_STEADY_FRAME_UP,
        HERO_SPRITE_STEADY_FRAME_DOWN,
        HERO_SPRITE_STEADY_FRAME_LEFT,
        HERO_SPRITE_STEADY_FRAME_RIGHT,
    },
    { .x.value = 0, .y.value = 0, .xmax = 0, .ymax = 0 },	// position - will be reset when entering a screen, including the first one
    {	// movement
        .last_direction = MOVE_NONE,
        .dx.value = HERO_MOVE_HSTEP,
        .dy.value = HERO_MOVE_VSTEP,
        .dx_diag.value = HERO_MOVE_HSTEP_DIAG,
        .dy_diag.value = HERO_MOVE_VSTEP_DIAG,
    },
    {	// health
        HERO_NUM_LIVES,
        HERO_HEALTH_MAX,
        0, // immunity timer
    },
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
    0 | BULLET_INITIAL_ENABLE,		// flags
#else
    0,					// flags
#endif
};

void init_hero(void) {
    // we need to prepopulate this
    memcpy( &game_state.hero, &hero_startup_data, sizeof( hero_startup_data ) );
    hero_init_sprites();
}

// resets hero position after being killed
void hero_reset_position(void) {
    // reset animation sequence
    game_state.hero.animation.current_sequence = game_state.hero.animation.sequence_down;
    game_state.hero.animation.current_frame = 0;

    // set pointer to steady frame down
    game_state.hero.animation.last_frame_ptr = home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ HERO_SPRITE_STEADY_FRAME_DOWN ];
    SET_HERO_FLAG( game_state.hero, F_HERO_STEADY );
    game_state.hero.movement.last_direction = MOVE_DOWN;

    // set initial position and move it there
    hero_set_position_x( &game_state.hero, game_state.current_screen_ptr->hero_data.startup_x );
    hero_set_position_y( &game_state.hero, game_state.current_screen_ptr->hero_data.startup_y );
    gfx_sprite_move_pixel(
        game_state.hero.sprite,
        &game_area,
        game_state.hero.animation.last_frame_ptr,
        game_state.hero.position.x.part.integer,
        game_state.hero.position.y.part.integer
    );

    // G8 (CPC direct-write renderer): cache the steady frame in last_frame_ptr
    // so the deferred hero_draw() (requested by game_loop.c's F_GAME_START
    // block on CPC, after map_draw_screen() clears the area) has a valid frame
    // to draw.  On the ZX/SP1 backend the hero is a composited sprite LAYER and
    // survives the tile-layer clear, so no deferred redraw happens and this
    // cache is unnecessary — hence guarded out (ZX byte-identical).
#if defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC6128 )
    game_state.hero.animation.last_frame_ptr =
        home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ HERO_SPRITE_STEADY_FRAME_DOWN ];
#endif
}

// X and Y setting functions - take care of setting XMAX and YMAX also.
// x/y are pos_int_t: uint8_t on ZX (byte-identical), uint16_t on CPC so the
// hero can be placed across the full 320-px width (G8a).
void hero_set_position_x( struct hero_info_s *h, pos_int_t x ) {
    h->position.x.value = FFP_FROM_PIXEL( x );
    h->position.xmax = h->position.x.part.integer + HERO_SPRITE_WIDTH - 1;
}

void hero_set_position_y( struct hero_info_s *h, pos_int_t y ) {
    h->position.y.value = FFP_FROM_PIXEL( y );
    h->position.ymax = h->position.y.part.integer + HERO_SPRITE_HEIGHT - 1;
}

// this is initialized on startup, it is used when resetting the hero state
gfx_sprite_t *hero_sprite;

// resets hero state at game startup
void hero_reset_all(void) {
    struct hero_info_s *h;

    h = &game_state.hero;

    // bulk copy from data. Sprite ptr gets trashed
    memcpy( h, &hero_startup_data, sizeof( hero_startup_data ) );
    // ...but we saved it in initialization, so restore it
    h->sprite = hero_sprite;

    // set flags
    SET_HERO_FLAG( *h, F_HERO_ALIVE );

    // set default animation sequence and reset position
    hero_reset_position();
}

void hero_draw( void ) {
    gfx_sprite_move_pixel(
        game_state.hero.sprite,
        &game_area,
        game_state.hero.animation.last_frame_ptr,
        game_state.hero.position.x.part.integer,
        game_state.hero.position.y.part.integer
    );
}

//
// void hero_animate_and_move( void )
// moved to banked_code
//

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
void hero_shoot_bullet( void ) {

    // only do anything if the hero can shoot and there are bullet slots available!
    if ( CAN_HERO_SHOOT( game_state.hero ) && ( game_state.bullet.active_bullets < BULLET_MAX_BULLETS ) ) {

        // If we are in the reload period, ignore fire actions
        if ( game_state.bullet.reloading ) {
            game_state.bullet.reloading--;
            return;
        }

#ifdef BUILD_FEATURE_HERO_WEAPON_AUTOFIRE
        // For Autofire, we just spit out the next bullet quickly as long as
        // the user keeps the FIRE button pressed
        if ( game_state.controller.state & INPUT_STATE_FIRE ) {
            bullet_add();
            game_state.bullet.reloading = game_state.bullet.reload_delay;
        }
#else
        // When Autofire is not used, we want the user to press and release
        // for each shot.  For this, we only check 2 cases: either the user
        // is pressing and was not pressing before (FIRE edge -> launch a
        // new bullet), or the user was pressing before and is not pressing
        // now (RELEASE edge -> reset state).  All other cases do not matter
        // and are ignored

        // Case 1:
        if ( ( game_state.controller.state & INPUT_STATE_FIRE ) && ( ! game_state.bullet.firing ) ) {
            game_state.bullet.firing++;
            bullet_add();
            game_state.bullet.reloading = game_state.bullet.reload_delay;
        }

        // Case 2:
        if ( ( ! ( game_state.controller.state & INPUT_STATE_FIRE ) ) && game_state.bullet.firing ) {
            game_state.bullet.firing = 0;
        }
#endif
    }

}
#endif

#ifdef BUILD_FEATURE_HERO_CHECK_TILES_BELOW
void hero_check_tiles_below(void) {
    uint8_t i,j,r,c,tile_type;

#ifdef BUILD_FEATURE_INVENTORY
    uint8_t item;
    struct item_location_s *item_loc;
#endif

#ifdef BUILD_FEATURE_CRUMBS
    uint8_t crumb_type;
    struct crumb_location_s *crumb_loc;
#endif

#ifdef BUILD_FEATURE_HARMFUL_BTILES
    uint8_t harmful = 0;
#endif

    // run all chars and search for items: the hero's footprint in cells
    // comes from its pixel size, not from the sprite's drawn size (SP1
    // sprites have an extra row and column), and its top left cell from
    // its current position, not from the sprite's: the sprite is moved
    // there at the end of the game loop (#170). The footprint is every
    // cell the hero overlaps, from x >> 3 to ( x + width - 1 ) >> 3 (and
    // the same for y): one more column and row when it is not on a cell
    // boundary (#264)

    i = (uint8_t) ( ( game_state.hero.position.y.part.integer & 7 ) + ( HERO_SPRITE_HEIGHT + 7 ) ) >> 3;
    while ( i-- ) {
        r = ( game_state.hero.position.y.part.integer >> 3 ) + i;
        j = (uint8_t) ( ( game_state.hero.position.x.part.integer & 7 ) + ( HERO_SPRITE_WIDTH + 7 ) ) >> 3;
        while ( j-- ) {
            c = ( game_state.hero.position.x.part.integer >> 3 ) + j;
            tile_type = GET_TILE_TYPE_AT( r, c );

#ifdef BUILD_FEATURE_INVENTORY
            if ( tile_type == TT_ITEM ) {

                // get item location and number
                item_loc = map_get_item_location_at_position( game_state.current_screen_ptr, r, c );
                item = item_loc->item_num;

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
    #ifndef BUILD_FEATURE_HERO_WEAPON_ALWAYS_ENABLED
                // if the item grabbed is the weapon, arm the hero
                if ( item == WEAPON_ITEM_NUM )
                    SET_HERO_FLAG( game_state.hero, F_HERO_CAN_SHOOT );
    #endif
#endif

                // add item to inventory
                inventory_add_item( &game_state.inventory, all_items[ item ].item_id );

                // mark the item as inactive
                RESET_ITEM_FLAG( all_items[ item ], F_ITEM_ACTIVE );

                // remove item from screen - items always have their btiles in home dataset
                btile_remove( item_loc->row, item_loc->col, &home_assets->all_btiles[ all_items[ item ].btile_num ] );

                // update inventory on screen (show)
                inventory_show();

                // set event
                SET_GAME_EVENT( E_ITEM_WAS_GRABBED );
            }
#endif // BUILD_FEATURE_INVENTORY

#ifdef BUILD_FEATURE_CRUMBS
            if ( ( tile_type & TT_CRUMB ) == TT_CRUMB ) {

                // get crumb location and type (low nibble)
                crumb_loc = map_get_crumb_location_at_position( game_state.current_screen_ptr, r, c );
                crumb_type = tile_type & 0x0F;

                // do the crumb actions, but onlu if the player has all the
                // items indicated in the inventory mask for this crumb
                // type.  This works even if the inventory_mask is 0 (i.e. 
                // no items are needed for grabbing this crumb type),
                // because we check that the masked value equals the mask
                if ( ( game_state.inventory.owned_items & all_crumb_types[ crumb_type ].required_items ) == all_crumb_types[ crumb_type ].required_items ) {
                    // do action for the grabbed crumb
                    crumb_was_grabbed( crumb_type );

                    // mark the crumb as inactive
                    RESET_CRUMB_FLAG( game_state.current_screen_asset_state_table_ptr[ crumb_loc->state_index ].asset_state, F_CRUMB_ACTIVE );

                    // remove crumb from screen - crumb types always have their btiles in home dataset
                    btile_remove( crumb_loc->row, crumb_loc->col, &home_assets->all_btiles[ all_crumb_types[ crumb_type ].btile_num ] );

                    // set event
                    SET_GAME_EVENT( E_CRUMB_WAS_GRABBED );
                }
            }
#endif // BUILD_FEATURE_CRUMBS

#ifdef BUILD_FEATURE_HARMFUL_BTILES
            if ( tile_type == TT_HARMFUL ) {
                harmful = 1;
            }
#endif // BUILD_FEATURE_HARMFUL_BTILES

        }
    }

#ifdef BUILD_FEATURE_HARMFUL_BTILES
    // at most one hit per tick, after all cells under the hero have been
    // checked: a hit may move the hero
#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE
    // no damage while the hero is immune
    if ( IS_HERO_IMMUNE( game_state.hero ) )
        harmful = 0;
#endif
    if ( harmful )
        hero_handle_hit();
#endif // BUILD_FEATURE_HARMFUL_BTILES
}
#endif // BUILD_FEATURE_HERO_CHECK_TILES_BELOW

#ifdef BUILD_FEATURE_SCREEN_AREA_LIVES_AREA
// printing context
gfx_print_ctx_t lives_display_ctx = GFX_PRINT_CTX_INIT(lives_area, GFX_DEFAULT_BG_ATTR);

void hero_update_lives_display(void) {
    uint8_t col;
    uint8_t n;

    // clear the area
    gfx_clear_rect( &lives_area, GFX_DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );

    // draw one tile per live, while the tile starts inside the area (one
    // that only partly fits is clipped by btile_draw)
    col = LIVES_AREA_LEFT;
    n = game_state.hero.health.num_lives;
    while ( n-- && ( col <= LIVES_AREA_RIGHT ) ) {
        btile_draw( LIVES_AREA_TOP, col, &home_assets->all_btiles[ HERO_LIVES_BTILE_NUM ], TT_DECORATION, &lives_area );
        col += home_assets->all_btiles[ HERO_LIVES_BTILE_NUM ].num_cols;
    }
}
#endif

void hero_move_offscreen(void) {
    gfx_sprite_park( game_state.hero.sprite );
}

// Hero Sprites initialization function
void hero_init_sprites(void) {
    game_state.hero.sprite = hero_sprite = gfx_sprite_create(
        HERO_SPRITE_HEIGHT >> 3,
        HERO_SPRITE_WIDTH >> 3
    );
}

#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE
void hero_handle_hit ( void ) {
    // do the damage calculation in signed 16 bits, so that we can check if
    // health < 0
    int16_t health_amount = game_state.hero.health.health_amount;

    // the game is already over (another hit in this game-loop pass): no
    // more damage, or lives would wrap from 0 to 255
    if ( GET_GAME_FLAG( F_GAME_OVER ) )
        return;

    health_amount -= game_state.hero.damage_mode.enemy_damage;
    if ( health_amount <= 0 ) {
        SET_GAME_EVENT( E_HERO_DIED );
        if ( ! --game_state.hero.health.num_lives )
            SET_GAME_FLAG( F_GAME_OVER );
        else {
            // reset hero health counter
            game_state.hero.health.health_amount = game_state.hero.damage_mode.health_max;
            enemy_reset_position_all(
                game_state.current_screen_ptr->enemy_data.num_enemies,
                game_state.current_screen_ptr->enemy_data.enemies
            );
            hero_reset_position();
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
            bullet_reset_all();
#endif
#ifdef BUILD_FEATURE_SCREEN_AREA_LIVES_AREA
            hero_update_lives_display();
#endif
#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE_USE_HEALTH_DISPLAY_FUNCTION
            HERO_HEALTH_DISPLAY_FUNCTION();
#endif
            SET_HERO_FLAG( game_state.hero, F_HERO_ALIVE );
        }
    } else {
        SET_GAME_EVENT( E_HERO_WAS_HIT );
        game_state.hero.health.health_amount -= game_state.hero.damage_mode.enemy_damage;
        if ( game_state.hero.damage_mode.immunity_period ) {
            SET_HERO_FLAG( game_state.hero, F_HERO_IMMUNE );
            game_state.hero.health.immunity_timer = game_state.hero.damage_mode.immunity_period;
        }
#ifdef BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE_USE_HEALTH_DISPLAY_FUNCTION
        HERO_HEALTH_DISPLAY_FUNCTION();
#endif
    }
}

void hero_do_immunity_expiration( void ) {
    if ( game_state.hero.health.immunity_timer )
        // if immunity timer has expired, reset IMMUNE flag
        if ( ! --game_state.hero.health.immunity_timer )
            RESET_HERO_FLAG( game_state.hero, F_HERO_IMMUNE );
}

#else

// simple hit handling with default damage mode
void hero_handle_hit ( void ) {
    // the game is already over (another hit in this game-loop pass): no
    // more damage, or lives would wrap from 0 to 255
    if ( GET_GAME_FLAG( F_GAME_OVER ) )
        return;

    SET_GAME_EVENT( E_HERO_DIED );
    if ( ! --game_state.hero.health.num_lives )
        SET_GAME_FLAG( F_GAME_OVER );
    else {
        enemy_reset_position_all(
            game_state.current_screen_ptr->enemy_data.num_enemies,
            game_state.current_screen_ptr->enemy_data.enemies
        );
        hero_reset_position();
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
        bullet_reset_all();
#endif
#ifdef BUILD_FEATURE_SCREEN_AREA_LIVES_AREA
        hero_update_lives_display();
#endif
        SET_HERO_FLAG( game_state.hero, F_HERO_ALIVE );
    }
}

#endif	// BUILD_FEATURE_HERO_ADVANCED_DAMAGE_MODE

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include <stdint.h>

#include "rage1/bullet.h"
#include "rage1/hero.h"
#include "rage1/game_state.h"
#include "rage1/screen.h"
#include "rage1/util.h"
#include "rage1/debug.h"
#include "rage1/sprite.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
void init_bullets( void ) {
    bullet_init_sprites();
}

void bullet_redraw_all( void ) {
    uint8_t i;
    struct bullet_info_s *bi;
    struct bullet_state_data_s *bs;

    bi = &game_state.bullet;
    if ( ! bi->active_bullets )
        return;

    i = BULLET_MAX_BULLETS;
    while ( i-- ) {
        bs = &bi->bullets[ i ];

        // skip if it's not active
        if ( IS_BULLET_ACTIVE( *bs ) ) {
            if ( BULLET_MOVE_OFFSCREEN( *bs ) ) {
                gfx_sprite_park( bs->sprite );
                RESET_BULLET_FLAG( *bs, F_BULLET_MOVE_OFFSCREEN );
                RESET_BULLET_FLAG( *bs, F_BULLET_ACTIVE );
                game_state.bullet.active_bullets--;
            }
            if ( BULLET_NEEDS_REDRAW( *bs ) ) {
                gfx_sprite_move_pixel( bs->sprite, &game_area, bs->frame, bs->position.x.part.integer, bs->position.y.part.integer );
                RESET_BULLET_FLAG( *bs, F_BULLET_NEEDS_REDRAW );
            }
        }
    }
}

void bullet_reset_all(void) {
    uint8_t i;
    gfx_sprite_t *save;

    i = BULLET_MAX_BULLETS;
    while ( i-- ) {
        save = game_state.bullet.bullets[ i ].sprite;
        memset( &game_state.bullet.bullets[ i ], 0, sizeof( struct bullet_state_data_s ) );
        game_state.bullet.bullets[ i ].sprite = save;
        gfx_sprite_park( save );
        game_state.bullet.active_bullets = 0;
    }
}

void bullet_move_offscreen_all(void) {
    uint8_t i;

    i = BULLET_MAX_BULLETS;
    while ( i-- )
        gfx_sprite_park( game_state.bullet.bullets[i].sprite );
}

struct bullet_info_s bullet_startup_data = {
    .width		= BULLET_SPRITE_WIDTH,
    .height		= BULLET_SPRITE_HEIGHT,
    .frames		= NULL,	// will be initialized at runtime, comes from home_bank assets ptr
    .movement		= {
        .dx = BULLET_MOVEMENT_DX,
        .dy = BULLET_MOVEMENT_DY,
        .delay = BULLET_MOVEMENT_DELAY,
        },
    .bullets		= &bullet_state_data[0],
    .active_bullets	= 0,
    .reload_delay	= BULLET_RELOAD_DELAY,
    .reloading		= 0,
#ifndef BUILD_FEATURE_HERO_WEAPON_AUTOFIRE
    .firing		= 0,
#endif
};

// Bullet Sprites initialization function
void bullet_init_sprites(void) {
    gfx_sprite_t *bs;
    uint8_t i;

    i = BULLET_MAX_BULLETS;
    while ( i-- ) {
	bullet_state_data[i].sprite = bs = gfx_sprite_create( 1, 1 );
	gfx_sprite_set_threshold( bs, BULLET_SPRITE_XTHRESH, BULLET_SPRITE_YTHRESH );
#ifdef BUILD_FEATURE_HERO_BULLET_COLOR
	// the bullets' COLOR (#510)
	gfx_sprite_set_color( bs, BULLET_SPRITE_COLOR );
#endif
    }

    // initialize remaining game_state.bullet struct fields
    memcpy( &game_state.bullet, &bullet_startup_data, sizeof( struct bullet_info_s ) );
    game_state.bullet.frames = home_assets->all_sprite_graphics[ BULLET_SPRITE_ID ].frame_data.frames;
}

#endif // BUILD_FEATURE_HERO_HAS_WEAPON

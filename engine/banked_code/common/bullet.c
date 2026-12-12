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
#include "rage1/beeper.h"

#include "game_data.h"

#include "rage1/banked.h"

#ifdef BUILD_FEATURE_HERO_HAS_WEAPON

// a bullet box of w x h at (x, y), in 16 bits, is not inside the game area
#define BULLET_OUTSIDE_GAME_AREA( x, y, w, h ) ( \
    ( (x) > CELL_TO_PIXEL_COORD( GAME_AREA_RIGHT + 1 ) - (w) ) || \
    ( (x) < CELL_TO_PIXEL_COORD( GAME_AREA_LEFT ) ) || \
    ( (y) > CELL_TO_PIXEL_COORD( GAME_AREA_BOTTOM + 1 ) - (h) ) || \
    ( (y) < CELL_TO_PIXEL_COORD( GAME_AREA_TOP ) ) )

void bullet_animate_and_move_all(void) {
    uint8_t i;
    static struct bullet_info_s *bi;
    static struct bullet_state_data_s *bs;
    static int16_t x, y;

    bi = &game_state.bullet;

    if ( ! bi->active_bullets )
        return;

    i = BULLET_MAX_BULLETS;
    while ( i-- ) {
        bs = &bi->bullets[ i ];

        // skip if it's not active
        if ( ! GET_BULLET_FLAG ( *bs, F_BULLET_ACTIVE ) )
            continue;

        // skip if delay has not passed
        if ( bs->delay_counter-- )
            continue;

        // reset delay counter and update coords (new ones in 16 bits: a
        // step past a screen edge must not wrap around to the other side)
        bs->delay_counter = bi->movement.delay;
        x = bs->position.x.part.integer + bs->dx;
        y = bs->position.y.part.integer + bs->dy;
        bs->position.x.part.integer = x;
        bs->position.y.part.integer = y;

        // if we have reached game area borders, deactivate bullet and move it offscreen
        if ( BULLET_OUTSIDE_GAME_AREA( x, y, bi->width, bi->height ) ) { // then
            // move bullet offscreen and deactivate
            SET_BULLET_FLAG( *bs, F_BULLET_MOVE_OFFSCREEN );
            continue;
        }

        // check for obstacles (a bullet spawned over one is removed at its
        // first move, as one that moves into it)
        if (
                GET_BULLET_FLAG( *bs, F_BULLET_BLOCKED ) ||
                // moving right (flush with the right edge of the screen,
                // there is no cell to check: x + width = 256 would wrap
                // to column 0; only with a game area that reaches it):
                ( ( bs->dx > 0 ) &&
#if GAME_AREA_RIGHT == 31
                                    ( bs->position.x.part.integer + bi->width < 256 ) &&
#endif
                                    ( ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer ), 			PIXEL_TO_CELL_COORD( bs->position.x.part.integer + bi->width ) ) == TT_OBSTACLE ) ||
                                      ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer + bi->height - 1 ),	PIXEL_TO_CELL_COORD( bs->position.x.part.integer + bi->width ) ) == TT_OBSTACLE ) ) ) ||
                // moving left (same at the left edge: x - 1 = -1 would
                // wrap to column 31):
                ( ( bs->dx < 0 ) &&
#if GAME_AREA_LEFT == 0
                                    ( bs->position.x.part.integer != 0 ) &&
#endif
                                    ( ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer ),			PIXEL_TO_CELL_COORD( bs->position.x.part.integer - 1 ) ) == TT_OBSTACLE ) ||
                                      ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer + bi->height - 1 ),	PIXEL_TO_CELL_COORD( bs->position.x.part.integer - 1 ) ) == TT_OBSTACLE ) ) ) ||
                // moving down (flush with the bottom edge of the screen,
                // y + height = 192 is row 24, past the tile type map; only
                // with a game area that reaches it):
                ( ( bs->dy > 0 ) &&
#if GAME_AREA_BOTTOM == 23
                                    ( bs->position.y.part.integer + bi->height < 192 ) &&
#endif
                                    ( ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer + bi->height ),		PIXEL_TO_CELL_COORD( bs->position.x.part.integer ) ) == TT_OBSTACLE ) ||
                                      ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer + bi->height ),		PIXEL_TO_CELL_COORD( bs->position.x.part.integer + bi->width - 1 ) ) == TT_OBSTACLE ) ) ) ||
                // moving up (same at the top edge: y - 1 = -1 would wrap
                // to row 31):
                ( ( bs->dy < 0 ) &&
#if GAME_AREA_TOP == 0
                                    ( bs->position.y.part.integer != 0 ) &&
#endif
                                    ( ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer - 1 ),			PIXEL_TO_CELL_COORD( bs->position.x.part.integer ) ) == TT_OBSTACLE ) ||
                                      ( GET_TILE_TYPE_AT( PIXEL_TO_CELL_COORD( bs->position.y.part.integer - 1 ),			PIXEL_TO_CELL_COORD( bs->position.x.part.integer + bi->width - 1 ) ) == TT_OBSTACLE ) ) )
            ) { // then
            // move bullet offscreen and deactivate
            SET_BULLET_FLAG( *bs, F_BULLET_MOVE_OFFSCREEN );
            continue;
        }
        // adjust xmax, ymax and move sprite to new position
        bs->position.xmax = bs->position.x.part.integer + bi->width - 1;
        bs->position.ymax = bs->position.y.part.integer + bi->height - 1;
        SET_BULLET_FLAG( *bs, F_BULLET_NEEDS_REDRAW );
    }
}

// a game area that reaches a screen edge: a bullet may start past it, where
// its 8-bit position would wrap around (bullet_add()). The start position is
// 16 bits then, 8 bits (no extra code) otherwise
#if ( ( GAME_AREA_RIGHT + 1 ) * 8 + BULLET_SPRITE_WIDTH > 256 ) || ( GAME_AREA_LEFT * 8 < BULLET_SPRITE_WIDTH ) || \
    ( GAME_AREA_TOP * 8 < BULLET_SPRITE_HEIGHT ) || ( ( GAME_AREA_BOTTOM + 1 ) * 8 + BULLET_SPRITE_HEIGHT > 192 )
#define BULLET_START_PAST_SCREEN_EDGE
typedef int16_t bullet_start_t;
#else
typedef uint8_t bullet_start_t;
#endif

void bullet_add( void ) {
    static struct bullet_state_data_s *bs;
    static bullet_start_t x, y;
    uint8_t i;
    uint8_t h_dy, v_dx;
    uint8_t r0, c0, r1, c1;

    if ( game_state.bullet.active_bullets == BULLET_MAX_BULLETS )
        return;

    // search for an inactive slot in hero table
    i = BULLET_MAX_BULLETS;
    while ( i-- ) {
        bs = &game_state.bullet.bullets[ i ];
        if ( ! GET_BULLET_FLAG( *bs, F_BULLET_ACTIVE ) ) {
            h_dy = ( HERO_SPRITE_HEIGHT - game_state.bullet.height ) / 2;
            v_dx = ( HERO_SPRITE_WIDTH - game_state.bullet.width ) / 2;

            // start position (below and right: from x and y, not xmax + 1
            // and ymax + 1, which SDCC of z88dk 2.4 computes into 16 bits
            // without the carry: 256 became 0)
            if ( game_state.hero.movement.last_direction & MOVE_UP ) {
                    x = game_state.hero.position.x.part.integer + v_dx;
                    y = game_state.hero.position.y.part.integer - game_state.bullet.height;
                    bs->dx = 0;
                    bs->dy = -game_state.bullet.movement.dy;
                    bs->frame = game_state.bullet.frames[ BULLET_SPRITE_FRAME_UP ];
            }
            if ( game_state.hero.movement.last_direction & MOVE_DOWN ) {
                    x = game_state.hero.position.x.part.integer + v_dx;
                    y = game_state.hero.position.y.part.integer + HERO_SPRITE_HEIGHT;
                    bs->dx = 0;
                    bs->dy = game_state.bullet.movement.dy;
                    bs->frame = game_state.bullet.frames[ BULLET_SPRITE_FRAME_DOWN ];
            }
            if ( game_state.hero.movement.last_direction & MOVE_LEFT ) {
                    x = game_state.hero.position.x.part.integer - game_state.bullet.width;
                    y = game_state.hero.position.y.part.integer + h_dy;
                    bs->dx = -game_state.bullet.movement.dx;
                    bs->dy = 0;
                    bs->frame = game_state.bullet.frames[ BULLET_SPRITE_FRAME_LEFT ];
            }
            if ( game_state.hero.movement.last_direction & MOVE_RIGHT ) {
                    x = game_state.hero.position.x.part.integer + HERO_SPRITE_WIDTH;
                    y = game_state.hero.position.y.part.integer + h_dy;
                    bs->dx = game_state.bullet.movement.dx;
                    bs->dy = 0;
                    bs->frame = game_state.bullet.frames[ BULLET_SPRITE_FRAME_RIGHT ];
            }
#ifdef BULLET_START_PAST_SCREEN_EDGE
            // a bullet that starts past the game area border may be past the
            // screen edge too, where its 8-bit position wraps around and its
            // cells are past the tile type map. No bullet then: the shot is
            // fired, the slot stays free
            // (with a game area inside the screen such a bullet is removed
            // at its first move, before it is drawn)
            if ( BULLET_OUTSIDE_GAME_AREA( x, y, game_state.bullet.width, game_state.bullet.height ) ) {
                SET_GAME_EVENT( E_BULLET_WAS_SHOT );
                return;
            }
#endif
            bs->flags = F_BULLET_ACTIVE;
            game_state.bullet.active_bullets++;
            bs->position.x.part.integer = x;
            bs->position.y.part.integer = y;
            bs->position.xmax = x + game_state.bullet.width - 1;
            bs->position.ymax = y + game_state.bullet.height - 1;
            bs->delay_counter = game_state.bullet.movement.delay;

            // the move checks only the cells beyond the box: check the cells
            // under the spawn box here
            r0 = PIXEL_TO_CELL_COORD( bs->position.y.part.integer );
            c0 = PIXEL_TO_CELL_COORD( bs->position.x.part.integer );
            r1 = PIXEL_TO_CELL_COORD( bs->position.ymax );
            c1 = PIXEL_TO_CELL_COORD( bs->position.xmax );
            if ( ( GET_TILE_TYPE_AT( r0, c0 ) == TT_OBSTACLE ) ||
                    ( GET_TILE_TYPE_AT( r0, c1 ) == TT_OBSTACLE ) ||
                    ( GET_TILE_TYPE_AT( r1, c0 ) == TT_OBSTACLE ) ||
                    ( GET_TILE_TYPE_AT( r1, c1 ) == TT_OBSTACLE ) )
                SET_BULLET_FLAG( *bs, F_BULLET_BLOCKED );

            // slot found, set game event and return
            SET_GAME_EVENT( E_BULLET_WAS_SHOT );
            return;
        }
    }
}

#endif // BUILD_FEATURE_HERO_HAS_WEAPON

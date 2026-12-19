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

#include "features.h"

#include "rage1/input.h"

// G8: <arch/spectrum.h> is ZX-only and is not actually used by this file (no
// in_*/zx_* symbol is referenced here).  Guard it so banked_code/common/hero.c
// compiles under +cpc when the full engine links for cpc-flat (gfx.md Phase G8).
// features.h is included first so the platform macro is defined; on ZX the
// include is taken exactly as before (byte-identical).
#if defined( BUILD_FEATURE_PLATFORM_ZX48 ) || defined( BUILD_FEATURE_PLATFORM_ZX128 )
#include <arch/spectrum.h>
#endif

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

#include "game_data.h"

#include "rage1/banked.h"

// auxiliary functions for hero_can_move_in_direction()
// x/y are pixel coordinates (pos_int_t: uint8_t on ZX — byte-identical;
// uint16_t on CPC), passed straight from position.x/y.part.integer.  They MUST
// be wide so PIXEL_TO_CELL_COORD scans the right column/row when the hero is at
// x>255 (or y>255) on CPC — G8a.  `i` stays uint8_t: it is a cell index (<=79,
// CPC mode 2, #430).
uint8_t hero_can_move_vertical( pos_int_t x, uint8_t r, uint8_t c ) {
    uint8_t i;
    for ( i = PIXEL_TO_CELL_COORD( x ) ; i <= c ; i++ )
        if ( GET_TILE_TYPE_AT( r, i ) == TT_OBSTACLE )
            return 0;
    return 1;
}

uint8_t hero_can_move_horizontal( pos_int_t y, uint8_t r, uint8_t c ) {
    uint8_t i;
    for ( i = PIXEL_TO_CELL_COORD( y ) ; i <= r ; i++ )
        if ( GET_TILE_TYPE_AT( i, c ) == TT_OBSTACLE )
            return 0;
    return 1;
}

// the new hero position computed by hero_animate_and_move(), with the step
// it applies (straight or diagonal): hero_can_move_in_direction() checks it
static ffp_value_t newx_ffp, newy_ffp;

uint8_t hero_can_move_in_direction( uint8_t direction ) __z88dk_fastcall {
    static uint8_t r,c;
    static ffp16_t x,y;

    x.value = game_state.hero.position.x.value;
    y.value = game_state.hero.position.y.value;

    // hero can move in one direction if there are no obstacles in the new position
    switch (direction ) {
        case MOVE_UP:
            if ( y.value <= FFP_FROM_PIXEL( HERO_MOVE_YMIN ) )
                return 0;
            r = PIXEL_TO_CELL_COORD( newy_ffp / 256 );
            c = PIXEL_TO_CELL_COORD( x.part.integer + HERO_SPRITE_WIDTH - 1 );
            return hero_can_move_vertical( x.part.integer, r, c );
            break;
        case MOVE_DOWN:
// SDCC bug in the following line, see: https://sourceforge.net/p/sdcc/bugs/2877/
#pragma disable_warning 165
            if ( y.value >= FFP_FROM_PIXEL( HERO_MOVE_YMAX ) )
                return 0;
            r = PIXEL_TO_CELL_COORD( newy_ffp / 256 + HERO_SPRITE_HEIGHT - 1 );
            c = PIXEL_TO_CELL_COORD( x.part.integer + HERO_SPRITE_WIDTH - 1 );
            return hero_can_move_vertical( x.part.integer, r, c );
            break;
        case MOVE_LEFT:
            if ( x.value <= FFP_FROM_PIXEL( HERO_MOVE_XMIN ) )
                return 0;
            r = PIXEL_TO_CELL_COORD( y.part.integer + HERO_SPRITE_HEIGHT - 1 );
            c = PIXEL_TO_CELL_COORD( newx_ffp / 256 );
            return hero_can_move_horizontal( y.part.integer, r, c );
            break;
        case MOVE_RIGHT:
// SDCC bug in the following line, see: https://sourceforge.net/p/sdcc/bugs/2877/
#pragma disable_warning 165
            if ( x.value >= FFP_FROM_PIXEL( HERO_MOVE_XMAX ) )
                return 0;
            r = PIXEL_TO_CELL_COORD( y.part.integer + HERO_SPRITE_HEIGHT - 1 );
            c = PIXEL_TO_CELL_COORD( newx_ffp / 256 + HERO_SPRITE_WIDTH - 1 );
            return hero_can_move_horizontal( y.part.integer, r, c );
            break;
    }
    // should not reach this
    return 0;
}

void hero_animate_and_move( void ) {
    static struct hero_animation_data_s *anim;
    static struct position_data_s *pos;
    static struct hero_movement_data_s *move;
    static uint8_t controller;
    static pos_int_t oldx,oldy;
    static uint8_t *animation_frame;
    static pos_int_t allowed;
    static uint8_t steady_frame;

    if ( ! IS_HERO_ALIVE( game_state.hero ) )	// skip if not alive
        return;

    // cache some pointers for eficiency
    anim = &game_state.hero.animation;
    move = &game_state.hero.movement;

    // get controller movement state
    controller = game_state.controller.state & MOVE_ALL;

    if ( controller == MOVE_NONE ) {
        if ( ! IS_HERO_STEADY( game_state.hero ) ) {

            steady_frame = 0;	// default value

            if ( move->last_direction & MOVE_UP )
                steady_frame = HERO_SPRITE_STEADY_FRAME_UP;

            if ( move->last_direction & MOVE_DOWN )
                steady_frame = HERO_SPRITE_STEADY_FRAME_DOWN;

            if ( move->last_direction & MOVE_LEFT )
                steady_frame = HERO_SPRITE_STEADY_FRAME_LEFT;

            if ( move->last_direction & MOVE_RIGHT )
                steady_frame = HERO_SPRITE_STEADY_FRAME_RIGHT;

            anim->current_frame = 0;
            anim->last_frame_ptr = home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ steady_frame ];
            SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
            SET_HERO_FLAG( game_state.hero, F_HERO_STEADY );
        }
        return;
    }

    // if we reach here, some movement was requested, so reset the steady flag
    RESET_HERO_FLAG( game_state.hero, F_HERO_STEADY );

    // cache some pointers for eficiency
    pos = &game_state.hero.position;

    // initialize preconditions
    oldx = pos->x.part.integer;
    oldy = pos->y.part.integer;

    // operate on the hero following controller state
    if ( controller & MOVE_UP ) {
        // reset animation in case of direction change
        if ( controller != move->last_direction ) {
            anim->current_frame = 0;
            anim->current_sequence = anim->sequence_up;
        }
        // calculate new coordinate
        // if we are moving diagonally, choose _diag increment, else choose normal increment
        if ( controller & ( MOVE_LEFT | MOVE_RIGHT ) )
            newy_ffp = pos->y.value - move->dy_diag.value;
        else
            newy_ffp = pos->y.value - move->dy.value;
        // check if can move to new coordinate (a step past y 0 wraps
        // around: only possible when the step is larger than the top limit)
        if ( ( newy_ffp <= FFP_FROM_PIXEL( CELL_TO_PIXEL_COORD( GAME_AREA_TOP ) ) )
#if HERO_MOVE_VSTEP > HERO_MOVE_YMIN * 256
                || ( newy_ffp > pos->y.value )
#endif
            )
            pos->y.value  = FFP_FROM_PIXEL( CELL_TO_PIXEL_COORD( GAME_AREA_TOP ) );
        else
            if ( hero_can_move_in_direction( MOVE_UP ) )
                pos->y.value = newy_ffp;
    }
    if ( controller & MOVE_DOWN ) {
        if ( controller != move->last_direction ) {
            anim->current_frame = 0;
            anim->current_sequence = anim->sequence_down;
        }

        // calculate new coordinate
        // if we are moving diagonally, choose _diag increment, else choose normal increment
        if ( controller & ( MOVE_LEFT | MOVE_RIGHT ) )
            newy_ffp = pos->y.value + move->dy_diag.value;
        else
            newy_ffp = pos->y.value + move->dy.value;

        // check if can move to new coordinate
        // bottommost position (HERO_MOVE_YMAX): the hero's last row on the game area's last row
        allowed = CELL_TO_PIXEL_COORD( GAME_AREA_BOTTOM + 1 ) - HERO_SPRITE_HEIGHT;
        // (a step past y 255 wraps around: only possible when the step is
        // larger than 256 - HERO_MOVE_YMAX)
        if ( ( newy_ffp >= FFP_FROM_PIXEL( allowed ) )
#if HERO_MOVE_YMAX * 256 + HERO_MOVE_VSTEP > 65536
                || ( newy_ffp < pos->y.value )
#endif
            )
            pos->y.value = FFP_FROM_PIXEL( allowed );
        else
            if ( hero_can_move_in_direction( MOVE_DOWN ) )
                pos->y.value = newy_ffp;
    }
    if ( controller & MOVE_LEFT ) {
        if ( controller != move->last_direction ) {
            anim->current_frame = 0;
            anim->current_sequence = anim->sequence_left;
        }

        // calculate new coordinate
        // if we are moving diagonally, choose _diag increment, else choose normal increment
        if ( controller & ( MOVE_UP | MOVE_DOWN ) )
            newx_ffp = pos->x.value - move->dx_diag.value;
        else
            newx_ffp = pos->x.value - move->dx.value;

        // check if can move to new coordinate (a step past x 0 wraps
        // around: only possible when the step is larger than the left limit)
        if ( ( newx_ffp <= FFP_FROM_PIXEL( CELL_TO_PIXEL_COORD( GAME_AREA_LEFT ) ) )
#if HERO_MOVE_HSTEP > HERO_MOVE_XMIN * 256
                || ( newx_ffp > pos->x.value )
#endif
            )
            pos->x.value = FFP_FROM_PIXEL( CELL_TO_PIXEL_COORD( GAME_AREA_LEFT ) );
        else
            if ( hero_can_move_in_direction( MOVE_LEFT ) )
                pos->x.value = newx_ffp;
    }
    if ( controller & MOVE_RIGHT ) {
        if ( controller != move->last_direction ) {
            anim->current_frame = 0;
            anim->current_sequence = anim->sequence_right;
        }

        // calculate new coordinate
        // if we are moving diagonally, choose _diag increment, else choose normal increment
        if ( controller & ( MOVE_UP | MOVE_DOWN ) )
            newx_ffp = pos->x.value + move->dx_diag.value;
        else
            newx_ffp = pos->x.value + move->dx.value;

        // check if can move to new coordinate
        // rightmost position (HERO_MOVE_XMAX): the hero's last column on the game area's last column
        allowed = CELL_TO_PIXEL_COORD( GAME_AREA_RIGHT + 1 ) - HERO_SPRITE_WIDTH;
        // (a step past x 255 wraps around: only possible when the step is
        // larger than 256 - HERO_MOVE_XMAX, e.g. RIGHT=31 and a step wider
        // than the hero)
        if ( ( newx_ffp >= FFP_FROM_PIXEL( allowed ) )
#if HERO_MOVE_XMAX * 256 + HERO_MOVE_HSTEP > 65536
                || ( newx_ffp < pos->x.value )
#endif
            )
            pos->x.value = FFP_FROM_PIXEL( allowed );
        else
            if ( hero_can_move_in_direction( MOVE_RIGHT ) )
                pos->x.value = newx_ffp;
    }

    // update last movement direction
    move->last_direction = controller;

    // set pointer to animation frame
    animation_frame = home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[
        home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].sequence_data.sequences[ anim->current_sequence ].frame_numbers[ anim->current_frame ]
        ];

    // animate hero
    if ( ++anim->delay_counter == anim->delay ) {
        anim->delay_counter = 0;
        if ( ++anim->current_frame == home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].sequence_data.sequences[ anim->current_sequence ].num_frames ) {
            anim->current_frame = 0;
        }
    }

    // if position has changed, adjust xmax, ymax and move sprite to new
    // position
    if ( ( oldx != pos->x.part.integer ) || ( oldy != pos->y.part.integer ) ) {
        pos->xmax = pos->x.part.integer + HERO_SPRITE_WIDTH - 1;
        pos->ymax = pos->y.part.integer + HERO_SPRITE_HEIGHT - 1;
        anim->last_frame_ptr = animation_frame;
        SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
    }
}


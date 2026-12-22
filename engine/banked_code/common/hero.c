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

// The hero moves the same way in each of the four directions: HERO_MOVE()
// below is that move, and its four uses in hero_animate_and_move() hold
// what differs between them. The limits and the hero's leading side are
// constants there, so a move that stops at the limit costs no lookup (#89)

// the hero's position and movement data, read in place: a pointer to them
// cached in a static was dropped from one of HERO_MOVE()'s uses by z88dk
// 2.5's SDCC, which read the step relative to another variable (#89)
#define HERO_POSITION	( game_state.hero.position )
#define HERO_MOVEMENT	( game_state.hero.movement )

// a step past a coordinate's 0 (or past 255 on ZX) wraps it around: only
// possible when the step is larger than the distance from the limit to
// there, e.g. RIGHT=31 and a step wider than the hero. The test for it is
// only built for those directions
#if HERO_MOVE_VSTEP > HERO_MOVE_YMIN * 256L
#define HERO_MOVE_WRAPPED_UP	( new_pos.value > HERO_POSITION.y.value )
#else
#define HERO_MOVE_WRAPPED_UP	0
#endif
#if HERO_MOVE_YMAX * 256L + HERO_MOVE_VSTEP > 65536L
#define HERO_MOVE_WRAPPED_DOWN	( new_pos.value < HERO_POSITION.y.value )
#else
#define HERO_MOVE_WRAPPED_DOWN	0
#endif
#if HERO_MOVE_HSTEP > HERO_MOVE_XMIN * 256L
#define HERO_MOVE_WRAPPED_LEFT	( new_pos.value > HERO_POSITION.x.value )
#else
#define HERO_MOVE_WRAPPED_LEFT	0
#endif
#if HERO_MOVE_XMAX * 256L + HERO_MOVE_HSTEP > 65536L
#define HERO_MOVE_WRAPPED_RIGHT	( new_pos.value < HERO_POSITION.x.value )
#else
#define HERO_MOVE_WRAPPED_RIGHT	0
#endif

// a coordinate and a step: the coordinate after it. A sum can be written
// either way: SDCC's code for the move right is faster on the banked CPC
// with the step first, and that for the move down with the coordinate
// first (#89)
#define HERO_MOVE_SUB( c, s )	( ( c ) - ( s ) )
#define HERO_MOVE_ADD( c, s )	( ( c ) + ( s ) )
#define HERO_MOVE_ADD_SC( c, s )	( ( s ) + ( c ) )

// the hero's new position in the direction being applied
static ffp16_t new_pos;

// the hero can move to new_pos if none of the cells under its leading side
// there is an obstacle: lead is that side's pixel row (moving up or down)
// or column (moving left or right), and the cells are those under the
// hero's width or height. The row's start in the tile type map is
// computed once, and a column's cells are a row apart (#449, #89).
// lead is a pixel coordinate (pos_int_t: uint8_t on ZX, uint16_t on CPC),
// so the right row/column is scanned when the hero is at x>255 on CPC
// (G8a); i, last and c are cell indexes (<=79, CPC mode 2, #430)
static uint8_t hero_can_move_vertical( pos_int_t lead ) __z88dk_fastcall {
    uint8_t *rowp;
    uint8_t i, last;

    rowp = TILE_TYPE_ROW_PTR( PIXEL_TO_CELL_COORD( lead ) );
    i = PIXEL_TO_CELL_COORD( game_state.hero.position.x.part.integer );
    last = PIXEL_TO_CELL_COORD( game_state.hero.position.x.part.integer + HERO_SPRITE_WIDTH - 1 );
    for ( ; i <= last; i++ )
        if ( GET_TILE_TYPE_IN_ROW( rowp, i ) == TT_OBSTACLE )
            return 0;
    return 1;
}

static uint8_t hero_can_move_horizontal( pos_int_t lead ) __z88dk_fastcall {
    uint8_t *rowp;
    uint8_t i, last, c;

    c = PIXEL_TO_CELL_COORD( lead );
    i = PIXEL_TO_CELL_COORD( game_state.hero.position.y.part.integer );
    last = PIXEL_TO_CELL_COORD( game_state.hero.position.y.part.integer + HERO_SPRITE_HEIGHT - 1 );
    for ( rowp = TILE_TYPE_ROW_PTR( i ); i <= last; i++, rowp += TILE_TYPE_ROW_BYTES )
        if ( GET_TILE_TYPE_IN_ROW( rowp, c ) == TT_OBSTACLE )
            return 0;
    return 1;
}

// moves the hero one step in a direction, if the controller asks for it:
// - bit: the direction's MOVE_* bit
// - crd, stp: the coordinate it changes (x or y) and its step (dx or dy,
//   or stp##_diag when the move is diagonal: diag has the other bits)
// - op, past: HERO_MOVE_SUB or HERO_MOVE_ADD* for the step's sign, and the
//   test for a coordinate at or past the limit lim (<= for a minimum, >=
//   for a maximum)
// - wrapped: the step wrapped the coordinate around (HERO_MOVE_WRAPPED_*)
// - can_move, lead: the obstacle check for the new position, and the
//   leading side's offset from it in pixels
// A step to or past the limit (or one that wraps around) puts the hero at
// the limit; else, if it is already at or past the limit it does not
// move, and if it is not, it moves when there is no obstacle there
#define HERO_MOVE( bit, crd, stp, diag, op, past, lim, wrapped, can_move, lead ) \
    if ( controller & ( bit ) ) { \
        new_pos.value = op( HERO_POSITION.crd.value, ( controller & ( diag ) ) ? HERO_MOVEMENT.stp##_diag.value : HERO_MOVEMENT.stp.value ); \
        if ( ( new_pos.value past ( lim ) ) || wrapped ) \
            HERO_POSITION.crd.value = ( lim ); \
        else if ( ! ( HERO_POSITION.crd.value past ( lim ) ) && can_move( new_pos.part.integer + ( lead ) ) ) \
            HERO_POSITION.crd.value = new_pos.value; \
    }

void hero_animate_and_move( void ) {
    static struct hero_animation_data_s *anim;
    static struct position_data_s *pos;
    static struct hero_movement_data_s *move;
    static uint8_t controller;
    static pos_int_t oldx,oldy;
    static uint8_t *animation_frame;
    static uint8_t steady_frame;

    if ( ! IS_HERO_ALIVE( game_state.hero ) )	// skip if not alive
        return;

    // get controller movement state
    controller = game_state.controller.state & MOVE_ALL;

    if ( controller == MOVE_NONE ) {
        if ( ! IS_HERO_STEADY( game_state.hero ) ) {
            // cache some pointers for eficiency (only where they are
            // used: a hero that stands still needs none of them, #89)
            anim = &game_state.hero.animation;
            move = &game_state.hero.movement;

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
    anim = &game_state.hero.animation;
    pos = &game_state.hero.position;

    // initialize preconditions
    oldx = pos->x.part.integer;
    oldy = pos->y.part.integer;

    // reset animation in case of direction change: the sequence is that of
    // the last direction applied below
    if ( controller != HERO_MOVEMENT.last_direction ) {
        anim->current_frame = 0;
        if ( controller & MOVE_RIGHT )
            anim->current_sequence = anim->sequence_right;
        else if ( controller & MOVE_LEFT )
            anim->current_sequence = anim->sequence_left;
        else if ( controller & MOVE_DOWN )
            anim->current_sequence = anim->sequence_down;
        else
            anim->current_sequence = anim->sequence_up;
    }

    // operate on the hero following controller state, in this order: a
    // later direction starts where the earlier ones left the hero (up +
    // left: the left move is checked at the new y)
    HERO_MOVE( MOVE_UP, y, dy, MOVE_LEFT | MOVE_RIGHT, HERO_MOVE_SUB, <=,
        (ffp_value_t) HERO_MOVE_YMIN * 256, HERO_MOVE_WRAPPED_UP, hero_can_move_vertical, 0 )
    HERO_MOVE( MOVE_DOWN, y, dy, MOVE_LEFT | MOVE_RIGHT, HERO_MOVE_ADD, >=,
        (ffp_value_t) HERO_MOVE_YMAX * 256, HERO_MOVE_WRAPPED_DOWN, hero_can_move_vertical, HERO_SPRITE_HEIGHT - 1 )
    HERO_MOVE( MOVE_LEFT, x, dx, MOVE_UP | MOVE_DOWN, HERO_MOVE_SUB, <=,
        (ffp_value_t) HERO_MOVE_XMIN * 256, HERO_MOVE_WRAPPED_LEFT, hero_can_move_horizontal, 0 )
    HERO_MOVE( MOVE_RIGHT, x, dx, MOVE_UP | MOVE_DOWN, HERO_MOVE_ADD_SC, >=,
        (ffp_value_t) HERO_MOVE_XMAX * 256, HERO_MOVE_WRAPPED_RIGHT, hero_can_move_horizontal, HERO_SPRITE_WIDTH - 1 )

    // update last movement direction
    HERO_MOVEMENT.last_direction = controller;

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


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

#include <stddef.h>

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

// The hero moves the same way in each of the four directions:
// hero_move_in_direction() moves it in one, and what differs between the
// directions is in their rows of hero_move_dirs[] (#89)

// a step past a coordinate's 0 (or past 255 on ZX) wraps it around: only
// possible when the step is larger than the distance from the limit to
// there, e.g. RIGHT=31 and a step wider than the hero. The test for it is
// only built for those directions
#define HERO_MOVE_WRAP_UP	( HERO_MOVE_VSTEP > HERO_MOVE_YMIN * 256L )
#define HERO_MOVE_WRAP_DOWN	( HERO_MOVE_YMAX * 256L + HERO_MOVE_VSTEP > 65536L )
#define HERO_MOVE_WRAP_LEFT	( HERO_MOVE_HSTEP > HERO_MOVE_XMIN * 256L )
#define HERO_MOVE_WRAP_RIGHT	( HERO_MOVE_XMAX * 256L + HERO_MOVE_HSTEP > 65536L )
#if HERO_MOVE_WRAP_UP || HERO_MOVE_WRAP_DOWN || HERO_MOVE_WRAP_LEFT || HERO_MOVE_WRAP_RIGHT
#define HERO_MOVE_WRAPS
#define HERO_MOVE_WRAP(w)	, (w)
#else
#define HERO_MOVE_WRAP(w)
#endif

struct hero_move_dir_s {
    uint8_t diag_moves;		// the MOVE_* bits that make the move diagonal
    uint8_t forward;		// down/right: the step is added and the limit is a maximum
    uint8_t vertical;		// up/down: the cells checked are in a row, else in a column
    uint8_t lead;		// the hero's leading side, in pixels from its position
    uint8_t span;		// the hero's size across the movement, in pixels
    // offsets of the hero's fields in struct hero_info_s (banked code
    // reaches game_state through a pointer, so a const table cannot hold
    // their addresses)
    uint8_t coord;		// the coordinate it changes
    uint8_t across;		// the other one
    uint8_t step;		// its straight step
    uint8_t step_diag;		// its diagonal step
    ffp_value_t limit;		// the position where the hero stops: HERO_MOVE_{X,Y}{MIN,MAX}
#ifdef HERO_MOVE_WRAPS
    uint8_t wrap;		// a step can wrap the coordinate around
#endif
    uint8_t sequence;		// its animation sequence
    // only read from the table
    uint8_t steady_frame;	// the steady frame after moving in this direction
};

// offsets of the hero's fields in struct hero_info_s
#define HERO_POSITION_OFS(f)	( offsetof( struct hero_info_s, position ) + offsetof( struct position_data_s, f ) )
#define HERO_MOVEMENT_OFS(f)	( offsetof( struct hero_info_s, movement ) + offsetof( struct hero_movement_data_s, f ) )
#define HERO_ANIMATION_OFS(f)	( offsetof( struct hero_info_s, animation ) + offsetof( struct hero_animation_data_s, f ) )

// the rows of hero_move_dirs[] are in the order of the directions' bits in
// MOVE_* (and in the controller state), which is also the order in which
// hero_animate_and_move() applies them: a later direction starts where the
// earlier ones left the hero (up + left: the left move is checked at the
// new y)
#if ( MOVE_UP != 0x01 ) || ( MOVE_DOWN != 0x02 ) || ( MOVE_LEFT != 0x04 ) || ( MOVE_RIGHT != 0x08 )
#error "hero_move_dirs[] needs MOVE_UP, MOVE_DOWN, MOVE_LEFT and MOVE_RIGHT in bits 0-3"
#endif
#define HERO_MOVE_DIR_UP	0
#define HERO_MOVE_DIR_DOWN	1
#define HERO_MOVE_DIR_LEFT	2
#define HERO_MOVE_DIR_RIGHT	3

static const struct hero_move_dir_s hero_move_dirs[] = {
    [ HERO_MOVE_DIR_UP ] = {
        MOVE_LEFT | MOVE_RIGHT, 0, 1, 0, HERO_SPRITE_WIDTH,
        HERO_POSITION_OFS( y ), HERO_POSITION_OFS( x ),
        HERO_MOVEMENT_OFS( dy ), HERO_MOVEMENT_OFS( dy_diag ),
        (ffp_value_t) HERO_MOVE_YMIN * 256 HERO_MOVE_WRAP( HERO_MOVE_WRAP_UP ),
        HERO_ANIMATION_OFS( sequence_up ), HERO_SPRITE_STEADY_FRAME_UP },
    [ HERO_MOVE_DIR_DOWN ] = {
        MOVE_LEFT | MOVE_RIGHT, 1, 1, HERO_SPRITE_HEIGHT - 1, HERO_SPRITE_WIDTH,
        HERO_POSITION_OFS( y ), HERO_POSITION_OFS( x ),
        HERO_MOVEMENT_OFS( dy ), HERO_MOVEMENT_OFS( dy_diag ),
        (ffp_value_t) HERO_MOVE_YMAX * 256 HERO_MOVE_WRAP( HERO_MOVE_WRAP_DOWN ),
        HERO_ANIMATION_OFS( sequence_down ), HERO_SPRITE_STEADY_FRAME_DOWN },
    [ HERO_MOVE_DIR_LEFT ] = {
        MOVE_UP | MOVE_DOWN, 0, 0, 0, HERO_SPRITE_HEIGHT,
        HERO_POSITION_OFS( x ), HERO_POSITION_OFS( y ),
        HERO_MOVEMENT_OFS( dx ), HERO_MOVEMENT_OFS( dx_diag ),
        (ffp_value_t) HERO_MOVE_XMIN * 256 HERO_MOVE_WRAP( HERO_MOVE_WRAP_LEFT ),
        HERO_ANIMATION_OFS( sequence_left ), HERO_SPRITE_STEADY_FRAME_LEFT },
    [ HERO_MOVE_DIR_RIGHT ] = {
        MOVE_UP | MOVE_DOWN, 1, 0, HERO_SPRITE_WIDTH - 1, HERO_SPRITE_HEIGHT,
        HERO_POSITION_OFS( x ), HERO_POSITION_OFS( y ),
        HERO_MOVEMENT_OFS( dx ), HERO_MOVEMENT_OFS( dx_diag ),
        (ffp_value_t) HERO_MOVE_XMAX * 256 HERO_MOVE_WRAP( HERO_MOVE_WRAP_RIGHT ),
        HERO_ANIMATION_OFS( sequence_right ), HERO_SPRITE_STEADY_FRAME_RIGHT },
};

// a field of the hero from its offset: banked code reaches game_state
// through a pointer, so it reads the hero's address once a call
#ifdef _BANKED_CODE_BUILD
static uint8_t *hero_base;
#define HERO_FIELD(ofs)	( hero_base + (ofs) )
#else
#define HERO_FIELD(ofs)	( (uint8_t *) &game_state.hero + (ofs) )
#endif

// the controller's movement state, the hero's animation and movement data,
// the direction being applied (a copy of its row) and the hero's new
// position in it
static uint8_t controller;
static struct hero_animation_data_s *anim;
static struct hero_movement_data_s *move;
static struct hero_move_dir_s dir;
static ffp16_t new_pos;

// the hero can move to new_pos if none of the cells its leading side
// covers there is an obstacle: a row of cells under its width when moving
// up or down, a column of cells under its height when moving left or
// right. Each row's start in the tile type map is computed once (#449)
static uint8_t hero_can_move( void ) {
    static pos_int_t across;
    uint8_t i, last, lead;
    uint8_t *rowp;

    across = ( (ffp16_t *) HERO_FIELD( dir.across ) )->part.integer;
    lead = PIXEL_TO_CELL_COORD( new_pos.part.integer + dir.lead );
    i = PIXEL_TO_CELL_COORD( across );
    last = PIXEL_TO_CELL_COORD( across + dir.span - 1 );
    if ( dir.vertical ) {
        rowp = TILE_TYPE_ROW_PTR( lead );
        for ( ; i <= last; i++ )
            if ( GET_TILE_TYPE_IN_ROW( rowp, i ) == TT_OBSTACLE )
                return 0;
    } else {
        rowp = TILE_TYPE_ROW_PTR( i );
        for ( ; i <= last; i++, rowp += TILE_TYPE_ROW_BYTES )
            if ( GET_TILE_TYPE_IN_ROW( rowp, lead ) == TT_OBSTACLE )
                return 0;
    }
    return 1;
}

// moves the hero in the direction of a row of hero_move_dirs[]
static void hero_move_in_direction( const struct hero_move_dir_s *row ) __z88dk_fastcall {
    static ffp16_t *coord;
    static ffp_value_t old, step;

    // a copy of the row: its fields are read faster from a static than
    // through a pointer (and z88dk 2.5's SDCC miscompiled reading them
    // through one here: a local copied relative to IX in a function that
    // had not set IX up, #89)
    memcpy( &dir, row, offsetof( struct hero_move_dir_s, steady_frame ) );
    coord = (ffp16_t *) HERO_FIELD( dir.coord );

    // reset animation in case of direction change
    if ( controller != move->last_direction ) {
        anim->current_frame = 0;
        anim->current_sequence = *HERO_FIELD( dir.sequence );
    }

    // calculate new coordinate
    // if we are moving diagonally, choose _diag increment, else choose normal increment
    old = coord->value;
    step = ( (ffp16_t *) HERO_FIELD( ( controller & dir.diag_moves ) ? dir.step_diag : dir.step ) )->value;

    // check if can move to new coordinate: a step to or past the limit
    // (or one that wraps around) puts the hero at the limit; else, if it
    // is already at or past the limit it does not move, and if it is not,
    // it moves when there is no obstacle there
    if ( dir.forward ) {
        new_pos.value = old + step;
        if ( ( new_pos.value >= dir.limit )
#ifdef HERO_MOVE_WRAPS
                || ( dir.wrap && ( new_pos.value < old ) )
#endif
            ) {
            coord->value = dir.limit;
            return;
        }
        if ( old >= dir.limit )
            return;
    } else {
        new_pos.value = old - step;
        if ( ( new_pos.value <= dir.limit )
#ifdef HERO_MOVE_WRAPS
                || ( dir.wrap && ( new_pos.value > old ) )
#endif
            ) {
            coord->value = dir.limit;
            return;
        }
        if ( old <= dir.limit )
            return;
    }
    if ( hero_can_move() )
        coord->value = new_pos.value;
}

void hero_animate_and_move( void ) {
    static struct position_data_s *pos;
    static pos_int_t oldx,oldy;
    static uint8_t *animation_frame;
    static const struct hero_move_dir_s *row;
    static uint8_t steady_frame;
    static uint8_t bits;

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

            // of the directions last moved in, the last one in the table
            // wins (its rows are in the order of the directions' bits)
            bits = move->last_direction;
            row = hero_move_dirs;
            while ( bits ) {
                if ( bits & 1 )
                    steady_frame = row->steady_frame;
                bits >>= 1;
                row++;
            }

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

    // operate on the hero following controller state, one direction at a
    // time, in the order of hero_move_dirs[]
#ifdef _BANKED_CODE_BUILD
    hero_base = (uint8_t *) &game_state.hero;
#endif
    if ( controller & MOVE_UP )
        hero_move_in_direction( &hero_move_dirs[ HERO_MOVE_DIR_UP ] );
    if ( controller & MOVE_DOWN )
        hero_move_in_direction( &hero_move_dirs[ HERO_MOVE_DIR_DOWN ] );
    if ( controller & MOVE_LEFT )
        hero_move_in_direction( &hero_move_dirs[ HERO_MOVE_DIR_LEFT ] );
    if ( controller & MOVE_RIGHT )
        hero_move_in_direction( &hero_move_dirs[ HERO_MOVE_DIR_RIGHT ] );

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


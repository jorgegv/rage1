////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/sprite.h"
#include "rage1/enemy.h"
#include "rage1/screen.h"
#include "rage1/map.h"
#include "rage1/debug.h"
#include "rage1/util.h"
#include "rage1/dataset.h"
#include "rage1/animation.h"

#include "game_data.h"

#include "rage1/banked.h"

// move *p by d (!= 0), but never past the bounds lo = b[0] / hi = b[1]
// (b points to xmin or ymin: needs xmin,xmax / ymin,ymax adjacent in
// struct enemy_movement_data_s); the distance to the bound is compared,
// so the position never wraps near 0/255 (pos_int_t: uint8_t on ZX,
// uint16_t on CPC, the type of the position integer part and the bounds)
static void linear_step( pos_int_t *p, pos_int_t *b, int8_t d ) {
    if ( d < 0 ) {
        if ( ( pos_int_t ) ( *p - b[0] ) <= ( pos_int_t ) -d ) {
            *p = b[0];
            return;
        }
    } else if ( ( pos_int_t ) ( b[1] - *p ) <= ( pos_int_t ) d ) {
        *p = b[1];
        return;
    }
    *p += d;
}

// BOUNCE probes: 1 if any of the cells at pixel columns x0, x1 and pixel
// rows y0, y1 is an obstacle; each cell coordinate is computed once (#449)
static uint8_t enemy_hits_obstacle( pos_int_t x0, pos_int_t x1, pos_int_t y0, pos_int_t y1 ) {
    static uint8_t r0, r1, c0, c1;
    r0 = PIXEL_TO_CELL_COORD( y0 );
    r1 = PIXEL_TO_CELL_COORD( y1 );
    c0 = PIXEL_TO_CELL_COORD( x0 );
    c1 = PIXEL_TO_CELL_COORD( x1 );
    return ( GET_TILE_TYPE_AT( r0, c0 ) == TT_OBSTACLE ) ||
        ( GET_TILE_TYPE_AT( r0, c1 ) == TT_OBSTACLE ) ||
        ( GET_TILE_TYPE_AT( r1, c0 ) == TT_OBSTACLE ) ||
        ( GET_TILE_TYPE_AT( r1, c1 ) == TT_OBSTACLE );
}

void enemy_animate_and_move( uint8_t num_enemies, struct enemy_info_s *enemies ) {
    static struct animation_data_s *anim;
    static struct position_data_s *pos;
    static struct enemy_movement_data_s *move;
    static struct sprite_graphic_data_s *g;
    static struct enemy_info_s *e;
    static struct asset_state_s *st;

    // walked with a pointer: enemies[n] multiplies at each use
    e = enemies - 1;
    while( num_enemies-- ) {
        e++;
        st = &game_state.current_screen_asset_state_table_ptr[ e->state_index ];
        if ( ! IS_ENEMY_ACTIVE( st->asset_state ) )	// skip if not active
            continue;

        anim = &e->animation;

        // Sprite may need update either because of animation, movement, or
        // both.  We only set F_ENEMY_NEEDS_REDRAW if it really needs it -
        // there are lots of cases where we are just waiting!

        // animate sprite

        // optimization: while the delay of the frame lasts, only count it here
        // as animation_sequence_tick() would
        if ( anim->current.frame_delay_counter != 1 )
            anim->current.frame_delay_counter--;
        else {
            g = dataset_get_banked_sprite_ptr( e->num_graphic );
            // optimization: only animate if the sprite has frames > 1; quickly skip if not
            if ( g->frame_data.num_frames > 1 )
                // animation_sequence_tick returns tryu if the frame has changed, 0 otherwise
                // so only update the sprite if frame has changed
                if ( animation_sequence_tick( anim, g->sequence_data.sequences[ anim->current.sequence ].num_frames ) )
#ifdef BUILD_FEATURE_ENEMY_FRAME_ON_MOVE
                    // an enemy that moves shows its new frame with the next move
                    if ( ! ( e->movement.data.linear.dx || e->movement.data.linear.dy ) )
#endif
                    SET_ENEMY_FLAG( st->asset_state, F_ENEMY_NEEDS_REDRAW );
        }

        // set new sprite position according to movement rules
        pos = &e->position;
        move = &e->movement;
        switch ( move->type ) {
            case ENEMY_MOVE_LINEAR:
                // optimization: only do the move if dx or dy are != 0
                if ( move->data.linear.dx || move->data.linear.dy ) {
                    if ( ++move->delay_counter == move->delay ) {
                        move->delay_counter = 0;
                        g = dataset_get_banked_sprite_ptr( e->num_graphic );

                        // optimization: only calculate horizontal movement if dx != 0
                        if ( move->data.linear.dx ) {
                            // never move past XMIN/XMAX: stop at the bound, and the check below
                            // reverses the direction
                            linear_step( &pos->x.part.integer, &move->data.linear.xmin, move->data.linear.dx );
                            pos->xmax = pos->x.part.integer + g->width - 1;
                            if (
                                    ( pos->x.part.integer >= move->data.linear.xmax ) ||
                                    ( pos->x.part.integer <= move->data.linear.xmin ) ||
                                    ( ENEMY_MOVE_MUST_BOUNCE( *move ) &&
                                        enemy_hits_obstacle( pos->x.part.integer + g->width, pos->x.part.integer - 1,
                                            pos->y.part.integer, pos->y.part.integer + g->height - 1 ) )
                                ) { // then
                                move->data.linear.dx = -move->data.linear.dx;
                                // adjust animation sequence if the enemy is configured for it
                                // sequence_a if dx > 0, sequence_b if dx < 0
                                if ( ENEMY_MOVE_CHANGES_SEQUENCE_HORIZ( *move ) ) {
                                    animation_set_sequence( anim, 
                                        move->data.linear.dx > 0 ?
                                        move->data.linear.sequence_a :
                                        move->data.linear.sequence_b
                                    );
                                }
                            }
                            SET_ENEMY_FLAG( st->asset_state, F_ENEMY_NEEDS_REDRAW );
                        }

                        // optimization: only calculate vertical movement if dy != 0
                        if ( move->data.linear.dy ) {
                            // never move past YMIN/YMAX (same as for x)
                            linear_step( &pos->y.part.integer, &move->data.linear.ymin, move->data.linear.dy );
                            pos->ymax = pos->y.part.integer + g->height - 1;
                            if (
                                    ( pos->y.part.integer >= move->data.linear.ymax ) ||
                                    ( pos->y.part.integer <= move->data.linear.ymin ) ||
                                    ( ENEMY_MOVE_MUST_BOUNCE( *move ) &&
                                        enemy_hits_obstacle( pos->x.part.integer, pos->x.part.integer + g->width - 1,
                                            pos->y.part.integer + g->height, pos->y.part.integer - 1 ) )
                                ) { // then
                                move->data.linear.dy = -move->data.linear.dy;
                                // adjust animation sequence if the enemy is configured for it
                                // sequence_a if dy > 0, sequence_b if dy < 0
                                if ( ENEMY_MOVE_CHANGES_SEQUENCE_VERT( *move ) ) {
                                    animation_set_sequence( anim, 
                                        move->data.linear.dy > 0 ?
                                        move->data.linear.sequence_a :
                                        move->data.linear.sequence_b
                                    );
                                }
                            }
                            SET_ENEMY_FLAG( st->asset_state, F_ENEMY_NEEDS_REDRAW );
                        }
                    }
                }
                break;
            default:
                break;
        }
    }
}

void enemy_animate_and_move_all( void ) {
    enemy_animate_and_move(
        game_state.current_screen_ptr->enemy_data.num_enemies, 
        game_state.current_screen_ptr->enemy_data.enemies
    );
}


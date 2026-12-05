////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "collision" (doc/testing/TEST-PLAN.md 6.3): rt cases.
//
// The cases need no game state, so they run in USER_INIT (TEST-PLAN.md 3.5);
// the program ends at the first game-loop iteration (rt_done), after the
// menu and the first screen have run under the standard guards.

#include <stdint.h>
#include <stdlib.h>

#include "features.h"

#include "rage1/types.h"
#include "rage1/collision.h"
#include "rage1/hotzone.h"
#include "rage1/util.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

#ifdef TEST_VARIANT_base

// a box of w x h pixels with its top left corner at (x, y)
static void box( struct position_data_s *p, uint8_t x, uint8_t y, uint8_t w, uint8_t h ) {
    p->x.value = (uint16_t) x << 8;
    p->y.value = (uint16_t) y << 8;
    p->xmax = x + w - 1;
    p->ymax = y + h - 1;
}

static struct position_data_s a, b;

// U-collision-01: collision_check() truth table on crafted boxes.
//
// Each box shrinks by COLLISION_TOLERANCE = 2 px on every side before the
// overlap test, so two boxes collide only when they overlap by at least
// 2 * 2 + 1 = 5 px on both axes. Box b is put against each side of a
// 16x16 box a, aligned with it on the other axis: separated by 8 px,
// touching (0 px overlap), and overlapping by 1 to 6 px; both argument orders
// are checked (check numbers 1..64: 1 + side * 16 + offset * 2 + order).

#define NUM_OVERLAPS	8
static const int8_t overlap[ NUM_OVERLAPS ]	= { -8, 0, 1, 2, 3, 4, 5, 6 };
static const uint8_t expect[ NUM_OVERLAPS ]	= {  0, 0, 0, 0, 0, 0, 1, 1 };

#define AX	100
#define AY	80

static void check_pair( uint8_t want, uint8_t check_no ) {
    rt_check_eq16( collision_check( &a, &b ), want, check_no );
    rt_check_eq16( collision_check( &b, &a ), want, check_no + 1 );
}

static void case_collision_01( void ) {
    uint8_t side, i;
    int8_t ov;

    rt_case_begin( "U-collision-01" );

    box( &a, AX, AY, 16, 16 );
    for ( side = 0; side < 4; side++ ) {
        for ( i = 0; i < NUM_OVERLAPS; i++ ) {
            ov = overlap[ i ];
            switch ( side ) {
                case 0:     // b at the right of a
                    box( &b, AX + 16 - ov, AY, 16, 16 );
                    break;
                case 1:     // b at the left of a
                    box( &b, AX - 16 + ov, AY, 16, 16 );
                    break;
                case 2:     // b below a
                    box( &b, AX, AY + 16 - ov, 16, 16 );
                    break;
                default:    // b above a
                    box( &b, AX, AY - 16 + ov, 16, 16 );
                    break;
            }
            check_pair( expect[ i ], 1 + side * 16 + i * 2 );
        }
    }

    // both axes at the boundary (diagonal neighbours)
    box( &b, AX + 16 - 5, AY + 16 - 5, 16, 16 );   // 5 x 5 px
    check_pair( 1, 100 );
    box( &b, AX + 16 - 5, AY + 16 - 4, 16, 16 );   // 5 x 4 px
    check_pair( 0, 102 );
    box( &b, AX - 16 + 4, AY - 16 + 5, 16, 16 );   // 4 x 5 px
    check_pair( 0, 104 );

    // same box, and a small box inside a big one
    box( &b, AX, AY, 16, 16 );
    check_pair( 1, 106 );
    box( &b, AX + 4, AY + 4, 8, 8 );
    check_pair( 1, 108 );

    // different sizes: an 8x8 box at the right of a, 5 and 4 px overlap
    box( &b, AX + 16 - 5, AY + 4, 8, 8 );
    check_pair( 1, 110 );
    box( &b, AX + 16 - 4, AY + 4, 8, 8 );
    check_pair( 0, 112 );

    // at the screen edges, where an 8-bit computation of x +/- 2 would wrap
    box( &a, 0, 0, 16, 16 );
    box( &b, 11, 0, 16, 16 );     // 5 px
    check_pair( 1, 120 );
    box( &b, 12, 0, 16, 16 );     // 4 px
    check_pair( 0, 122 );
    box( &b, 0, 11, 16, 16 );
    check_pair( 1, 124 );
    box( &b, 0, 12, 16, 16 );
    check_pair( 0, 126 );
    box( &a, 240, 176, 16, 16 );  // bottom right corner: xmax 255, ymax 191
    box( &b, 229, 176, 16, 16 );   // 5 px (literals: SDCC warns on "240 - 11")
    check_pair( 1, 128 );
    box( &b, 228, 176, 16, 16 );   // 4 px
    check_pair( 0, 130 );
    box( &b, 240, 165, 16, 16 );   // 5 px
    check_pair( 1, 132 );
    box( &b, 240, 164, 16, 16 );   // 4 px
    check_pair( 0, 134 );

    rt_case_end();
}

// U-collision-05: pure helpers. pixel_to_cell_coord() over its whole input
// range, cell_to_pixel_coord() over the cells of the screen (0..31), and
// hotzone_is_inside(). In the loops, got/want carry the input in the high
// byte, so a failure line names the value that failed. This is the home copy
// of the coordinate helpers (engine/src/util.c).

static void check_inside( struct hotzone_info_s *h, uint8_t x, uint8_t y, uint8_t want, uint8_t check_no ) {
    rt_check_eq16( hotzone_is_inside( h, x, y ), want, check_no );
}

static struct hotzone_info_s hz;

static void case_collision_05( void ) {
    uint16_t p;
    uint8_t c;

    rt_case_begin( "U-collision-05" );

    // the (uint8_t) cast works around a codegen bug in the CI container's z88dk (v22110)
    for ( p = 0; p < 256; p++ )
        rt_check_eq16( ( p << 8 ) | pixel_to_cell_coord( p ), ( p << 8 ) | (uint8_t) ( p / 8 ), 1 );
    for ( c = 0; c < 32; c++ ) {
        rt_check_eq16( ( (uint16_t) c << 8 ) | cell_to_pixel_coord( c ), ( (uint16_t) c << 8 ) | ( c * 8 ), 2 );
        rt_check_eq16( pixel_to_cell_coord( cell_to_pixel_coord( c ) ), c, 3 );
    }

    // a 16x16 hotzone at (40,80): the bounds are inclusive
    box( &hz.position, 40, 80, 16, 16 );
    check_inside( &hz, 40, 80, 1, 10 );     // corners
    check_inside( &hz, 55, 80, 1, 11 );
    check_inside( &hz, 40, 95, 1, 12 );
    check_inside( &hz, 55, 95, 1, 13 );
    check_inside( &hz, 47, 87, 1, 14 );     // centre
    check_inside( &hz, 39, 87, 0, 15 );     // one pixel out on each side
    check_inside( &hz, 56, 87, 0, 16 );
    check_inside( &hz, 47, 79, 0, 17 );
    check_inside( &hz, 47, 96, 0, 18 );
    check_inside( &hz, 39, 79, 0, 19 );     // one pixel out diagonally
    check_inside( &hz, 56, 96, 0, 20 );

    // hotzones at the screen corners
    box( &hz.position, 0, 0, 8, 8 );
    check_inside( &hz, 0, 0, 1, 30 );
    check_inside( &hz, 7, 7, 1, 31 );
    check_inside( &hz, 8, 0, 0, 32 );
    check_inside( &hz, 0, 8, 0, 33 );
    check_inside( &hz, 255, 191, 0, 34 );
    box( &hz.position, 248, 184, 8, 8 );
    check_inside( &hz, 255, 191, 1, 35 );
    check_inside( &hz, 248, 184, 1, 36 );
    check_inside( &hz, 247, 191, 0, 37 );
    check_inside( &hz, 255, 183, 0, 38 );
    check_inside( &hz, 0, 0, 0, 39 );

    rt_case_end();
}

// U-collision-05-cell32: cell 32, the column right of a GAME_AREA with
// RIGHT=31, is pixel 256; cell_to_pixel_coord() returns uint8_t and wraps it
// to 0 (D-12)
static void case_collision_05_cell32( void ) {
    rt_case_begin( "U-collision-05-cell32" );
    rt_check_eq16( cell_to_pixel_coord( 32 ), 256, 1 );
    rt_case_end();
}

#endif // TEST_VARIANT_base

void collision_user_init( void ) {
#ifdef TEST_VARIANT_base
    case_collision_01();
    case_collision_05();
    case_collision_05_cell32();
#endif
}

// random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
void collision_user_game_init( void ) {
    srand( 1 );
}

void collision_user_game_loop( void ) {
    static uint8_t done;
    if ( ! done ) {
        done = 1;
        rt_done();
    }
}

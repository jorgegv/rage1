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
#include <intrinsic.h>

#include "features.h"

#include "rage1/types.h"
#include "rage1/collision.h"
#include "rage1/hotzone.h"
#include "rage1/game_state.h"
#include "rage1/util.h"
#include "rage1/flow.h"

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
    struct position_data_s hero;
    rt_check_eq16( collision_check( &a, &b ), want, check_no );
    rt_check_eq16( collision_check( &b, &a ), want, check_no + 1 );
    // the hero in the place of a (#523): got and want with 1 in the high byte
    hero = game_state.hero.position;
    game_state.hero.position = a;
    rt_check_eq16( 0x100 | collision_check_hero( &b ), 0x100 | want, check_no );
    game_state.hero.position = hero;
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
// RIGHT=31, is pixel 256 (D-12, fixed by #227: it wrapped to 0 when
// cell_to_pixel_coord() returned uint8_t)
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

////////////////////////////////////////////////////////////////////////////////
// U-collision-02..04: scenarios in the game loop (task 26)
//
// The guest drives them as in the hero program: the USER_GAME_LOOP hook
// writes the keys it wants held into coll_keys, which test.jds presses (Q
// up, A down, O left, P right, SPACE fire), and checks every iteration (it
// runs after check_collisions()). The arena is game_data/map/Screen01.gdata.
// U-collision-03 (D-04, fixed by #221) runs last: before the fix it left
// active_bullets wrong.
//
// Lockstep: the hook ends with a HALT, so every iteration starts in a new
// frame and runs each once-per-frame step (hero move, enemy and bullet
// moves, collisions) exactly once: one iteration is one movement tick, on
// every toolchain (#207: without it, a correct once-per-frame guard runs
// many iterations per hero step, while the host z88dk's miscompiled guard,
// #199, moves the hero in nearly every iteration).
//
// Expected values come from the screen data and from the collision rule
// U-collision-01 checks: two boxes collide with at least 5 px of overlap on
// both axes. The hero (16x16, HSTEP = VSTEP = 2 px) walks from x 40 towards
// T1 at x 96: overlap = x + 16 - 96, so the hit comes at the first position
// with x >= 85, 86, from 84; down from y 80 towards T2 at y 136, at 126 from
// 124. With simple damage, each hero_handle_hit() takes one life and puts
// the hero back at the start (40,80), so lives count the calls.
////////////////////////////////////////////////////////////////////////////////

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/enemy.h"
#include "rage1/bullet.h"

#ifdef TEST_VARIANT_base

#define K_UP		1	// Q
#define K_DOWN		2	// A
#define K_LEFT		4	// O
#define K_RIGHT		8	// P
#define K_FIRE		16	// SPACE

uint8_t coll_keys;

// enemy indexes (order of the ENEMY lines)
enum { E_I1, E_I2, E_T1, E_T2A, E_T2B, E_K1, E_K2 };

#define START_X		40
#define START_Y		80
#define HIT1_PREV_X	84	// last x before the hit on T1
#define HIT2_PREV_Y	124	// last y before the hit on T2a/T2b
#define I2_XMAX		135	// I2 at x 120, 16 px wide
#define YMIN		( GAME_AREA_TOP * 8 )

enum { C02, C03, C04, NCASES };
static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];

static void chk16( uint8_t c, uint16_t got, uint16_t want, uint8_t check_no ) {
    if ( got == want )
        return;
    if ( ! acc[ c ].fails ) {
        acc[ c ].check = check_no;
        acc[ c ].got = got;
        acc[ c ].want = want;
    }
    if ( acc[ c ].fails < 255 )
        acc[ c ].fails++;
}

static void chk( uint8_t c, uint8_t cond, uint8_t check_no ) {
    chk16( c, cond ? 1 : 0, 1, check_no );
}

static void report( uint8_t c, const char *id ) {
    uint8_t i;
    rt_case_begin( id );
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
    rt_case_end();
}

#define HXI		( game_state.hero.position.x.part.integer )
#define HYI		( game_state.hero.position.y.part.integer )
#define LIVES		( game_state.hero.health.num_lives )
#define EACTIVE( i )	IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ \
				game_state.current_screen_ptr->enemy_data.enemies[ i ].state_index ].asset_state )
#define EKSTATE( i )	( game_state.current_screen_asset_state_table_ptr[ \
				game_state.current_screen_ptr->enemy_data.enemies[ i ].state_index ].asset_state \
				& ( F_ENEMY_ACTIVE | F_ENEMY_KILLED ) )

// compiled for the rule in game_data/flow/Rules.gdata, which never runs
void do_rule_action_enable_enemy( struct flow_rule_action_s *action ) __z88dk_fastcall;
static struct flow_rule_action_s en_action;
static uint16_t alive0;

enum {
    ST_START, ST_UP, ST_REL, ST_STEP, ST_FIRE, ST_FLY04, ST_HIT1, ST_HIT2, ST_SETTLE,
    ST_FLY03, ST_DONE
};
static uint8_t state, next_state, lives_before, prev_xy, wait_n, killed0, bullet_xmax;
static uint8_t step_x, stall_n;

// the hero has stopped (blocked at the game-area edge) after this many
// ticks without a move: generous, a held key moves it in every tick
#define STALL_TICKS	25

static void set_hero( uint8_t x, uint8_t y ) {
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

// release every key, then go to state s once the controller sees none
static void release_then( uint8_t s ) {
    coll_keys = 0;
    next_state = s;
    state = ST_REL;
}

// take one step right from (x,y) so that the hero faces right, then fire;
// then state s watches the bullet
static void fire_right_from( uint8_t x, uint8_t y, uint8_t s ) {
    set_hero( x, y );
    step_x = x;
    coll_keys = K_RIGHT;
    next_state = s;
    state = ST_STEP;
}

static void max_bullet_x( void ) {
    uint8_t i;
    for ( i = 0; i < BULLET_MAX_BULLETS; i++ )
        if ( IS_BULLET_ACTIVE( game_state.bullet.bullets[ i ] ) &&
                game_state.bullet.bullets[ i ].position.x.part.integer > bullet_xmax )
            bullet_xmax = game_state.bullet.bullets[ i ].position.x.part.integer;
}

static void run_scenario( void ) {
    switch ( state ) {

        case ST_START:
            // the first iteration ends with the screen set up (F_GAME_START)
            if ( GET_GAME_FLAG( F_GAME_START ) )
                return;
            chk16( C02, HXI, START_X, 1 );
            chk16( C02, HYI, START_Y, 2 );
            lives_before = LIVES;
            coll_keys = K_UP;
            state = ST_UP;
            return;

        case ST_UP:
            // U-collision-04: the hero walks up through I1 (inactive) to
            // the top of the game area: no hit
            chk16( C04, LIVES, lives_before, 1 );
            chk( C04, ! GET_GAME_EVENT( E_HERO_DIED ), 2 );
            if ( LIVES != lives_before ) {
                // a hit: give the life back, so the later cases can run
                LIVES = lives_before;
                release_then( ST_FIRE );
            } else if ( HYI == YMIN )
                release_then( ST_FIRE );
            return;

        case ST_REL:
            if ( game_state.controller.state )
                return;
            state = next_state;
            if ( state == ST_FIRE ) {
                // after the walk up: fire right through I2 (inactive)
                fire_right_from( 64, 56, ST_FLY04 );
            } else if ( state == ST_HIT1 ) {
                set_hero( START_X, START_Y );
                prev_xy = START_X;
                stall_n = 0;
                lives_before = LIVES;
                coll_keys = K_RIGHT;
            } else if ( state == ST_HIT2 ) {
                prev_xy = HYI;
                stall_n = 0;
                lives_before = LIVES;
                coll_keys = K_DOWN;
            } else if ( state == ST_SETTLE ) {
                wait_n = 0;
                lives_before = LIVES;
            } else if ( state == ST_FLY03 ) {
                fire_right_from( 150, 104, ST_FLY03 );
            }
            return;

        case ST_STEP:
            // one step right, released, then fire until a bullet is out
            if ( coll_keys == K_RIGHT ) {
                if ( HXI != step_x )
                    coll_keys = 0;
                return;
            }
            if ( coll_keys == 0 ) {
                if ( game_state.controller.state )
                    return;
                coll_keys = K_FIRE;
                return;
            }
            if ( game_state.bullet.active_bullets == 0 )
                return;
            coll_keys = 0;
            bullet_xmax = 0;
            killed0 = game_state.enemies_killed;
            state = next_state;
            return;

        case ST_FLY04:
            // U-collision-04: the bullet goes through I2 (inactive) to the
            // border; nothing is killed
            max_bullet_x();
            chk16( C04, game_state.enemies_killed, killed0, 10 );
            chk( C04, ! EACTIVE( E_I2 ), 11 );
            if ( game_state.bullet.active_bullets )
                return;
            chk16( C04, bullet_xmax > I2_XMAX ? 1 : bullet_xmax, 1, 12 );
            chk16( C04, LIVES, lives_before, 13 );
            release_then( ST_HIT1 );
            return;

        case ST_HIT1:
        case ST_HIT2:
            // U-collision-02: walk into T1 (right), then into T2a/T2b
            // (down, both at once): one hit each time, at the position
            // where the overlap reaches 5 px
            if ( LIVES == lives_before ) {
                if ( ( state == ST_HIT1 ? HXI : HYI ) != prev_xy )
                    stall_n = 0;
                else if ( ++stall_n == STALL_TICKS ) {
                    // walked past the enemy to the edge without a hit
                    chk( C02, 0, state == ST_HIT1 ? 10 : 20 );
                    release_then( state == ST_HIT1 ? ST_HIT2 : ST_SETTLE );
                }
                prev_xy = ( state == ST_HIT1 ) ? HXI : HYI;
                return;
            }
            chk16( C02, lives_before - LIVES, 1, state == ST_HIT1 ? 11 : 21 );
            chk16( C02, prev_xy, state == ST_HIT1 ? HIT1_PREV_X : HIT2_PREV_Y, state == ST_HIT1 ? 12 : 22 );
            chk( C02, GET_GAME_EVENT( E_HERO_DIED ), state == ST_HIT1 ? 13 : 23 );
            chk16( C02, HXI, START_X, state == ST_HIT1 ? 14 : 24 );
            chk16( C02, HYI, START_Y, state == ST_HIT1 ? 15 : 25 );
            release_then( state == ST_HIT1 ? ST_HIT2 : ST_SETTLE );
            return;

        case ST_SETTLE:
            // no further hit after the collisions (100 quiet iterations)
            chk16( C02, LIVES, lives_before, 30 );
            if ( ++wait_n < 100 )
                return;
            release_then( ST_FLY03 );
            return;

        case ST_FLY03:
            // U-collision-03: the bullet reaches K1/K2 (same place): it
            // kills one of them and active_bullets goes from 1 to 0 (D-04,
            // fixed by #221)
            if ( game_state.enemies_killed == killed0 && game_state.bullet.active_bullets )
                return;
            chk16( C03, game_state.enemies_killed - killed0, 1, 1 );
            chk16( C03, ( EACTIVE( E_K1 ) ? 1 : 0 ) + ( EACTIVE( E_K2 ) ? 1 : 0 ), 1, 2 );
            chk16( C03, game_state.bullet.active_bullets, 0, 3 );
            // the killed one is marked killed: ENABLE_ENEMY leaves it dead
            // and enemies_alive as it is (#174)
            en_action.data.enemy.num_enemy = EACTIVE( E_K1 ) ? E_K2 : E_K1;
            chk16( C03, EKSTATE( en_action.data.enemy.num_enemy ), F_ENEMY_KILLED, 4 );
            alive0 = game_state.enemies_alive;
            do_rule_action_enable_enemy( &en_action );
            chk16( C03, EKSTATE( en_action.data.enemy.num_enemy ), F_ENEMY_KILLED, 5 );
            chk16( C03, game_state.enemies_alive, alive0, 6 );
            state = ST_DONE;
            report( C02, "U-collision-02" );
            report( C04, "U-collision-04" );
            report( C03, "U-collision-03" );
            rt_done();
            return;

        default:
            return;
    }
}

#endif // TEST_VARIANT_base

// random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
void collision_user_game_init( void ) {
    srand( 1 );
}

void collision_user_game_loop( void ) {
#ifdef TEST_VARIANT_base
    run_scenario();
    // lockstep: the next iteration starts in a new frame
    if ( state != ST_DONE )
        intrinsic_halt();
#else
    static uint8_t done;
    if ( ! done ) {
        done = 1;
        rt_done();
    }
#endif
}

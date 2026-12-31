////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// CPC tier U program "core" (doc/testing/TEST-PLAN.md §6a.3), run under
// z88dk-ticks with an interrupt every 13312 T-states (6 per CPC frame): the
// 50 Hz timer and the CPC interrupt handler, and the collision and
// coordinate helpers at the CPC's 16-bit pixel coordinates.
//
// The cases run in USER_INIT, after init_program() (interrupts on); the
// program ends at the second game-loop iteration (rt_done): the first one
// drew the screen and waited for the next frame, which takes interrupts.
// UC-core-05 (CPC_SET_INK, #438) runs in the first game-loop iteration,
// after its flow rules, and so do UC-core-07 (#545) and UC-core-06 (#519),
// after its collisions.

#include <stdint.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/types.h"
#include "rage1/interrupts.h"
#include "rage1/collision.h"
#include "rage1/enemy.h"
#include "rage1/hero.h"
#include "rage1/hotzone.h"
#include "rage1/util.h"
#include "rage1/flow.h"
#include "rage1/game_state.h"
#include "rage1/map.h"
#include "rage1/dataset.h"

#include "rt.h"
#include "test_variant.h"

#ifdef TEST_VARIANT_base

////////////////////////////////////////////////////////////////////////////////
// UC-core-01: do_timer_tick() (engine/src/interrupts.c): every call adds 1
// to ticks and to frame; frame 50 is 0 of the next second, second 60 is 0
// of the next minute, minute 60 is 0 of the next hour, the 32-bit ticks
// carries across its bytes.  Run with interrupts off; current_time is put
// back as found.
////////////////////////////////////////////////////////////////////////////////

// engine/src/interrupts.c; no header declares it
void do_timer_tick( void );

static struct time_s saved_time;

static void set_time( uint8_t h, uint8_t m, uint8_t s, uint8_t f, uint32_t t ) {
    current_time.hour = h;
    current_time.min = m;
    current_time.sec = s;
    current_time.frame = f;
    current_time.ticks = t;
}

// h:m:s.f and ticks are as given
static void time_is( uint8_t h, uint8_t m, uint8_t s, uint8_t f, uint32_t t, uint8_t check_no ) {
    rt_check_eq16( current_time.hour, h, check_no );
    rt_check_eq16( current_time.min, m, check_no + 1 );
    rt_check_eq16( current_time.sec, s, check_no + 2 );
    rt_check_eq16( current_time.frame, f, check_no + 3 );
    rt_check_eq16( (uint16_t) ( current_time.ticks >> 16 ), (uint16_t) ( t >> 16 ), check_no + 4 );
    rt_check_eq16( (uint16_t) current_time.ticks, (uint16_t) t, check_no + 5 );
}

static void case_core_01( void ) {
    uint8_t i;

    rt_case_begin( "UC-core-01" );
    intrinsic_di();
    saved_time = current_time;

    set_time( 0, 0, 0, 0, 0 );
    do_timer_tick();
    time_is( 0, 0, 0, 1, 1, 1 );

    // 49 more ticks: the first second
    for ( i = 0; i < 49; i++ )
        do_timer_tick();
    time_is( 0, 0, 1, 0, 50, 10 );

    set_time( 0, 0, 59, 49, 0x0000FFFFUL );
    do_timer_tick();
    time_is( 0, 1, 0, 0, 0x00010000UL, 20 );

    set_time( 0, 59, 59, 49, 0x00FFFFFFUL );
    do_timer_tick();
    time_is( 1, 0, 0, 0, 0x01000000UL, 30 );

    set_time( 7, 59, 59, 48, 0 );
    do_timer_tick();
    time_is( 7, 59, 59, 49, 1, 40 );

    current_time = saved_time;
    intrinsic_ei();
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-02: the CPC interrupt handler (engine/src/cpc/rage1_cpc_isr_body.inc)
// under real IM 1 interrupts: z88dk-ticks raises one every 13312 T-states and
// a HALT ends at the next one, so n HALTs are n interrupts.  Every 6th
// interrupt is a frame tick (do_timer_tick): 6 n interrupts are n ticks,
// and the divide-by-six counter comes back to where it was.  While the
// 50 Hz body is marked busy (isr_busy), the frame ticks are dropped and the
// counter still turns.
////////////////////////////////////////////////////////////////////////////////

extern uint8_t cpc_isr_div_counter;
extern uint8_t isr_busy;

static void halts( uint16_t n ) {
    while ( n-- )
        intrinsic_halt();
}

static uint32_t t0;
static uint8_t d0;

static void case_core_02( void ) {
    uint8_t i;

    rt_case_begin( "UC-core-02" );

    // interrupts are on (init_interrupts(); the HALTs would never end
    // otherwise, and the run would end at the T-state bound)
    halts( 1 );
    t0 = current_time.ticks;
    d0 = cpc_isr_div_counter;
    rt_check( d0 < 6, 1 );

    // 60 interrupts: 10 frame ticks
    halts( 60 );
    rt_check_eq16( (uint16_t) ( current_time.ticks - t0 ), 10, 2 );
    rt_check_eq16( cpc_isr_div_counter, d0, 3 );

    // one at a time: the counter advances by 1 mod 6, the tick comes when
    // it wraps to 0
    t0 = current_time.ticks;
    for ( i = 1; i <= 6; i++ ) {
        halts( 1 );
        rt_check_eq16( cpc_isr_div_counter, ( d0 + i ) % 6, 10 + i );
        rt_check_eq16( (uint16_t) ( current_time.ticks - t0 ),
                       ( ( d0 + i ) >= 6 ) ? 1 : 0, 20 + i );
    }

    // busy: 12 interrupts, 2 frame ticks dropped
    t0 = current_time.ticks;
    intrinsic_di();
    isr_busy = 1;
    intrinsic_ei();
    halts( 12 );
    intrinsic_di();
    isr_busy = 0;
    intrinsic_ei();
    rt_check_eq16( (uint16_t) ( current_time.ticks - t0 ), 0, 30 );
    rt_check_eq16( cpc_isr_div_counter, d0, 31 );

    // and the ticks come back
    halts( 6 );
    rt_check_eq16( (uint16_t) ( current_time.ticks - t0 ), 1, 32 );

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-03: collision_check() truth table (as U-collision-01) at CPC
// pixel coordinates: x up to 319, past the 8-bit range of the ZX.  Boxes
// shrink by 2 px per side, so two collide only with at least 5 px of
// overlap on both axes.  Box b against each side of a 16x16 box a,
// separated by 8 px, touching, and overlapping by 1 to 6 px; both argument
// orders (check numbers 1 + base * 64 + side * 16 + offset * 2 + order).
////////////////////////////////////////////////////////////////////////////////

// a box of w x h pixels with its top left corner at (x, y)
static void box( struct position_data_s *p, uint16_t x, uint16_t y, uint8_t w, uint8_t h ) {
    p->x.value = FFP_FROM_PIXEL( x );
    p->y.value = FFP_FROM_PIXEL( y );
    p->xmax = x + w - 1;
    p->ymax = y + h - 1;
}

static struct position_data_s a, b;

#define NUM_OVERLAPS	8
static const int8_t overlap[ NUM_OVERLAPS ]	= { -8, 0, 1, 2, 3, 4, 5, 6 };
static const uint8_t expect[ NUM_OVERLAPS ]	= {  0, 0, 0, 0, 0, 0, 1, 1 };

// box a: across x 255/256 (an 8-bit x would wrap there), and at the
// right edge of the CPC screen (xmax 319)
#define NUM_BASES	3
static const uint16_t base_x[ NUM_BASES ]	= { 100, 248, 303 };
static const uint16_t base_y[ NUM_BASES ]	= { 80, 100, 160 };

// the hero in the place of a (#523): got and want with 1 in the high byte
static void check_hero( uint8_t want, uint8_t check_no ) {
    struct position_data_s hero;
    hero = game_state.hero.position;
    game_state.hero.position = a;
    rt_check_eq16( 0x100 | collision_check_hero( &b ), 0x100 | want, check_no );
    game_state.hero.position = hero;
}

static void check_pair( uint8_t want, uint8_t check_no ) {
    rt_check_eq16( collision_check( &a, &b ), want, check_no );
    rt_check_eq16( collision_check( &b, &a ), want, check_no + 1 );
    check_hero( want, check_no );
}

static void case_core_03( void ) {
    uint8_t k, side, i;
    uint16_t ax, ay;
    int8_t ov;

    rt_case_begin( "UC-core-03" );

    for ( k = 0; k < NUM_BASES; k++ ) {
        ax = base_x[ k ];
        ay = base_y[ k ];
        box( &a, ax, ay, 16, 16 );
        for ( side = 0; side < 4; side++ ) {
            for ( i = 0; i < NUM_OVERLAPS; i++ ) {
                ov = overlap[ i ];
                switch ( side ) {
                    case 0:     // b at the right of a (left of it for the last base, at the screen edge)
                        if ( k == NUM_BASES - 1 )
                            box( &b, ax - 16 + ov, ay, 16, 16 );
                        else
                            box( &b, ax + 16 - ov, ay, 16, 16 );
                        break;
                    case 1:     // b at the left of a
                        box( &b, ax - 16 + ov, ay, 16, 16 );
                        break;
                    case 2:     // b below a
                        box( &b, ax, ay + 16 - ov, 16, 16 );
                        break;
                    default:    // b above a
                        box( &b, ax, ay - 16 + ov, 16, 16 );
                        break;
                }
                check_pair( expect[ i ], 1 + k * 64 + side * 16 + i * 2 );
            }
        }
    }

    // a 16x16 box at x 240 and an 8x8 box 5 and 4 px into it from x 251,
    // 252: the 8-bit sums of the ZX would wrap at 256
    box( &a, 240, 40, 16, 16 );
    box( &b, 251, 44, 8, 8 );
    check_pair( 1, 200 );
    box( &b, 252, 44, 8, 8 );
    check_pair( 0, 202 );
    // the same 256 px further right on the ZX would be x 0: no collision
    box( &b, 0, 44, 8, 8 );
    check_pair( 0, 204 );

    // boxes 1 and 2 px wide or high at the screen's edge, where xmax - 2 or
    // ymax - 2 would wrap: no collision with a box far away (#519, #523)
    box( &a, 100, 80, 16, 16 );
    for ( i = 1; i < 3; i++ ) {
        box( &b, 0, 84, i, 8 );
        check_pair( 0, 204 + i * 2 );
        box( &b, 104, 0, 8, i );
        check_pair( 0, 208 + i * 2 );
    }

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-04: the coordinate helpers (engine/src/util.c) over the CPC
// screen, x 0..319 and cells 0..39, and hotzone_is_inside() with x past 255
// (got/want carry the input in the high byte in the loops)
////////////////////////////////////////////////////////////////////////////////

static struct hotzone_info_s hz;

static void check_inside( uint16_t x, uint16_t y, uint8_t want, uint8_t check_no ) {
    rt_check_eq16( hotzone_is_inside( &hz, x, y ), want, check_no );
}

static void case_core_04( void ) {
    uint16_t p;
    uint8_t c;

    rt_case_begin( "UC-core-04" );

    for ( p = 0; p < 320; p++ )
        rt_check_eq16( pixel_to_cell_coord( p ), p / 8, 1 );
    for ( c = 0; c < 40; c++ ) {
        rt_check_eq16( ( (uint16_t) c << 9 ) + cell_to_pixel_coord( c ), ( (uint16_t) c << 9 ) + c * 8, 2 );
        rt_check_eq16( pixel_to_cell_coord( cell_to_pixel_coord( c ) ), c, 3 );
    }

    // a 16x16 hotzone at (250, 80), across x 255/256: inclusive bounds
    box( &hz.position, 250, 80, 16, 16 );
    check_inside( 250, 80, 1, 10 );
    check_inside( 265, 95, 1, 11 );
    check_inside( 256, 87, 1, 12 );
    check_inside( 249, 87, 0, 13 );
    check_inside( 266, 87, 0, 14 );
    check_inside( 10, 87, 0, 15 );      // 266 - 256 on an 8-bit x

    // the right edge of the CPC screen
    box( &hz.position, 312, 184, 8, 8 );
    check_inside( 319, 191, 1, 20 );
    check_inside( 312, 184, 1, 21 );
    check_inside( 311, 191, 0, 22 );
    check_inside( 56, 191, 0, 23 );     // 312 - 256

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-05: the flow action CPC_SET_INK (#433, engine/src/flow.c) through
// the rule of game_data/flow/Ink.gdata, run by the game loop: the action
// table reaches do_rule_action_cpc_set_ink(), the rule's actions hold the
// gate array pen and ink number of each PEN and FW, and the rule ran to its
// last action, SET_USER_FLAG 0x01.  The inks themselves are not checked:
// z88dk-ticks keeps no OUT (tier C does, C-palette_cpc-*).  The expected ink
// numbers are the gate array's for firmware colours 1 (blue) and 18 (bright
// green, BRIGHT_GREEN in the default CPC_COLOR_MAP, doc/design/DATAGEN.md)
////////////////////////////////////////////////////////////////////////////////

typedef void (*act_fn)( struct flow_rule_action_s * ) __z88dk_fastcall;
extern act_fn rule_action_fn[];
void do_rule_action_cpc_set_ink( struct flow_rule_action_s *action ) __z88dk_fastcall;

#define HW_INK_BLUE		0x04	// firmware colour 1
#define HW_INK_BRIGHT_GREEN	0x12	// firmware colour 18

static void check_ink( struct flow_rule_action_s *a, uint8_t pen, uint8_t hw_ink, uint8_t check_no ) {
    rt_check_eq16( a->type, RULE_ACTION_CPC_SET_INK, check_no );
    rt_check_eq16( a->data.cpc_ink.pen, pen, check_no + 1 );
    rt_check_eq16( a->data.cpc_ink.hw_ink, hw_ink, check_no + 2 );
}

static void case_core_05( void ) {
    struct flow_rule_table_s *t = &game_state.current_screen_ptr->flow_data.rule_tables.game_loop;
    struct flow_rule_s *r;

    rt_case_begin( "UC-core-05" );
    rt_check( rule_action_fn[ RULE_ACTION_CPC_SET_INK ] == do_rule_action_cpc_set_ink, 1 );
    rt_check( GET_USER_FLAG( 0x01 ) != 0, 2 );
    rt_check_eq16( t->num_rules, 1, 3 );
    if ( t->num_rules == 1 ) {
        r = t->rules[ 0 ];
        rt_check_eq16( r->num_actions, 3, 4 );
        if ( r->num_actions == 3 ) {
            check_ink( &r->actions[ 0 ], 1, HW_INK_BLUE, 10 );		// PEN=1 FW=1
            check_ink( &r->actions[ 1 ], 16, HW_INK_BRIGHT_GREEN, 20 );	// PEN=BORDER FW=BRIGHT_GREEN
            rt_check_eq16( r->actions[ 2 ].type, RULE_ACTION_SET_USER_FLAG, 30 );
        }
    }
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-06 (#519): an active enemy of the initial screen has no position
// (x, y, xmax and ymax are 0) until the end of the first game-loop
// iteration, after check_collisions(): it must not hit the hero, who is far
// from 0,0.  Runs in that iteration; the check is also made here, because
// check_collisions() may skip it (RUN_ONLY_ONCE_PER_FRAME)
////////////////////////////////////////////////////////////////////////////////

static void case_core_06( void ) {
    struct enemy_info_s *e = &game_state.current_screen_ptr->enemy_data.enemies[ 0 ];

    rt_case_begin( "UC-core-06" );
    rt_check_eq16( game_state.hero.health.num_lives, 3, 1 );	// LIVES of the common Hero01.gdata
    rt_check_eq16( game_state.current_screen_ptr->enemy_data.num_enemies, 2, 2 );
    rt_check( IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ e->state_index ].asset_state ) != 0, 3 );
    rt_check_eq16( e->position.xmax, 0, 4 );
    rt_check_eq16( e->position.ymax, 0, 5 );
    collision_check_hero_with_sprites();
    rt_check_eq16( game_state.hero.health.num_lives, 3, 6 );
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-core-07 (#545): an enemy of the initial screen that the last game left
// over the hero's start does not hit him in the first game-loop iteration.
// The program plays one game: USER_INIT puts the enemy there.  Its position
// is cleared after the check, for UC-core-06
////////////////////////////////////////////////////////////////////////////////

static void leave_enemy_over_start( void ) {
    box( &banked_assets->all_screens[ 0 ].enemy_data.enemies[ 1 ].position, 20, 20, 16, 16 );
}

static void case_core_07( void ) {
    struct enemy_info_s *e = &game_state.current_screen_ptr->enemy_data.enemies[ 1 ];

    rt_case_begin( "UC-core-07" );
    rt_check( IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ e->state_index ].asset_state ) != 0, 1 );
    rt_check_eq16( game_state.hero.health.num_lives, 3, 2 );	// LIVES of the common Hero01.gdata
    rt_case_end();
    box( &e->position, 0, 0, 1, 1 );
}

#endif // TEST_VARIANT_base

void core_user_init( void ) {
#ifdef TEST_VARIANT_base
    case_core_01();
    case_core_02();
    case_core_03();
    case_core_04();
    leave_enemy_over_start();
#endif
}

static uint8_t loops;

void core_user_game_loop( void ) {
#ifdef TEST_VARIANT_base
    if ( loops == 0 ) {
        case_core_05();
        case_core_07();
        case_core_06();
    }
#endif
    if ( ++loops == 2 )
        rt_done();
}

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "game_state" (doc/testing/TEST-PLAN.md 6.12).
//
// Every game function of the program is a hook here, and each appends a
// letter to a trace: U user_init, M menu, I intro, G user_game_init, O
// game over, E game end. The program plays two games and stops at the
// third menu (variant base):
//
//   game 1: U-game_state-01 in USER_GAME_INIT (the state as the engine reset
//           it, then the same after dirtying everything and resetting it
//           again with rt_reset_game()); then, from the USER_GAME_LOOP hook:
//           game_time over 300 ticks (-06), 60 HALTs against current_time
//           (-06), a pause (-04, test.jds presses Y when gs_pause is set), a
//           warp to Screen02 that also stores a flow var, more state
//           changed by hand, and the hero put on enemy E2 until the lives
//           run out (game over);
//   game 2: starts from the same state as game 1 (-02), ends after 10
//           iterations with an END_OF_GAME rule;
//   third menu: the trace (-02), hook counts (-05), reports, rt_done.
//
// Every iteration checks that the GAME_LOOP rule's custom action and the
// USER_GAME_LOOP hook ran the same number of times (-05), that the custom
// state data kept what the hook last wrote (-05), and that game_time only
// moves by +1 (-06); the first iteration of each game checks that game_time
// is still 0 (-06-first, D-18). The rate of game_time (-06-rate) needs a
// correctly compiled timer: where a probe shows the host z88dk's #199
// miscompile, the case reports SKIP #199. U-game_state-07 is checked by
// test.jds.
//
// Variant stale_map (U-game_state-03, D-30): game 1 warps to Screen02 and
// ends there with an END_OF_GAME rule; the first USER_GAME_LOOP hook of game
// 2 calls rt_done, and test.jds reports the case from the game events.
//
// No verdict depends on how many times a per-frame step runs in a frame
// (D-54, #199) or on how long an iteration takes: waits count iterations
// or events, and times are engine ticks (current_time) with a tolerance.
// The hook ends with a HALT, so every iteration takes at least one frame.
//
// Expected values come from the game data (game_data/, game_config.extra,
// the common hero: LIVES NUM_LIVES=3) and the documented semantics
// (doc/DATAGEN.md GAME_FUNCTION, CUSTOM_STATE_DATA, GAME_TIME_* checks:
// "seconds since game start"; TEST-PLAN.md 6.12 and 13 Q6b), never from the
// engine code under test. The code is kept small: on 128K all of it is home
// code, which must end below 0xC000.

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/interrupts.h"
#include "rage1/controller.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// hooks common to both variants
////////////////////////////////////////////////////////////////////////////////

static char trace[ 12 ];
static uint8_t ntrace, games, menus, wait, phase, done;

static void tr( char c ) __z88dk_fastcall {
    if ( ntrace < sizeof( trace ) )
        trace[ ntrace++ ] = c;
}

// a screen of 60 frames after each game: the next game starts more than a
// second after this one's last timer update (U-game_state-06-first), and
// its first iteration in another frame (U-game_state-03)
static void pause60( void ) {
    uint8_t i;
    for ( i = 60; i; i-- )
        intrinsic_halt();
}

#ifdef TEST_VARIANT_base
static void report_and_finish( void );
#endif

void gs_menu( void ) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    tr( 'M' );
#ifdef TEST_VARIANT_base
    if ( ++menus == 3 )
        report_and_finish();
#endif
}

void gs_intro( void ) {
    tr( 'I' );
}

////////////////////////////////////////////////////////////////////////////////
// variant base
////////////////////////////////////////////////////////////////////////////////

#ifdef TEST_VARIANT_base

// expected values (game data)
#define S1_X		24	// Screen01 HERO STARTUP_XPOS/YPOS
#define S1_Y		24
#define NUM_LIVES	3	// common Hero01.gdata
#define NUM_ENEMIES	3	// E1 (Screen01), E2, E3 (Screen02)
#define NUM_VARS	3	// flow vars 0-2 (Rules.gdata uses VAR_ID=2)
#define E2_X		120	// Screen02 E2
#define E2_Y		80
#define DATA_SIZE	8	// CUSTOM_STATE_DATA SIZE=8
#define WINDOW		300	// ticks of game_time measured
#define PAUSE_TICKS	150	// test.jds keeps the game paused 150 frames
#define TIMEOUT		250	// iterations for something that must happen

////////////////////////////////////////////////////////////////////////////////
// per-case accounting (as in the inventory program)
////////////////////////////////////////////////////////////////////////////////

enum { C01, C02, C04, C05, C06, C06F, C06R, NCASES };
static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];

// a check: id is ID( case, check number ), check numbers below 40
#define ID( c, n )	( (uint8_t) ( (c) * 40 + (n) ) )

static void chk16( uint8_t id, uint16_t got, uint16_t want ) __z88dk_callee {
    uint8_t c;
    if ( got == want )
        return;
    c = id / 40;
    if ( ! acc[ c ].fails ) {
        acc[ c ].check = id % 40;
        acc[ c ].got = got;
        acc[ c ].want = want;
    }
    if ( acc[ c ].fails < 255 )
        acc[ c ].fails++;
}

static void chk( uint8_t id, uint8_t cond ) __z88dk_callee {
    chk16( id, cond ? 1 : 0, 1 );
}

static void replay( uint8_t c, const char *id ) {
    uint8_t i;
    rt_case_begin( id );
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
}

static void report( uint8_t c, const char *id ) {
    replay( c, id );
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// state
////////////////////////////////////////////////////////////////////////////////

// written by the hooks, compared at the end (U-game_state-05)
static uint8_t n_user_init, n_custom;
static uint16_t rule_ticks, hook_ticks;
// custom data the hook expects to find (U-game_state-05)
static uint8_t model[ DATA_SIZE ];
// read by test.jds: 1 = press Y now (U-game_state-04)
uint8_t gs_pause;

// U-game_state-01: the state is the initial one (checks n to n + 10)
static void check_initial( uint8_t n ) __z88dk_fastcall {
    uint8_t i, j;
    struct asset_state_s *s;

    chk16( ID( C01, n ), game_state.current_screen, MAP_INITIAL_SCREEN );
    // Screen01's hero start: the initial screen is Screen01
    chk16( ID( C01, n + 1 ), game_state.hero.position.x.part.integer, S1_X );
    chk16( ID( C01, n + 2 ), game_state.hero.position.y.part.integer, S1_Y );
    chk16( ID( C01, n + 3 ), game_state.hero.health.num_lives, NUM_LIVES );
    chk16( ID( C01, n + 4 ), game_state.enemies_alive, NUM_ENEMIES );
    chk16( ID( C01, n + 5 ), game_state.enemies_killed, 0 );
    chk16( ID( C01, n + 6 ), game_state.flags, F_GAME_START );
    chk16( ID( C01, n + 7 ), game_state.loop_flags, 0 );
    chk16( ID( C01, n + 8 ), game_state.user_flags, 0 );
    for ( i = 0; i < NUM_VARS; i++ )
        chk16( ID( C01, n + 9 ), all_flow_vars[ i ], 0 );
    for ( i = 0; i < MAP_NUM_SCREENS; i++ ) {
        s = all_screen_asset_state_tables[ i ].states;
        for ( j = all_screen_asset_state_tables[ i ].num_states; j; j--, s++ )
            chk16( ID( C01, n + 10 ), s->asset_state, s->asset_initial_state );
    }
}

// every asset state of screen i inverted
static void invert_states( uint8_t i ) __z88dk_fastcall {
    uint8_t j;
    struct asset_state_s *s = all_screen_asset_state_tables[ i ].states;
    for ( j = all_screen_asset_state_tables[ i ].num_states; j; j--, s++ )
        s->asset_state ^= 0xFF;
}

// U-game_state-02: what the second game must start from
#define SNAP_MAX	32
static uint8_t snap[ SNAP_MAX ], now[ SNAP_MAX ];

static uint8_t take( uint8_t *b ) __z88dk_fastcall {
    uint8_t i, j, *p = b;
    struct asset_state_s *s;
    *p++ = game_state.current_screen;
    *p++ = game_state.hero.position.x.part.integer;
    *p++ = game_state.hero.position.y.part.integer;
    *p++ = game_state.hero.health.num_lives;
    *p++ = game_state.flags;
    *p++ = game_state.loop_flags;
    *p++ = game_state.user_flags;
    *p++ = game_state.enemies_alive;
    *p++ = game_state.enemies_alive >> 8;
    *p++ = game_state.enemies_killed;
    *p++ = game_state.enemies_killed >> 8;
    *p++ = game_state.game_time;
    *p++ = game_state.game_time >> 8;
    for ( i = 0; i < NUM_VARS; i++ )
        *p++ = all_flow_vars[ i ];
    for ( i = 0; i < MAP_NUM_SCREENS; i++ ) {
        s = all_screen_asset_state_tables[ i ].states;
        for ( j = all_screen_asset_state_tables[ i ].num_states; j; j--, s++ )
            *p++ = s->asset_state;
    }
    return p - b;
}

static uint16_t ticks( void ) {
    uint16_t t;
    intrinsic_di();
    t = current_time.ticks;
    intrinsic_ei();
    return t;
}

// U-game_state-06: 60 HALTs (60 interrupts) move current_time by 60 frames,
// and the frame count wraps at 50 into the seconds
static void clock_check( void ) {
    uint8_t i, f0, s0, m0;
    uint16_t t0;
    int16_t d;

    // just after an interrupt: the next one is a frame away
    intrinsic_halt();
    t0 = current_time.ticks;
    f0 = current_time.frame;
    s0 = current_time.sec;
    m0 = current_time.min;
    for ( i = 60; i; i-- )
        intrinsic_halt();
    chk16( ID( C06, 5 ), (uint16_t) current_time.ticks - t0, 60 );
    d = ( (int16_t) (int8_t) ( current_time.min - m0 ) * 60 + (int8_t) ( current_time.sec - s0 ) ) * 50
        + (int8_t) ( current_time.frame - f0 );
    chk16( ID( C06, 6 ), d, 60 );
    chk( ID( C06, 7 ), f0 < 50 && current_time.frame < 50 && s0 < 60 && current_time.sec < 60 );
}

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

// GAME_LOOP rule action of both screens (Rules.gdata), once per iteration
void gs_tick( uint8_t param ) {
    (void) param;
    rule_ticks++;
}

// GAME_FUNCTION TYPE=CUSTOM, called from USER_GAME_INIT through its macro
void gs_custom( void ) {
    n_custom++;
}

void gs_user_init( void ) {
    tr( 'U' );
    n_user_init++;
}

void gs_game_over( void ) {
    tr( 'O' );
    chk( ID( C02, 2 ), GET_GAME_FLAG( F_GAME_OVER ) && ! GET_GAME_FLAG( F_GAME_END ) );
    pause60();
}

void gs_game_end( void ) {
    tr( 'E' );
    chk( ID( C02, 3 ), GET_GAME_FLAG( F_GAME_END ) && ! GET_GAME_FLAG( F_GAME_OVER ) );
    pause60();
}

enum { PH_WINDOW, PH_CLOCK, PH_PAUSE, PH_WARP, PH_DIE, PH_G2 };

static uint8_t first, size, reached;	// reached: bit n, phase n done
static uint16_t t_first, t_prev, gt_first, gt_prev;

void gs_user_game_init( void ) {
    uint8_t i;

    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    tr( 'G' );
    // game_time is 0 at the start of every game (U-game_state-06)
    chk16( ID( C06, 1 ), game_state.game_time, 0 );

    if ( ++games == 1 ) {
        size = take( snap );
        // U-game_state-01: the state as the engine reset it, then every
        // part of it changed and reset again
        check_initial( 1 );
        game_state.current_screen ^= 1;		// the other screen
        hero_set_position_x( &game_state.hero, 100 );
        hero_set_position_y( &game_state.hero, 100 );
        game_state.hero.health.num_lives = 0;
        game_state.enemies_alive = 0;
        game_state.enemies_killed = 9;
        game_state.flags = (uint8_t) ~F_GAME_START;
        game_state.loop_flags = 0xFF;
        game_state.user_flags = 0xFF;
        for ( i = 0; i < NUM_VARS; i++ )
            all_flow_vars[ i ] = 0xFF;
        for ( i = 0; i < MAP_NUM_SCREENS; i++ )
            invert_states( i );
        rt_reset_game();
        check_initial( 21 );
        phase = PH_WINDOW;
    } else {
        // U-game_state-02: game 2 starts from the state game 1 started from
        chk16( ID( C02, 1 ), take( now ), size );
        for ( i = 0; i < size; i++ )
            chk16( ID( C02, 10 ), ( i << 8 ) | now[ i ], ( i << 8 ) | snap[ i ] );
        phase = PH_G2;
    }

    // U-game_state-05: GAME_FUNCTION TYPE=CUSTOM, custom data
    CALL_CODESET_FUNCTION_GS_CUSTOM();
    for ( i = 0; i < DATA_SIZE; i++ )
        game_state.custom_data[ i ] = model[ i ] = 0xA0 + i;
    rule_ticks = hook_ticks = 0;
    first = 1;
    wait = 0;
}

// Toolchain probe for U-game_state-06-rate: probe() has the shape of
// timer_update_all_timers() (engine/src/timer.c), a static last value
// compared with a struct field, stored when different. The z88dk of the
// development host miscompiles that shape (#199): it stores the difference
// instead of the value, and the engine's game_time then counts iterations,
// not seconds. Fed 1, 1, 2, 2, a correct build runs it twice and keeps 2;
// the miscompiled one runs 3 times and keeps 1. This detects the compiler,
// not the engine.
static struct { uint8_t a, b, src; } probe_in;
static uint8_t probe_last, probe_runs;

static void probe( void ) {
    if ( probe_in.src != probe_last ) {
        probe_last = probe_in.src;
        probe_runs++;
    }
}

static uint8_t probe_miscompiled( void ) {
    probe_in.src = 1;
    probe();
    probe();
    probe_in.src = 2;
    probe();
    probe();
    return probe_runs != 2 || probe_last != 2;
}

static void report_and_finish( void ) {
    static const char want_trace[] = "UMIGOMIGEM";
    uint8_t i;

    // U-game_state-02: menu, intro, game, game over, menu, intro, game,
    // game end, menu
    chk16( ID( C02, 8 ), ntrace, sizeof( want_trace ) - 1 );
    for ( i = 0; i < sizeof( want_trace ) - 1; i++ )
        chk16( ID( C02, 9 ), trace[ i ], want_trace[ i ] );
    // U-game_state-05: user_init once, user_game_init once per game, the
    // custom function once per call, the custom data size
    chk16( ID( C05, 3 ), n_user_init, 1 );
    chk16( ID( C05, 4 ), games, 2 );
    chk16( ID( C05, 5 ), n_custom, 2 );
    chk16( ID( C05, 6 ), sizeof( game_state.custom_data ), DATA_SIZE );
    // the measurements of game 1 all took place (a game cut short must
    // not pass them)
    chk( ID( C04, 3 ), reached & ( 1 << PH_PAUSE ) );
    chk( ID( C06, 9 ), reached & ( 1 << PH_CLOCK ) );
    chk( ID( C06R, 3 ), reached & ( 1 << PH_WINDOW ) );

    report( C01, "U-game_state-01" );
    report( C02, "U-game_state-02" );
    report( C04, "U-game_state-04" );
    report( C05, "U-game_state-05" );
    report( C06, "U-game_state-06" );
    report( C06F, "U-game_state-06-first" );
    if ( probe_miscompiled() ) {
        // game_time is broken by the compiler, not by the engine: SKIP,
        // with what the rate check measured
        replay( C06R, "U-game_state-06-rate" );
        rt_case_skip( "#199 probe: stored diff" );
    } else
        report( C06R, "U-game_state-06-rate" );
    done = 1;
    rt_done();
}

void gs_user_game_loop( void ) {
    uint16_t t, gt, d, e;
    uint8_t i;

    if ( done )
        return;
    t = ticks();
    gt = game_state.game_time;

    // U-game_state-05: the GAME_LOOP rule ran once in this iteration, as
    // this hook; the custom data is what the hook left
    chk16( ID( C05, 1 ), rule_ticks, ++hook_ticks );
    for ( i = 0; i < DATA_SIZE; i++ )
        chk16( ID( C05, 2 ), game_state.custom_data[ i ], model[ i ] );
    game_state.custom_data[ DATA_SIZE - 1 ] = ++model[ DATA_SIZE - 1 ];

    // U-game_state-06: game_time moves by +1; -first: still 0 after the
    // first iteration of each game (D-18)
    if ( first ) {
        first = 0;
        chk16( ID( C06F, games ), gt, 0 );
        t_first = t;
        gt_first = gt;
    } else if ( gt != gt_prev )
        chk16( ID( C06, 3 ), gt, gt_prev + 1 );

    switch ( phase ) {
        case PH_WINDOW:
            // U-game_state-06-rate: one second of game_time per 50 ticks of
            // play, within one second
            d = ( t - t_first ) / 50;
            e = gt - gt_first;
            chk16( ID( C06R, 1 ), ( e <= d + 1 && e + 1 >= d ) ? 0 : e, 0 );
            if ( t - t_first >= WINDOW ) {
                chk( ID( C06R, 2 ), e + 1 >= WINDOW / 50 );
                reached |= 1 << PH_WINDOW;
                phase = PH_CLOCK;
            }
            break;
        case PH_CLOCK:
            clock_check();
            reached |= 1 << PH_CLOCK;
            gs_pause = 1;
            phase = PH_PAUSE;
            break;
        case PH_PAUSE:
            // U-game_state-04: an iteration that spans the whole pause (the
            // loop froze, then resumed), and game_time did not count it
            if ( t - t_prev >= PAUSE_TICKS ) {
                chk16( ID( C04, 1 ), gt - gt_prev < 2 ? 0 : gt - gt_prev, 0 );
                reached |= 1 << PH_PAUSE;
                phase = PH_WARP;
                wait = 0;
            } else if ( ++wait > TIMEOUT ) {
                chk16( ID( C04, 2 ), t - t_prev, PAUSE_TICKS );	// never froze
                phase = PH_WARP;
                wait = 0;
            }
            break;
        case PH_WARP:
            if ( ! wait++ )
                SET_USER_FLAG( 0x01 );
            else if ( game_state.current_screen != MAP_INITIAL_SCREEN ) {
                // the warp rule stored flow var 2; more state changed for
                // game 2 to start without (U-game_state-02)
                chk16( ID( C02, 4 ), all_flow_vars[ 2 ], 7 );
                game_state.user_flags |= 0x40;
                game_state.enemies_killed = 2;
                game_state.enemies_alive = 1;
                invert_states( MAP_INITIAL_SCREEN );
                phase = PH_DIE;
                wait = 0;
            } else if ( wait > TIMEOUT ) {
                chk( ID( C02, 5 ), 0 );			// no warp
                report_and_finish();
            }
            break;
        case PH_DIE:
            // the hero on E2 until the lives run out (a hit puts it back at
            // the start): game over
            hero_set_position_x( &game_state.hero, E2_X );
            hero_set_position_y( &game_state.hero, E2_Y );
            SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
            if ( ++wait > TIMEOUT ) {
                chk( ID( C02, 6 ), 0 );			// no game over
                report_and_finish();
            }
            break;
        default:	// PH_G2: game 2 ends after 10 iterations
            if ( ++wait == 10 )
                SET_USER_FLAG( 0x02 );
            else if ( wait > TIMEOUT ) {
                chk( ID( C02, 7 ), 0 );			// no game end
                report_and_finish();
            }
            break;
    }
    t_prev = t;
    gt_prev = gt;

    // every iteration takes at least one frame
    if ( ! done )
        intrinsic_halt();
}

#endif // TEST_VARIANT_base

////////////////////////////////////////////////////////////////////////////////
// variant stale_map (U-game_state-03, D-30)
////////////////////////////////////////////////////////////////////////////////

#ifdef TEST_VARIANT_stale_map

void gs_tick( uint8_t param ) {
    (void) param;
}

void gs_custom( void ) {
}

void gs_user_init( void ) {
    tr( 'U' );
}

void gs_game_over( void ) {
    tr( 'O' );
    pause60();
}

void gs_game_end( void ) {
    tr( 'E' );
    pause60();
}

void gs_user_game_init( void ) {
    srand( 1 );
    tr( 'G' );
    games++;
    wait = 0;
    phase = 0;
}

void gs_user_game_loop( void ) {
    // game 2, first iteration: test.jds reports U-game_state-03 here
    if ( games == 2 ) {
        rt_done();
        return;
    }
    // game 1: to Screen02, and end the game there
    if ( ++wait == 3 )
        SET_USER_FLAG( 0x01 );
    else if ( game_state.current_screen != MAP_INITIAL_SCREEN && ++phase == 3 )
        SET_USER_FLAG( 0x02 );
    intrinsic_halt();
}

#endif // TEST_VARIANT_stale_map

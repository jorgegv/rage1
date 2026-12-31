////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "damage" (doc/testing/TEST-PLAN.md 6.5).
//
// The guest drives the scenarios from its USER_GAME_LOOP hook: it runs a
// list of phases, puts the hero where a phase needs it
// (hero_set_position_x/y and a redraw, as the warp code does) and asks
// test.jds for the fire key through dmg_keys. The hook runs after the hero
// actions and collisions of its iteration, so it sees each hit (lives,
// health, game events) in the iteration in which it happened.
//
// Lockstep: the hook ends with a HALT, so the next iteration starts in a
// new frame and every iteration runs the once-per-frame steps (enemy and
// hero moves, tile checks, immunity countdown, collisions) exactly once:
// one iteration is one game-loop movement tick, and the hook counts ticks
// by counting its own calls.
//
// Checks go to per-case accumulators, reported through rt at the end of
// the first part (from the GAME_OVER hook in variant simple, whose last
// phase ends the game). U-damage-07 comes last: it ends two more games and
// is reported from the GAME_OVER / GAME_END hooks.
//
// Expected values come from the game data and the documented semantics
// (doc/design/DATAGEN.md HERO LIVES/DAMAGE_MODE, doc/design/GAME-EVENTS.md, TEST-PLAN.md
// 6.5), never from the engine code under test.

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/enemy.h"
#include "rage1/bullet.h"
#include "rage1/map.h"
#include "rage1/btile.h"
#include "rage1/gfx.h"
#include "rage1/dataset.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values (game data)
////////////////////////////////////////////////////////////////////////////////

// common Hero01.gdata: LIVES NUM_LIVES=3
#define NUM_LIVES	3

// variants/advanced/hero.extra: DAMAGE_MODE ENEMY_DAMAGE=2 HEALTH_MAX=5
// IMMUNITY_PERIOD=20
#define ENEMY_DAMAGE	2
#define HEALTH_MAX	5
#define IMMUNITY	20

// game_data/map/Screen01.gdata: hero start, enemy start, harmful block
#define S1_X		24
#define S1_Y		24
#define E_INITX		64
#define E_INITY		120
#define HB_X		160	// rows 4-5, cols 20-21
#define HB_Y		32

// variants/simple/game_data/map/Screen02.gdata: hero start on harmful
// block HS, a second harmful block HC
#define S2_X		160
#define S2_Y		96
#define HC_X		64	// rows 4-5, cols 8-9
#define HC_Y		32

// LIVES_AREA (common Game.gdata: TOP=23 LEFT=1 BOTTOM=23 RIGHT=10), one
// Live btile (1x1, common btiles/Live.gdata) per life: its attribute is
// INK_RED | PAPER_BLACK | BRIGHT and its second pixel row
// "##############.." is 0xFE; the rest of the area is cleared to
// DEFAULT_BG_ATTR (INK_CYAN | PAPER_BLACK) and blank pixels.
#define LIVES_ROW	23
#define LIVES_LEFT	1
#define LIVES_CELLS	10
#define LIVE_ATTR	( 0x02 | 0x00 | 0x40 )
#define LIVE_PIX1	0xFE
#define BG_ATTR		( 0x05 | 0x00 )
// ULA addresses of a row-23 cell: pixel row 1 and attribute
#define PIX1_ADDR( c )	( (uint8_t *) ( 0x4000 + 0x1000 + 0x0100 + ( ( LIVES_ROW & 7 ) << 5 ) + ( c ) ) )
#define ATTR_ADDR( c )	( (uint8_t *) ( 0x5800 + LIVES_ROW * 32 + ( c ) ) )

// a phase that waits for a hit fails after this many ticks
#define TIMEOUT		( IMMUNITY + 10 )

////////////////////////////////////////////////////////////////////////////////
// keys (test.jds presses them) and per-case accounting
////////////////////////////////////////////////////////////////////////////////

#define K_FIRE		16	// SPACE

uint8_t dmg_keys;

// U-damage-08 (test.jds reads them; in both variants, so that the script's
// symbols resolve)
uint8_t dmg08_draws, dmg08_fails, dmg08_first;

enum { C01, C02, C03, C04, C05, C06, C07, C08, NCASES };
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

////////////////////////////////////////////////////////////////////////////////
// helpers
////////////////////////////////////////////////////////////////////////////////

#define LIVES		( game_state.hero.health.num_lives )
#define HEALTH		( game_state.hero.health.health_amount )
#define HXI		( game_state.hero.position.x.part.integer )
#define HYI		( game_state.hero.position.y.part.integer )
#define ENEMY		( game_state.current_screen_ptr->enemy_data.enemies[ 0 ] )
#define EXI		( ENEMY.position.x.part.integer )
#define EYI		( ENEMY.position.y.part.integer )

static void place_hero( uint8_t x, uint8_t y ) {
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

// the enemy keeps its size (xmax, ymax move with it); its next move
// redraws it
static void place_enemy( uint8_t x, uint8_t y ) {
    ENEMY.position.xmax += x - EXI;
    ENEMY.position.ymax += y - EYI;
    EXI = x;
    EYI = y;
}

#ifdef TEST_VARIANT_simple
static uint8_t any_bullet_active( void ) {
    uint8_t i;
    for ( i = 0; i < BULLET_MAX_BULLETS; i++ )
        if ( IS_BULLET_ACTIVE( game_state.bullet.bullets[ i ] ) )
            return 1;
    return 0;
}

// the LIVES_AREA shows n lives: n Live btiles from the left, then blank
// cells (got: the number of leading Live cells, plus 100 if a cell after
// them is not blank; want: n)
static void check_lives_display( uint8_t c, uint8_t n, uint8_t check_no ) {
    uint8_t i, shown;
    for ( shown = 0; shown < LIVES_CELLS; shown++ )
        if ( *ATTR_ADDR( LIVES_LEFT + shown ) != LIVE_ATTR || *PIX1_ADDR( LIVES_LEFT + shown ) != LIVE_PIX1 )
            break;
    for ( i = shown; i < LIVES_CELLS; i++ )
        if ( *ATTR_ADDR( LIVES_LEFT + i ) != BG_ATTR || *PIX1_ADDR( LIVES_LEFT + i ) != 0 ) {
            shown += 100;
            break;
        }
    chk16( c, shown, n, check_no );
}

////////////////////////////////////////////////////////////////////////////////
// U-damage-08 (#266): the LIVES_AREA display draws only the lives btiles
// that start inside the area; the last one may be clipped at its right edge
////////////////////////////////////////////////////////////////////////////////

#ifdef BUILD_FEATURE_ANIMATED_BTILES
#error "U-damage-08 builds its 3-column btile with the non-animated struct btile_s"
#endif

// a 3-column btile made of the Live btile's cell three times: 3 whole
// ones fit in the 10 cells, a 4th is clipped to its first column
#define WIDE_COLS	3
#define WIDE_DRAWS	4
static uint8_t *wide_tiles[ WIDE_COLS ];
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
static uint8_t wide_attrs[ WIDE_COLS ];
#endif

// one display of l lives: test.jds counts the btile_draw() calls between
// rt_mark( 0x40 ) and rt_mark( 0x41 ) against dmg08_draws, then the
// screen must show want_shown Live cells
static void lives_window( uint8_t l, uint8_t want_draws, uint8_t want_shown, uint8_t check_no ) {
    LIVES = l;
    dmg08_draws = want_draws;
    rt_mark( 0x40 );
    hero_update_lives_display();
    rt_mark( 0x41 );
    gfx_update();
    check_lives_display( C08, want_shown, check_no );
}

// test.jds reports the case at rt_mark( 0x42 ), with the display checks
// failed here (dmg08_fails, the first one in dmg08_first)
static void case_08( void ) {
    struct btile_s *b = &home_assets->all_btiles[ HERO_LIVES_BTILE_NUM ];
    // the fields changed below (the old SDCC of the pinned container
    // cannot initialize a struct from another)
    uint8_t cols = b->num_cols;
    uint8_t **tiles = b->tiles;
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
    uint8_t *attrs = b->attrs;
#endif
    uint8_t i;

    // the 1x1 Live btile: fewer lives than cells, as many, and the most
    lives_window( NUM_LIVES, NUM_LIVES, NUM_LIVES, 1 );
    lives_window( LIVES_CELLS, LIVES_CELLS, LIVES_CELLS, 2 );
    lives_window( 255, LIVES_CELLS, LIVES_CELLS, 3 );

    // the 3-column btile
    for ( i = 0; i < WIDE_COLS; i++ ) {
        wide_tiles[ i ] = tiles[ 0 ];
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
        wide_attrs[ i ] = attrs[ 0 ];
#endif
    }
    b->num_cols = WIDE_COLS;
    b->tiles = wide_tiles;
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
    b->attrs = wide_attrs;
#endif
    lives_window( NUM_LIVES, NUM_LIVES, NUM_LIVES * WIDE_COLS, 4 );
    lives_window( 255, WIDE_DRAWS, LIVES_CELLS, 5 );

    // back to the game's btile and lives
    b->num_cols = cols;
    b->tiles = tiles;
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
    b->attrs = attrs;
#endif
    LIVES = NUM_LIVES;
    hero_update_lives_display();
    gfx_update();

    dmg08_fails = acc[ C08 ].fails;
    dmg08_first = acc[ C08 ].check;
    rt_mark( 0x42 );
}
#endif

////////////////////////////////////////////////////////////////////////////////
// per-iteration observation
////////////////////////////////////////////////////////////////////////////////

static uint16_t tick;			// hook calls (= movement ticks)
static uint8_t prev_lives, prev_health;
static uint8_t ev;			// game events of this iteration
static uint8_t lives_changed, health_changed;
static uint8_t display_calls;		// HEALTH_DISPLAY_FUNCTION calls
static uint8_t prev_display_calls;

#ifdef TEST_VARIANT_advanced
void dmg_health_display( void ) {
    display_calls++;
}
#endif

static void snapshot( void ) {
    prev_lives = LIVES;
    prev_health = HEALTH;
    prev_display_calls = display_calls;
}

////////////////////////////////////////////////////////////////////////////////
// U-damage-05 (rt): hero_handle_hit health arithmetic at the boundaries
////////////////////////////////////////////////////////////////////////////////

#ifdef TEST_VARIANT_advanced
// one hit from health h with l lives; checks: health and lives after it,
// the event raised, the game-over flag and the display call
static uint8_t hit_check_no;
static void hit_from( uint8_t h, uint8_t l, uint8_t want_h, uint8_t want_l, uint8_t want_ev, uint8_t want_over ) {
    uint8_t calls;

    HEALTH = h;
    LIVES = l;
    RESET_ALL_GAME_EVENTS();
    RESET_GAME_FLAG( F_GAME_OVER );
    calls = display_calls;
    hero_handle_hit();
    if ( ! want_over )
        rt_check_eq16( HEALTH, want_h, hit_check_no );
    rt_check_eq16( LIVES, want_l, hit_check_no + 1 );
    rt_check_eq16( game_state.game_events & ( E_HERO_WAS_HIT | E_HERO_DIED ), want_ev, hit_check_no + 2 );
    rt_check_eq16( GET_GAME_FLAG( F_GAME_OVER ) ? 1 : 0, want_over, hit_check_no + 3 );
    // the health display is updated after every hit the hero survives
    if ( ! want_over )
        rt_check_eq16( display_calls - calls, 1, hit_check_no + 4 );
    hit_check_no += 5;
}

static void case_05( void ) {
    rt_case_begin( "U-damage-05" );
    hit_check_no = 1;
    // full health: HEALTH_MAX - ENEMY_DAMAGE, still alive
    hit_from( HEALTH_MAX, 3, HEALTH_MAX - ENEMY_DAMAGE, 3, E_HERO_WAS_HIT, 0 );
    // the largest health the field holds (255): no signed or 8-bit wrap
    // (the cast: SDCC warns "overflow in implicit constant conversion"
    // on the uncast constant 253)
    hit_from( 0xFF, 3, (uint8_t) ( 0xFF - ENEMY_DAMAGE ), 3, E_HERO_WAS_HIT, 0 );
    // one above the damage: 1 left, alive
    hit_from( ENEMY_DAMAGE + 1, 3, 1, 3, E_HERO_WAS_HIT, 0 );
    // equal to the damage: health 0 is death; a life is lost and health
    // starts again at HEALTH_MAX
    hit_from( ENEMY_DAMAGE, 3, HEALTH_MAX, 2, E_HERO_DIED, 0 );
    // below the damage (health would be negative): death
    hit_from( 1, 3, HEALTH_MAX, 2, E_HERO_DIED, 0 );
    // death with the last life: game over
    hit_from( 1, 1, 0, 0, E_HERO_DIED, 1 );
    rt_case_end();
    RESET_ALL_GAME_EVENTS();
    rt_reset_game();
}
#endif

////////////////////////////////////////////////////////////////////////////////
// phases
////////////////////////////////////////////////////////////////////////////////

enum {
    ST_START, ST_06_HIT, ST_06_NEXT,
#ifdef TEST_VARIANT_simple
    ST_02A_HIT, ST_02B_WARP, ST_02B_HITS, ST_01_FIRE, ST_01_AIM, ST_01_HIT, ST_01_SHOW, ST_01_OVER,
#endif
#ifdef TEST_VARIANT_advanced
    ST_03, ST_04_AIM, ST_04_WAIT,
#endif
    ST_07A_GO, ST_07A_HIT, ST_07B_GO, ST_07B_HIT,
    ST_DONE
};
static void report_and_finish( void );

static uint8_t state, wait;
static uint16_t gtick;			// hook calls in this game
static uint16_t t_hit;
static uint8_t hits, ran_once;

// U-damage-06 (#256, D-103): with 1 life, a HARMFUL-tile hit and an enemy
// hit in the same tick. The tile hit (hero actions) ends the game; the
// enemy hit (collisions, later in the same iteration) must not take a
// life again: lives would wrap from 0 to 255 and the "lives left" branch
// would put the hero and the enemy back at their start. Both variants; in
// advanced the health is below ENEMY_DAMAGE, so each hit is a death.
static void start_06( void ) {
    LIVES = 1;
#ifdef TEST_VARIANT_advanced
    HEALTH = ENEMY_DAMAGE - 1;
#endif
    place_hero( HB_X, HB_Y );
    place_enemy( HB_X, HB_Y );
    wait = 0;
    state = ST_06_HIT;
}

static void phase_06( void ) {
    if ( ! ( lives_changed || GET_GAME_FLAG( F_GAME_OVER ) ) ) {
        if ( ++wait > TIMEOUT ) {
            chk( C06, 0, 1 );	// no hit at all
            rt_reset_game();
            state = ST_06_NEXT;
        }
        return;
    }
    chk16( C06, LIVES, 0, 2 );
    chk( C06, GET_GAME_FLAG( F_GAME_OVER ), 3 );
    // E_HERO_DIED, never E_HERO_WAS_HIT (an event bit cannot count the
    // hits: the checks below catch the second one by what it does)
    chk16( C06, ev, E_HERO_DIED, 4 );
    // hero still on the block, enemy still on its row next to it
    chk16( C06, HXI, HB_X, 5 );
    chk16( C06, HYI, HB_Y, 6 );
    chk16( C06, EYI, HB_Y, 7 );
    // back to the initial state; the next case starts in the next
    // iteration, after this one has redrawn the screen and reset the enemy
    rt_reset_game();
    state = ST_06_NEXT;
}

#ifdef TEST_VARIANT_simple
static uint8_t bullet_before_hit, hit_no, over_tick_seen;

// U-damage-02, part a: with 1 life, standing on several HARMFUL cells ends
// the game with lives at 0, never 255 (D-05)
static void start_02a( void ) {
    LIVES = 1;
    place_hero( HB_X, HB_Y );
    wait = 0;
    state = ST_02A_HIT;
}

static void phase_02a( void ) {
    if ( ! ( lives_changed || GET_GAME_FLAG( F_GAME_OVER ) ) ) {
        if ( ++wait > TIMEOUT ) {
            chk( C02, 0, 1 );	// no hit at all
            rt_reset_game();
            state = ST_02B_WARP;
            SET_USER_FLAG( 0x01 );
        }
        return;
    }
    chk16( C02, LIVES, 0, 2 );
    chk( C02, GET_GAME_FLAG( F_GAME_OVER ), 3 );
    chk( C02, GET_GAME_EVENT( E_HERO_DIED ), 4 );
    // back to the initial state, then go to Screen02 (flow rule)
    rt_reset_game();
    SET_USER_FLAG( 0x01 );
    wait = 0;
    state = ST_02B_WARP;
}

// U-damage-02, part b: with more lives and a start position that is also
// harmful, one life is lost per hit event (D-05)
static void phase_02b( void ) {
    if ( state == ST_02B_WARP ) {
        if ( game_state.current_screen == MAP_INITIAL_SCREEN ) {
            if ( ++wait > TIMEOUT ) {
                chk( C02, 0, 5 );	// no warp
                state = ST_01_FIRE;
            }
            return;
        }
        chk16( C02, LIVES, NUM_LIVES, 6 );
        place_hero( HC_X, HC_Y );
        hits = 0;
        wait = 0;
        state = ST_02B_HITS;
        return;
    }
    if ( lives_changed ) {
        // one life per hit tick, never a wrap
        chk16( C02, LIVES, prev_lives - 1, 7 );
        chk( C02, GET_GAME_EVENT( E_HERO_DIED ), 8 );
        hits++;
        wait = 0;
        // after a hit with lives left the hero is at the start position
        if ( ! GET_GAME_FLAG( F_GAME_OVER ) ) {
            chk16( C02, HXI, S2_X, 9 );
            chk16( C02, HYI, S2_Y, 10 );
        }
    } else if ( ++wait > TIMEOUT ) {
        chk( C02, 0, 11 );	// the hits stopped before the game ended
        rt_reset_game();
        state = ST_01_FIRE;
        return;
    }
    if ( GET_GAME_FLAG( F_GAME_OVER ) ) {
        chk16( C02, LIVES, 0, 12 );
        // one hit tick per life
        chk16( C02, hits, NUM_LIVES, 13 );
        rt_reset_game();
        state = ST_01_FIRE;
    }
}

// U-damage-01: enemy hits in simple mode, the last one ends the game
static void phase_01( void ) {
    switch ( state ) {
        case ST_01_FIRE:
            // the initial state shows every life
            if ( ! hit_no ) {
                chk16( C01, LIVES, NUM_LIVES, 1 );
                check_lives_display( C01, NUM_LIVES, 2 );
                dmg_keys = K_FIRE;
                hit_no = 1;
                wait = 0;
            }
            if ( ! any_bullet_active() ) {
                if ( ++wait > TIMEOUT ) {
                    chk( C01, 0, 3 );	// no bullet
                    dmg_keys = 0;
                    state = ST_01_AIM;
                }
                return;
            }
            dmg_keys = 0;
            state = ST_01_AIM;
            return;

        case ST_01_AIM:
            // the enemy has left its start position: put the hero on it
            if ( EXI == E_INITX && EYI == E_INITY )
                return;
            bullet_before_hit = any_bullet_active();
            place_hero( EXI, EYI );
            wait = 0;
            state = ST_01_HIT;
            return;

        case ST_01_HIT:
            if ( ! lives_changed ) {
                if ( ++wait > TIMEOUT ) {
                    chk16( C01, hit_no, 0, 4 );	// no hit
                    report_and_finish();
                }
                return;
            }
            // one life lost, E_HERO_DIED raised (never E_HERO_WAS_HIT)
            chk16( C01, LIVES, prev_lives - 1, 5 );
            chk( C01, GET_GAME_EVENT( E_HERO_DIED ), 6 );
            if ( LIVES ) {
                chk( C01, ! GET_GAME_FLAG( F_GAME_OVER ), 7 );
                // hero, enemy and bullets back to their start
                chk16( C01, HXI, S1_X, 8 );
                chk16( C01, HYI, S1_Y, 9 );
                chk16( C01, EXI, E_INITX, 10 );
                chk16( C01, EYI, E_INITY, 11 );
                if ( hit_no == 1 )
                    chk( C01, bullet_before_hit, 12 );
                chk( C01, ! any_bullet_active(), 13 );
                chk16( C01, game_state.bullet.active_bullets, 0, 14 );
                state = ST_01_SHOW;
            } else {
                // the last life: game over, and the loop ends now
                chk( C01, GET_GAME_FLAG( F_GAME_OVER ), 15 );
                chk16( C01, hit_no, NUM_LIVES, 16 );
                over_tick_seen = 1;
                state = ST_01_OVER;
            }
            return;

        case ST_01_SHOW:
            // the LIVES_AREA was redrawn (gfx_update of the hit iteration)
            check_lives_display( C01, LIVES, 17 );
            hit_no++;
            state = ST_01_AIM;
            return;

        case ST_01_OVER:
            // the loop went on after F_GAME_OVER
            chk( C01, 0, 18 );
            report_and_finish();
            return;
    }
}
#endif // TEST_VARIANT_simple

#ifdef TEST_VARIANT_advanced
// U-damage-03: the hero stays on the enemy; each hit costs ENEMY_DAMAGE
// health with E_HERO_WAS_HIT and a display update, the next one comes
// IMMUNITY_PERIOD ticks later; the hit that takes health to 0 or less
// costs a life instead (E_HERO_DIED, health back to HEALTH_MAX)
static void phase_03( void ) {
    uint8_t calls = display_calls - prev_display_calls;

    if ( ! ( health_changed || lives_changed || ev || calls ) ) {
        if ( tick - t_hit > TIMEOUT ) {
            chk( C03, 0, 1 );	// no (further) hit
            wait = 0;
            state = ST_04_AIM;
            return;
        }
        place_hero( EXI, EYI );
        return;
    }
    chk16( C03, calls, 1, 2 );
    if ( hits )
        chk16( C03, tick - t_hit, IMMUNITY, 3 );
    hits++;
    t_hit = tick;
    if ( lives_changed ) {
        chk16( C03, LIVES, prev_lives - 1, 4 );
        chk16( C03, ev, E_HERO_DIED, 5 );
        chk16( C03, HEALTH, HEALTH_MAX, 6 );
        // 5 -> 3 -> 1 -> death
        chk16( C03, hits, 3, 7 );
        wait = 0;
        state = ST_04_AIM;
        return;
    }
    chk16( C03, HEALTH, prev_health - ENEMY_DAMAGE, 8 );
    chk16( C03, ev, E_HERO_WAS_HIT, 9 );
    place_hero( EXI, EYI );
}

// U-damage-04: after an enemy hit the hero stands on harmful cells; no
// damage until the immunity period is over (D-06)
static void phase_04( void ) {
    uint8_t calls = display_calls - prev_display_calls;
    uint8_t any = health_changed || lives_changed || ev || calls;

    if ( state == ST_04_AIM ) {
        if ( ! any ) {
            if ( ++wait > TIMEOUT ) {
                chk( C04, 0, 1 );	// no enemy hit
                report_and_finish();
                return;
            }
            place_hero( EXI, EYI );
            return;
        }
        chk16( C04, ev, E_HERO_WAS_HIT, 2 );
        // immune from now on: onto the harmful block
        t_hit = tick;
        place_hero( HB_X, HB_Y );
        state = ST_04_WAIT;
        return;
    }
    if ( ! any ) {
        if ( tick - t_hit > IMMUNITY + 1 ) {
            chk( C04, 0, 3 );	// never hurt by the harmful cells
            report_and_finish();
        }
        return;
    }
    // the first damage from the harmful cells: not before the immunity
    // period is over, and at its end (the tile check may come before or
    // after the immunity countdown within a tick, so IMMUNITY or IMMUNITY+1
    // ticks after the enemy hit); got: the tick of the damage
    if ( tick - t_hit < IMMUNITY || tick - t_hit > IMMUNITY + 1 )
        chk16( C04, tick - t_hit, IMMUNITY, 4 );
    report_and_finish();
}
#endif // TEST_VARIANT_advanced

// U-damage-07 (#262): with 1 life, a GAME_END and a hit on the HARMFUL
// block in the same tick, in both orders, each in a new game: A, the
// GAME_LOOP rule ends the game before the hit (user flag 0x02); B, the
// event rule ends it after the hit, on its E_HERO_DIED (user flag 0x04;
// rules in game_data/flow/Ends.gdata). The game end wins: the loop ends to
// the GAME_END hook, never the GAME_OVER one, with lives at 0 (never 255)
// and both flags set (the hit and the GAME_END were in the same tick).
static void finish_07( void ) {
    report( C07, "U-damage-07" );
    state = ST_DONE;
    rt_done();
}

static void phase_07( void ) {
    if ( state == ST_07A_GO || state == ST_07B_GO ) {
        // the first iteration of a game draws the screen (F_GAME_START)
        if ( gtick < 3 )
            return;
        LIVES = 1;
#ifdef TEST_VARIANT_advanced
        HEALTH = ENEMY_DAMAGE - 1;
#endif
        place_hero( HB_X, HB_Y );
        SET_USER_FLAG( state == ST_07A_GO ? 0x02 : 0x04 );
        wait = 0;
        state++;	// ST_07x_GO -> ST_07x_HIT
        return;
    }
    // the game went on: no hit, or no GAME_END
    if ( ++wait > TIMEOUT ) {
        chk( C07, 0, state == ST_07A_HIT ? 5 : 15 );
        finish_07();
    }
}

// the loop of an U-damage-07 game has ended (over: from the GAME_OVER hook)
static void end_07( uint8_t over ) {
    uint8_t base;

    if ( state != ST_07A_HIT && state != ST_07B_HIT )
        return;
    base = ( state == ST_07A_HIT ? 0 : 10 );
    chk( C07, ! over, base + 1 );
    chk16( C07, LIVES, 0, base + 2 );
    chk( C07, GET_GAME_FLAG( F_GAME_OVER ), base + 3 );
    chk( C07, GET_GAME_FLAG( F_GAME_END ), base + 4 );
    if ( state == ST_07A_HIT )
        state = ST_07B_GO;
    else
        finish_07();
}

////////////////////////////////////////////////////////////////////////////////
// report and hooks
////////////////////////////////////////////////////////////////////////////////

static void report_and_finish( void ) {
    dmg_keys = 0;
#ifdef TEST_VARIANT_simple
    report( C01, "U-damage-01" );
    report( C02, "U-damage-02" );
#endif
#ifdef TEST_VARIANT_advanced
    report( C03, "U-damage-03" );
    report( C04, "U-damage-04" );
#endif
    report( C06, "U-damage-06" );
    // U-damage-07 starts each order in a new game: end this one (in
    // variant simple it has usually ended already)
    SET_GAME_FLAG( F_GAME_OVER );
    state = ST_07A_GO;
}

void dmg_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    gtick = 0;

    // USER_GAME_INIT runs once per game: only the first game is tested
    if ( ran_once )
        return;
    ran_once = 1;
#ifdef TEST_VARIANT_advanced
    case_05();
#endif
    state = ST_START;
    snapshot();
}

void dmg_user_game_loop( void ) {
    if ( state == ST_DONE )
        return;

    tick++;
    gtick++;
    ev = game_state.game_events & ( E_HERO_WAS_HIT | E_HERO_DIED );
    lives_changed = ( LIVES != prev_lives );
    health_changed = ( HEALTH != prev_health );

#ifdef TEST_VARIANT_simple
    // simple mode never raises E_HERO_WAS_HIT (doc/design/GAME-EVENTS.md)
    chk( state < ST_02A_HIT ? C06 : state < ST_01_FIRE ? C02 : state < ST_07A_GO ? C01 : C07, ! GET_GAME_EVENT( E_HERO_WAS_HIT ), 30 );
#endif

    switch ( state ) {
        case ST_START:
            // the first iteration draws the screen (F_GAME_START)
            if ( tick < 3 )
                break;
#ifdef TEST_VARIANT_simple
            case_08();
#endif
            start_06();
            break;
        case ST_06_HIT:
            phase_06();
            break;
        case ST_06_NEXT:
#ifdef TEST_VARIANT_simple
            start_02a();
#endif
#ifdef TEST_VARIANT_advanced
            t_hit = tick;
            state = ST_03;
            place_hero( EXI, EYI );
#endif
            break;
        case ST_07A_GO:
        case ST_07A_HIT:
        case ST_07B_GO:
        case ST_07B_HIT:
            phase_07();
            break;
#ifdef TEST_VARIANT_simple
        case ST_02A_HIT:
            phase_02a();
            break;
        case ST_02B_WARP:
        case ST_02B_HITS:
            phase_02b();
            break;
        default:
            phase_01();
            break;
#endif
#ifdef TEST_VARIANT_advanced
        case ST_03:
            phase_03();
            break;
        default:
            phase_04();
            break;
#endif
    }

    snapshot();

    // lockstep: the next iteration starts in a new frame
    if ( state != ST_DONE )
        intrinsic_halt();
}

// the game is over: the loop has ended (variant simple, U-damage-01; or
// U-damage-07)
void dmg_game_over( void ) {
    if ( state >= ST_07A_GO ) {
        end_07( 1 );
        return;
    }
#ifdef TEST_VARIANT_simple
    // the game ended right after the iteration of the last hit
    chk( C01, state == ST_01_OVER && over_tick_seen, 19 );
#endif
    report_and_finish();
}

// the game has ended (U-damage-07)
void dmg_game_end( void ) {
    end_07( 0 );
}

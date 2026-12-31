////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "bullet" (doc/testing/TEST-PLAN.md 6.7): scenario cases.
//
// The guest drives the scenario: USER_GAME_LOOP runs a list of steps and
// writes the keys it wants held into bullet_keys, which test.jds presses
// (Q up, A down, O left, P right, SPACE fire). A step puts the hero at a
// position (hero_set_position_x/y, as the warp code does), turns it to a
// direction (a tap of that direction's key), fires, holds fire, waits...
//
// Ticks: the hook ends every iteration with a HALT, so every iteration
// spans a frame boundary and the engine's once-per-frame functions
// (move_bullets(), do_hero_actions(), check_collisions(): RUN_ONLY_ONCE_PER_FRAME)
// should run exactly once in every iteration, whatever the beeper effects
// take. Before #199 the host's z88dk miscompiled the macro (D-54: it
// stored frame - last instead of frame, so a function sometimes skipped a
// frame), so the ticks are read from the engine's own counters: a bullet
// tick from the bullet's delay counter (with DELAY 1 it changes on every
// tick), a fire tick from the reload counter. U-bullet-01-frame checks one
// bullet tick per iteration on its own.
//
// Every iteration is checked against the previous one: every bullet slot
// (position, appearance, disappearance), every shot (against fire input,
// reload and the bullet limit), the enemies and the kill counters. The
// checks go to per-case accumulators (acc[]) reported through rt at the end.
//
// Expected values come from the game data (hero.extra, game_data/, the
// common game) and the documented semantics (doc/design/DATAGEN.md, TEST-PLAN.md),
// never from the engine's bullet code; each is derived where it is defined.

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>
#include <input.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/bullet.h"
#include "rage1/enemy.h"
#include "rage1/dataset.h"
#include "rage1/sprite.h"
#include "rage1/interrupts.h"
#include "rage1/btile.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values
////////////////////////////////////////////////////////////////////////////////

// BULLET line (hero.extra and the variants' copies): DX=3 DY=2 DELAY=1
// MAX_BULLETS=3 RELOAD_DELAY=12; SPRITE=BulletDir, 1x1 cells = 8x8 px (the
// box the engine uses is the cell size, DATAGEN.md: "it _has_ to be a 1x1
// cell sprite").
#define B_DX		3
#define B_DY		2
#define B_W		8
#define B_H		8
#define B_MAX		3
// DELAY and RELOAD_DELAY are documented as "delay between bullet
// positions" and "minimum delay between shots", in frames (one tick each).
// DELAY=0 is valid (common game, every game in games/) and can only mean
// "a new position every tick": a delay of d is d idle ticks between two
// positions, a period of d + 1 ticks. RELOAD_DELAY is read the same way:
// at least r idle ticks between two shots, the next shot r + 1 ticks after
// the previous one at the earliest, and exactly then with AUTOFIRE held
// ("shoots bullets as fast as allowed by the RELOAD_DELAY parameter").
#define B_DELAY		1
#define B_PERIOD	( B_DELAY + 1 )
#define B_RELOAD	12
// quiet iterations between the steps that fire: the reload is long over
#define B_CLEAR		( 2 * ( B_RELOAD + 1 ) )

// SPRITE_FRAME_UP=0 DOWN=1 LEFT=2 RIGHT=3
enum { D_UP, D_DOWN, D_LEFT, D_RIGHT, D_DIAG };
static const uint8_t dir_frame[ 4 ] = { 0, 1, 2, 3 };
// the steps of U-bullet-03-wrap change them (OP_STEP)
static int8_t dir_sx[ 4 ] = { 0, 0, -B_DX, B_DX };
static int8_t dir_sy[ 4 ] = { -B_DY, B_DY, 0, 0 };

// The hero sprite is 2x2 cells (common Hero.gdata): 16x16 px. No document
// gives where a bullet appears; the test expects it out of the middle of
// the hero's side: its box adjacent to the hero's box on the firing side and
// centred on the other axis ((16 - 8) / 2 = 4 px).
#define HERO_W		16
#define HERO_H		16
#define B_OFF_X		( ( HERO_W - B_W ) / 2 )
#define B_OFF_Y		( ( HERO_H - B_H ) / 2 )

// Game area (GAME_AREA in the common Game.gdata, LEFT=0 RIGHT=31 in
// right31, TOP=0 BOTTOM=23 in topbot): a bullet's box must stay inside it,
// from LEFT*8 to (RIGHT+1)*8-1 and from TOP*8 to (BOTTOM+1)*8-1. Computed
// in 16 bits: (31+1)*8 does not fit in a byte.
#define AREA_X0		( (int16_t) GAME_AREA_LEFT * 8 )
#define AREA_X1		( ( (int16_t) GAME_AREA_RIGHT + 1 ) * 8 - 1 )
#define AREA_Y0		( (int16_t) GAME_AREA_TOP * 8 )
#define AREA_Y1		( ( (int16_t) GAME_AREA_BOTTOM + 1 ) * 8 - 1 )

// Wall cells of the arena (game_data/map/Screen01.gdata; EL and ER,
// variants/right31/game_data/patches/map/Edges.gdata): row, col
static const uint8_t walls[][ 2 ] = {
    { 5, 20 }, { 6, 20 },	// WR
    { 5, 5 }, { 6, 5 },		// WL
    { 3, 12 }, { 3, 13 },	// WU
    { 19, 12 }, { 19, 13 },	// WD
    { 20, 0 }, { 18, 31 },	// EL, ER: only in right31
};
#define NUM_WALLS	( sizeof( walls ) / sizeof( walls[ 0 ] ) )

// Enemies (Screen01.gdata): E1 at (200,80), E2 at (200,120); every enemy of
// the game (GAME_NUM_TOTAL_ENEMIES counts the whole map: this one screen)
#define N_ENEMIES	2
static const uint8_t enemy_init[ N_ENEMIES ][ 2 ] = { { 200, 80 }, { 200, 120 } };

////////////////////////////////////////////////////////////////////////////////
// keys (test.jds presses them) and per-case accounting
////////////////////////////////////////////////////////////////////////////////

#define K_UP		1	// Q
#define K_DOWN		2	// A
#define K_LEFT		4	// O
#define K_RIGHT		8	// P
#define K_FIRE		16	// SPACE

uint8_t bullet_keys;

enum { C01, C02, C04, C05, C06, C07, C08, C09, C10, C11, C12,
#ifdef TEST_VARIANT_color
    C13,
#endif
    NCASES };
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

static void acc_checks( uint8_t c ) {
    uint8_t i;
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
}

static void report( uint8_t c, const char *id ) {
    rt_case_begin( id );
    acc_checks( c );
    rt_case_end();
}

// right31 runs the border shots of U-bullet-01 with RIGHT=31: their checks
// are U-bullet-03's (U-bullet-03-topbot's in topbot); the weapon checks
// are U-bullet-05's in weapon_item
#define CM	C01
#ifdef TEST_VARIANT_weapon_item
#define CG	C05
#else
#define CG	C02
#endif

////////////////////////////////////////////////////////////////////////////////
// helpers
////////////////////////////////////////////////////////////////////////////////

#define HXI	( game_state.hero.position.x.part.integer )
#define HYI	( game_state.hero.position.y.part.integer )
#define BS( i )	( game_state.bullet.bullets[ i ] )

static uint8_t *bullet_frame( uint8_t n ) {
    return home_assets->all_sprite_graphics[ BULLET_SPRITE_ID ].frame_data.frames[ n ];
}

static uint16_t xy( uint8_t x, uint8_t y ) {
    return ( (uint16_t) x << 8 ) | y;
}

// two 8 px spans starting at a and c overlap (the bullet box is one cell,
// B_W = B_H = 8). Byte arithmetic only: SDCC miscompiled the 16-bit form
// of this test (the high byte of cx + 7 was never loaded); start() checks
// invalid() on known points.
static uint8_t overlap8( uint8_t a, uint8_t c ) {
    if ( a >= c )
        return ( (uint8_t) ( a - c ) < 8 ) ? 1 : 0;
    return ( (uint8_t) ( c - a ) < 8 ) ? 1 : 0;
}

// why a bullet box at (x, y) cannot be shown: outside the game area, over a
// wall cell, or 0 if it can
enum { R_OK, R_BORDER, R_WALL, R_KILL, R_NONE };
static uint8_t invalid( int16_t x, int16_t y ) {
    uint8_t i;
    if ( x < AREA_X0 || x > AREA_X1 - ( B_W - 1 ) || y < AREA_Y0 || y > AREA_Y1 - ( B_H - 1 ) )
        return R_BORDER;
    // inside the game area: x and y fit in a byte
    for ( i = 0; i < NUM_WALLS; i++ )
        if ( overlap8( (uint8_t) x, walls[ i ][ 1 ] << 3 ) && overlap8( (uint8_t) y, walls[ i ][ 0 ] << 3 ) )
            return R_WALL;
    return R_OK;
}

static struct enemy_info_s *enemy[ N_ENEMIES ];

static uint8_t enemy_active( uint8_t n ) {
    return IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ enemy[ n ]->state_index ].asset_state ) ? 1 : 0;
}

////////////////////////////////////////////////////////////////////////////////
// per-iteration state and oracles
////////////////////////////////////////////////////////////////////////////////

// tags: what a shot is for, checked when its bullet disappears
enum { T_NONE, T_BORDER, T_WALL, T_KILL1, T_KILL2, T_MAX, T_NOGUN, T_GUN, T_BLANK, T_EDGE, T_WRAP, T_START };

static struct slot_s {
    uint8_t active, x, y;
    uint8_t tracked;		// direction known: motion checked
    int8_t sx, sy;		// expected step
    uint8_t ticks;		// ticks since the shot
    uint8_t dc;			// delay counter at the previous iteration
    uint8_t tag;
    uint8_t acc;		// accumulator of its motion checks
} slot[ B_MAX ];

static uint8_t facing = D_DOWN;		// direction of the last tap
static uint8_t cur_tag;			// tag of the next shot
static uint8_t prev_active_cnt, prev_hx, prev_hy;
static uint8_t prev_reload;		// reload counter at the previous iteration
static uint8_t released;		// fire released after the reload delay
static uint8_t late;			// iterations a due shot is late
static uint8_t prev_enemy_active[ N_ENEMIES ];
static uint8_t kills;			// enemy deactivations seen
static uint8_t hit_events;

// set by observe() for the step machine
static uint8_t fire, shot, shot_slot, vanished, killed_now, killed_which, hero_moved;
static uint8_t gun;
#if defined( TEST_VARIANT_right31 ) || defined( TEST_VARIANT_topbot )
static uint8_t shot_events;	// E_BULLET_WAS_SHOT seen since the fire step began
#endif

// U-bullet-04-diag: the bullets fired while moving diagonally (diag_h: the
// horizontal part of the diagonal, D_LEFT or D_RIGHT) and their first moves
static uint8_t diag_h, diag_slot = 0xFF, diag_x0, diag_y0, diag_shots, diag_moves;

// an enemy removed from the screen: SP1 moves its sprite below the game
// area; JSP parks it ("flag sprite as inactive", jsp.h), not composited
// any more, its position unchanged
static uint8_t sprite_removed( gfx_sprite_t *s ) {
#ifdef BUILD_FEATURE_SPRITE_ENGINE_JSP
    return s->flags.active ? 0 : 1;
#else
    return gfx_sprite_get_row( s ) > GAME_AREA_BOTTOM ? 1 : 0;
#endif
}

static void observe_enemies( void ) {
    uint8_t n, a;

    killed_now = 0;
    for ( n = 0; n < N_ENEMIES; n++ ) {
        a = enemy_active( n );
        if ( prev_enemy_active[ n ] && ! a ) {
            killed_now++;
            killed_which = n;
            kills++;
            // removed from the screen
            chk( C06, sprite_removed( enemy[ n ]->sprite ), 1 );
        }
        // an inactive enemy never comes back
        chk( C06, a <= prev_enemy_active[ n ], 2 );
        prev_enemy_active[ n ] = a;
    }
    // one enemy at a time (no shot here can reach two)
    chk( C06, killed_now <= 1, 3 );
    // counters, event and flag follow the kills seen
    chk16( C06, game_state.enemies_killed, kills, 4 );
    chk16( C06, game_state.enemies_alive, N_ENEMIES - kills, 5 );
    chk16( C06, GET_GAME_EVENT( E_ENEMY_WAS_HIT ) ? 1 : 0, killed_now ? 1 : 0, 6 );
    chk16( C06, GET_GAME_FLAG( F_GAME_ALL_ENEMIES_KILLED ) ? 1 : 0, kills == N_ENEMIES ? 1 : 0, 7 );
    if ( killed_now )
        hit_events++;
}

// a bullet disappeared in this iteration
static void slot_vanished( struct slot_s *s ) {
    uint8_t reason;

    s->ticks++;
    if ( ! s->tracked )
        return;
    // because its next position cannot be shown (on a move tick), or
    // because it hit an enemy
    reason = invalid( (int16_t) s->x + s->sx, (int16_t) s->y + s->sy );
    if ( reason != R_OK && s->ticks % B_PERIOD )
        reason = R_OK;
    if ( killed_now )
        reason = R_KILL;
    if ( reason == R_OK )
        reason = R_NONE;
    chk16( s->acc, reason == R_NONE ? xy( s->x, s->y ) : 0, 0, 31 );
    switch ( s->tag ) {
        case T_BORDER:
        case T_EDGE:
        case T_WRAP:
            chk16( s->acc, reason, R_BORDER, 32 );
            break;
        case T_WALL:
        case T_BLANK:
            chk16( s->acc, reason, R_WALL, 33 );
            break;
        case T_KILL1:
        case T_KILL2:
            chk16( C06, reason, R_KILL, 10 );
            chk16( C06, killed_which, s->tag - T_KILL1, 11 );
            break;
        default:
            break;
    }
}

// a bullet active before and now
static void slot_moved( struct slot_s *s, uint8_t i ) {
    int16_t nx, ny;
    uint8_t bx, by, tick;

    bx = BS( i ).position.x.part.integer;
    by = BS( i ).position.y.part.integer;
    // a bullet tick in this iteration: with DELAY 1 the delay counter
    // changes on every tick (1, 0, 1 with a move...), and a move is a tick
    tick = ( BS( i ).delay_counter != s->dc ) || bx != s->x || by != s->y;
    // U-bullet-04-diag: the first move is DX horizontally, none vertically
    // (got/want: dx << 8 | dy)
    if ( i == diag_slot && ( bx != s->x || by != s->y ) ) {
        diag_slot = 0xFF;
        diag_moves++;
        chk16( C11, xy( bx - diag_x0, by - diag_y0 ), xy( (uint8_t) dir_sx[ diag_h ], 0 ), 3 );
    }
    if ( ! s->tracked )
        return;
    // U-bullet-01-frame: one tick per iteration, as every iteration spans
    // one frame boundary and the bullets move once per frame (D-54)
    chk( C07, tick, 1 );
    if ( ! tick )
        return;
    s->ticks++;
    if ( s->ticks % B_PERIOD ) {
        // no move between two positions
        chk16( s->acc, xy( bx, by ), xy( s->x, s->y ), 20 );
        return;
    }
    nx = (int16_t) s->x + s->sx;
    ny = (int16_t) s->y + s->sy;
    // a bullet whose next position cannot be shown must have disappeared
    // (got: where it is, want 0: gone)
    if ( invalid( nx, ny ) )
        chk16( s->acc, xy( bx, by ), 0, 21 );
    else
        chk16( s->acc, xy( bx, by ), xy( (uint8_t) nx, (uint8_t) ny ), 22 );
}

// a bullet appeared in this iteration: the hero has not moved since the
// previous iteration (no direction key held while firing)
static void slot_spawned( struct slot_s *s, uint8_t i ) {
    uint8_t ex, ey;

    s->ticks = 0;
    s->tag = cur_tag;
    // U-bullet-01-blank: a shot point-blank into a wall; U-bullet-03-edge,
    // U-bullet-03-wrap
    s->acc = ( cur_tag == T_BLANK ) ? C08 : ( cur_tag == T_EDGE ) ? C09 : ( cur_tag == T_WRAP ) ? C10 : CM;
    s->tracked = ( facing != D_DIAG );
    if ( facing == D_DIAG ) {
        // U-bullet-04-diag: fired while moving diagonally, a left or right
        // shot (intended, #173): it starts where that shot starts, with its
        // frame
        diag_slot = i;
        diag_x0 = BS( i ).position.x.part.integer;
        diag_y0 = BS( i ).position.y.part.integer;
        diag_shots++;
        ex = ( diag_h == D_LEFT ) ? HXI - B_W : HXI + HERO_W;
        chk16( C11, xy( diag_x0, diag_y0 ), xy( ex, HYI + B_OFF_Y ), 1 );
        chk( C11, BS( i ).frame == bullet_frame( dir_frame[ diag_h ] ), 2 );
        return;
    }
    s->sx = dir_sx[ facing ];
    s->sy = dir_sy[ facing ];
    switch ( facing ) {
        case D_UP:	ex = HXI + B_OFF_X; ey = HYI - B_H; break;
        case D_DOWN:	ex = HXI + B_OFF_X; ey = HYI + HERO_H; break;
        case D_LEFT:	ex = HXI - B_W; ey = HYI + B_OFF_Y; break;
        default:	ex = HXI + HERO_W; ey = HYI + B_OFF_Y; break;
    }
    chk16( s->acc, xy( BS( i ).position.x.part.integer, BS( i ).position.y.part.integer ), xy( ex, ey ), 10 );
    chk( s->acc, ! hero_moved, 11 );
    // U-bullet-04: the frame of the firing direction
    chk( C04, BS( i ).frame == bullet_frame( dir_frame[ facing ] ), 1 + facing );
}

static void observe( void ) {
    uint8_t i, a, cnt, cond, r;
    struct slot_s *s;

    fire = ( game_state.controller.state & IN_STICK_FIRE ) ? 1 : 0;
    hero_moved = ( HXI != prev_hx ) || ( HYI != prev_hy );
#ifdef TEST_VARIANT_weapon_item
    gun = ( game_state.inventory.owned_items & INVENTORY_ITEM_KNIFE ) ? 1 : 0;
#else
    gun = 1;
#endif

    observe_enemies();
#if defined( TEST_VARIANT_right31 ) || defined( TEST_VARIANT_topbot )
    if ( GET_GAME_EVENT( E_BULLET_WAS_SHOT ) )
        shot_events++;
#endif

    // bullets
    shot = 0;
    vanished = 0;
    cnt = 0;
    for ( i = 0; i < B_MAX; i++ ) {
        s = &slot[ i ];
        a = IS_BULLET_ACTIVE( BS( i ) ) ? 1 : 0;
        cnt += a;
        if ( a && ! s->active ) {
            shot++;
            shot_slot = i;
            slot_spawned( s, i );
        } else if ( a && s->active )
            slot_moved( s, i );
        else if ( ! a && s->active ) {
            vanished++;
            slot_vanished( s );
        }
        s->active = a;
        s->dc = BS( i ).delay_counter;
        s->x = BS( i ).position.x.part.integer;
        s->y = BS( i ).position.y.part.integer;
    }
    // active_bullets counts the active bullets, never more than MAX_BULLETS
    chk16( CM, game_state.bullet.active_bullets, cnt, 40 );
    chk( C02, cnt <= B_MAX, 1 );

    // shots (U-bullet-02). The reload counter shows the fire ticks: after a
    // shot it holds RELOAD_DELAY and counts down by one per tick (or waits,
    // never faster); a shot only when it has reached 0 (RELOAD_DELAY idle
    // ticks since the previous shot), with fire held (AUTOFIRE) or pressed
    // again after a release once the reload is over (edge-triggered), with
    // the weapon (U-bullet-05) and a free slot; never two at once
    r = game_state.bullet.reloading;
    chk( C02, shot <= 1, 2 );
    if ( shot ) {
        chk16( C02, prev_reload, 0, 3 );
        chk16( C02, r, B_RELOAD, 4 );
#ifdef TEST_VARIANT_autofire
        chk( C02, fire, 5 );
#else
        chk( C02, fire && released, 5 );
#endif
        chk( CG, gun, 6 );
        chk( C02, prev_active_cnt < B_MAX || vanished, 7 );
        released = 0;
        late = 0;
    } else {
        chk( C02, r == prev_reload || r + 1 == prev_reload, 8 );
        // U-bullet-01-frame (one fire tick per iteration): while it can
        // count down (a reload pending, the gun armed, a free slot) the reload counter
        // goes down by exactly one in every iteration
        if ( prev_reload && gun && prev_active_cnt < B_MAX )
            chk( C07, r + 1 == prev_reload, 2 );
        // ...and always when allowed: in this iteration, or in the next one
        // when the fire tick of this one is lost to D-54 (U-bullet-02);
        // never late at all (U-bullet-01-frame)
#ifdef TEST_VARIANT_autofire
        cond = fire;
#else
        cond = fire && released;
#endif
        if ( cond && gun && prev_reload == 0 && prev_active_cnt < B_MAX && ! vanished ) {
            chk( C07, 0, 3 );
            if ( ++late > 1 )
                chk16( C02, late, 1, 9 );
        } else
            late = 0;
    }
    if ( ! fire && r == 0 )
        released = 1;
    prev_reload = r;
    prev_active_cnt = cnt;
    prev_hx = HXI;
    prev_hy = HYI;
}

#ifdef TEST_VARIANT_color
// U-bullet-07 (#510): the cells under the hero and under a bullet have the
// ink of their COLOR (hero.extra: INK_WHITE, INK_BLACK) and keep the paper of
// the background (DEFAULT_BG_ATTR INK_CYAN | PAPER_BLACK, common Game.gdata)
#define HERO_ATTR	0x07
#define BULLET_ATTR	0x00	// 0: JSP took it as no colour (#511)
// the hero stands on whole cells: 2x2 of them
#define COLOR_HX	64
#define COLOR_HY	104
// where the shot starts: the bullet is not drawn there, only from its first
// move on
#define COLOR_BX0	( COLOR_HX + HERO_W )
static uint8_t hero_still, hero_looks, bullet_looks;

static uint8_t attr_at( uint8_t r, uint8_t c ) {
    return *(uint8_t *) ( 0x5800 + (uint16_t) r * 32 + c );
}

// before observe(): slot[] has the previous iteration's bullets. Only what
// has not moved since then is looked at, so that it is on the screen
static void observe_colors( void ) {
    uint8_t i;

    hero_still = ( HXI == COLOR_HX && HYI == COLOR_HY ) ? hero_still + 1 : 0;
    if ( hero_still == 4 ) {
        hero_still = 3;
        if ( hero_looks < 255 )
            hero_looks++;
        for ( i = 0; i < 4; i++ )
            chk16( C13, attr_at( COLOR_HY / 8 + ( i >> 1 ), COLOR_HX / 8 + ( i & 1 ) ), HERO_ATTR, 1 + i );
    }
    for ( i = 0; i < B_MAX; i++ )
        if ( slot[ i ].active && IS_BULLET_ACTIVE( BS( i ) ) && slot[ i ].x != COLOR_BX0 &&
            BS( i ).position.x.part.integer == slot[ i ].x && BS( i ).position.y.part.integer == slot[ i ].y ) {
            if ( bullet_looks < 255 )
                bullet_looks++;
            chk16( C13, attr_at( slot[ i ].y >> 3, slot[ i ].x >> 3 ), BULLET_ATTR, 5 );
        }
}
#endif

#ifdef TEST_VARIANT_color
// U-bullet-08 (#528): a bullet with both F_BULLET_MOVE_OFFSCREEN and
// F_BULLET_NEEDS_REDRAW (a game that moves the bullets more than once per
// redraw) is removed, and not drawn again. Run once no bullet flies
static void case_bullet_08( void ) {
    rt_case_begin( "U-bullet-08" );
    BS( 0 ).frame = bullet_frame( 0 );
    BS( 0 ).position.x.part.integer = 120;
    BS( 0 ).position.y.part.integer = 96;
    BS( 0 ).flags = F_BULLET_ACTIVE | F_BULLET_NEEDS_REDRAW;
    game_state.bullet.active_bullets = 1;
    bullet_redraw_all();
    rt_check( ! sprite_removed( BS( 0 ).sprite ), 1 );	// it is drawn
    BS( 0 ).flags = F_BULLET_ACTIVE | F_BULLET_NEEDS_REDRAW | F_BULLET_MOVE_OFFSCREEN;
    bullet_redraw_all();
    rt_check( sprite_removed( BS( 0 ).sprite ), 2 );
    rt_check( ! IS_BULLET_ACTIVE( BS( 0 ) ), 3 );
    rt_check_eq16( game_state.bullet.active_bullets, 0, 4 );
    rt_case_end();
}
#endif

////////////////////////////////////////////////////////////////////////////////
// steps
////////////////////////////////////////////////////////////////////////////////

enum {
    OP_END,
    OP_POS,	// a, b: put the hero at (a, b)
    OP_FACE,	// a: tap this direction key (the hero turns to it)
    OP_FIRE,	// a: press fire once, tag of the shot (or of the press)
    OP_HOLD,	// a: hold fire this many iterations after it is seen
    OP_QUICK,	// a shot, then a second press as fast as possible
    OP_IDLE,	// no bullet left, then B_CLEAR quiet iterations
    OP_WAIT,	// a: this many iterations
    OP_WALK,	// a: hold this direction key until the Knife is grabbed
    OP_PUSH,	// a: hold this direction key until the hero stops
    OP_DIAG,	// a: fire while moving in this diagonal (two direction keys)
    OP_STEP,	// a, b: bullets move a px horizontally, b px vertically
    OP_PLANT,	// a, b: an obstacle at row a (past the map), column b
    OP_UNPLANT,	// no bullet left, then the planted cell back as it was
};

struct step_s {
    uint8_t op, a, b;
};

// Hero positions: (x, y) of its top left corner; the bullet starts at
// (x+16, y+4) right, (x-8, y+4) left, (x+4, y-8) up, (x+4, y+16) down.
// Border shots (game area x 8..XR, y 8..168 for the bullet box, XR = 232,
// or x 0..248 in right31): two end exactly on the limit, two have their next
// position 1 px past it (2 px for left in right31).
//   right: from x = XR - 15 (5 moves of 3 end at XR)
//   left:  from x = 22 (moves of 3: 19 16 13 10, next 7 is 1 px past 8;
//          in right31 ... 4 1, next -2)
//   up:    from y = 22 (moves of 2: ... 10 8, exactly on the limit)
//   down:  from y = 155 (moves of 2: ... 165 167, next 169 is 1 px past 168)
// Wall shots: the gap between the bullet and the wall is 1 more than a
// multiple of the step, so the last position shown is 1 px from the wall
// whether a bullet may touch the wall or not:
//   right: bullet x 121 -> wall WR at 160: gap 31, last x 151
//   left:  bullet x 79 -> wall WL ends at 47: gap 31, last x 49
//   up:    bullet y 53 -> wall WU ends at 31: gap 21, last y 33
//   down:  bullet y 123 -> wall WD at 152: gap 21, last y 143
#define XR_HERO	( (uint8_t) ( AREA_X1 + 1 - B_W - 5 * B_DX - HERO_W ) )
#define X_RB	255	// OP_POS x: XR_HERO (no 16 px hero fits at x 255; x 0 is a position)

static const struct step_s steps[] = {
#if defined( TEST_VARIANT_always ) || defined( TEST_VARIANT_right31 )
    // U-bullet-01 (U-bullet-03 in right31): border shots
    { OP_POS, X_RB, 24 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, X_RB, 24 }, { OP_FIRE, T_BORDER, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 30, 24 }, { OP_FACE, K_LEFT, 0 }, { OP_POS, 30, 24 }, { OP_FIRE, T_BORDER, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 180, 30 }, { OP_FACE, K_UP, 0 }, { OP_POS, 180, 30 }, { OP_FIRE, T_BORDER, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 180, 139 }, { OP_FACE, K_DOWN, 0 }, { OP_POS, 180, 139 }, { OP_FIRE, T_BORDER, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_right31
    // U-bullet-03-edge: shots that end flush with the screen edge, a wall at
    // the far end of their row (D-105): right from x = XR - 15 on row 20
    // (5 moves of 3 end at 248, wall EL in column 0), left from x = 24 on
    // row 18 (moves of 3: ... 3 0, wall ER in column 31)
    { OP_POS, X_RB, 156 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, X_RB, 156 }, { OP_FIRE, T_EDGE, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 32, 140 }, { OP_FACE, K_LEFT, 0 }, { OP_POS, 32, 140 }, { OP_FIRE, T_EDGE, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-03-start (D-110): shots from the hero at the right limit
    // (x 240, the bullet would start at x 256) and at the left one (x 0,
    // the bullet at x -8): no bullet, the shot still fired
    { OP_POS, 240, 24 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 240, 24 }, { OP_FIRE, T_START, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 0, 24 }, { OP_FACE, K_LEFT, 0 }, { OP_POS, 0, 24 }, { OP_FIRE, T_START, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-03-wrap (#255): steps larger than the bullet, DX 10 and DY
    // 100 (game_state.bullet.movement, as a BULLET line with those values
    // sets it). Each shot's last position is close enough to the screen
    // edge (or, vertically, to the area border) for the next one to wrap
    // around in a byte back into the game area: right from x 218 (228 238
    // 248, next 258 = 2), left from x 30 (20 10 0, next -10 = 246), up from
    // y 110 (10, next -90 = 166), down from y 66 (166, next 266 = 10). Each
    // must vanish at the border, never reappear at the other side.
    { OP_STEP, 10, 100 },
    { OP_POS, 202, 24 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 202, 24 }, { OP_FIRE, T_WRAP, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 38, 24 }, { OP_FACE, K_LEFT, 0 }, { OP_POS, 38, 24 }, { OP_FIRE, T_WRAP, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 60, 118 }, { OP_FACE, K_UP, 0 }, { OP_POS, 60, 118 }, { OP_FIRE, T_WRAP, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 60, 50 }, { OP_FACE, K_DOWN, 0 }, { OP_POS, 60, 50 }, { OP_FIRE, T_WRAP, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_topbot
    // U-bullet-03-topbot (D-108): shots that end flush with the top and the
    // bottom screen edge, with an obstacle in the row past the tile type map
    // that the cell above or below would be: up from y 8 (moves of 2: ... 2
    // 0, row 31 as y - 1 wraps), down from y 176 (... 182 184, row 24). Each
    // must be drawn at the edge and vanish at the border on its next move.
    // The obstacle is there only while the shot flies.
    { OP_POS, 116, 16 }, { OP_FACE, K_UP, 0 }, { OP_POS, 116, 16 },
    { OP_PLANT, 31, 15 }, { OP_FIRE, T_BORDER, 0 }, { OP_UNPLANT, 0, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 116, 160 }, { OP_FACE, K_DOWN, 0 }, { OP_POS, 116, 160 },
    { OP_PLANT, 24, 15 }, { OP_FIRE, T_BORDER, 0 }, { OP_UNPLANT, 0, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-03-start (D-110): shots from the hero at the top limit (y 0,
    // the bullet would start at y -8) and at the bottom one (y 176, the
    // bullet at y 192): no bullet, the shot still fired
    { OP_POS, 116, 0 }, { OP_FACE, K_UP, 0 }, { OP_POS, 116, 0 }, { OP_FIRE, T_START, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 116, 176 }, { OP_FACE, K_DOWN, 0 }, { OP_POS, 116, 176 }, { OP_FIRE, T_START, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_always
    // U-bullet-01: wall shots
    { OP_POS, 105, 40 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 105, 40 }, { OP_FIRE, T_WALL, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 87, 40 }, { OP_FACE, K_LEFT, 0 }, { OP_POS, 87, 40 }, { OP_FIRE, T_WALL, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 98, 61 }, { OP_FACE, K_UP, 0 }, { OP_POS, 98, 61 }, { OP_FIRE, T_WALL, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 98, 107 }, { OP_FACE, K_DOWN, 0 }, { OP_POS, 98, 107 }, { OP_FIRE, T_WALL, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-02: held fire shoots once; a second press within the reload
    // delay does not shoot; three bullets at most (long flights to the
    // right: about 130 ticks)
    { OP_POS, 16, 140 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 16, 140 },
    { OP_HOLD, 3 * ( B_RELOAD + 1 ), 0 }, { OP_IDLE, 0, 0 },
    { OP_QUICK, 0, 0 }, { OP_IDLE, 0, 0 },
    { OP_FIRE, T_NONE, 0 }, { OP_WAIT, B_CLEAR, 0 }, { OP_FIRE, T_NONE, 0 }, { OP_WAIT, B_CLEAR, 0 },
    { OP_FIRE, T_NONE, 0 }, { OP_WAIT, B_CLEAR, 0 }, { OP_FIRE, T_MAX, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-06: kill E1, then E2
    { OP_POS, 150, 80 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 150, 80 }, { OP_FIRE, T_KILL1, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 150, 120 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 150, 120 }, { OP_FIRE, T_KILL2, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-04-diag: fire while moving in each diagonal
    { OP_POS, 40, 100 }, { OP_DIAG, K_UP | K_RIGHT, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 40, 100 }, { OP_DIAG, K_DOWN | K_RIGHT, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 40, 100 }, { OP_DIAG, K_UP | K_LEFT, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 40, 100 }, { OP_DIAG, K_DOWN | K_LEFT, 0 }, { OP_IDLE, 0, 0 },
    // U-bullet-01-blank: walk left into wall WL (1 cell thick, x 40-47) until
    // the hero stops against it, then fire: the bullet starts over the wall
    // and must not come out on the other side
    { OP_POS, 60, 40 }, { OP_PUSH, K_LEFT, 0 }, { OP_FIRE, T_BLANK, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_autofire
    // U-bullet-02: fire held shoots every RELOAD_DELAY + 1 ticks up to
    // three bullets, then nothing while they fly; a single press shoots
    { OP_POS, 16, 140 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 16, 140 },
    { OP_HOLD, 5 * ( B_RELOAD + 1 ), 0 }, { OP_IDLE, 0, 0 },
    { OP_FIRE, T_GUN, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_weapon_item
    // U-bullet-05: three presses without the weapon, the Knife, a press
    { OP_POS, 60, 100 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 60, 100 },
    { OP_FIRE, T_NOGUN, 0 }, { OP_IDLE, 0, 0 }, { OP_FIRE, T_NOGUN, 0 }, { OP_IDLE, 0, 0 }, { OP_FIRE, T_NOGUN, 0 }, { OP_IDLE, 0, 0 },
    { OP_POS, 40, 108 }, { OP_WALK, K_LEFT, 0 },
    { OP_POS, 60, 100 }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, 60, 100 }, { OP_FIRE, T_GUN, 0 }, { OP_IDLE, 0, 0 },
#endif
#ifdef TEST_VARIANT_color
    // U-bullet-07: one shot to the right, to the border (from x 80, 53 moves
    // of 3: the last position is 239)
    { OP_POS, COLOR_HX, COLOR_HY }, { OP_FACE, K_RIGHT, 0 }, { OP_POS, COLOR_HX, COLOR_HY },
    { OP_FIRE, T_BORDER, 0 }, { OP_IDLE, 0, 0 },
#endif
    { OP_END, 0, 0 },
};

static uint8_t step, sub, count, shots_in_step, press_active, done;
#define FIRE_HOLD	3
static uint16_t waited;
static uint8_t nogun_presses, grabbed;
#ifdef TEST_VARIANT_topbot
static uint8_t planted_row, planted_col, planted_old;
#endif

static uint8_t key_dir( uint8_t k ) {
    if ( k == K_UP ) return D_UP;
    if ( k == K_DOWN ) return D_DOWN;
    if ( k == K_LEFT ) return D_LEFT;
    return D_RIGHT;
}

static uint8_t keys_ctrl( uint8_t k ) {
    return ( k & K_UP ? MOVE_UP : 0 ) | ( k & K_DOWN ? MOVE_DOWN : 0 ) |
        ( k & K_LEFT ? MOVE_LEFT : 0 ) | ( k & K_RIGHT ? MOVE_RIGHT : 0 );
}

#define CTRL	( game_state.controller.state & MOVE_ALL )

static void next_step( void ) {
    step++;
    sub = 0;
    waited = 0;
}

// checks of an OP_FIRE press, once fire is released (shots_in_step: the
// shots from the press to the release; press_active: the bullets in flight
// when the press was seen)
static void fire_checks( uint8_t tag ) {
    switch ( tag ) {
        case T_BORDER:
        case T_WALL:
        case T_BLANK:
            chk16( CM, shots_in_step, 1, 50 );
            break;
        case T_EDGE:
            chk16( C09, shots_in_step, 1, 50 );
            break;
        case T_WRAP:
            chk16( C10, shots_in_step, 1, 50 );
            break;
#if defined( TEST_VARIANT_right31 ) || defined( TEST_VARIANT_topbot )
        case T_START:
            // U-bullet-03-start: a bullet that would start past the game
            // area border (and past the screen edge, where its byte
            // position wraps around) is not shot; the shot is (the event)
            chk16( C12, shots_in_step, 0, 50 );
            chk16( C12, shot_events, 1, 51 );
            break;
#endif
        case T_KILL1:
        case T_KILL2:
            chk16( C06, shots_in_step, 1, 20 );
            break;
        case T_MAX:
            // all three bullets in flight: the press does not shoot
            chk16( C02, press_active, B_MAX, 20 );
            chk16( C02, shots_in_step, 0, 21 );
            break;
        case T_NOGUN:
            chk16( C05, shots_in_step, 0, 1 );
            nogun_presses++;
            break;
        case T_GUN:
            chk16( CG, shots_in_step, 1, 2 );
            break;
        default:
            break;
    }
}

static void report_all( void );

// a press of fire, held for hold iterations once it is seen, then released;
// it uses sub base .. base + 3. Returns 2 when fire is first seen, 1 once it
// is released (shots_in_step: the shots from the press to the release), 0
// otherwise
static uint8_t press( uint8_t base, uint8_t hold ) {
    uint8_t ph = sub - base;
    if ( ph == 0 )
        bullet_keys = K_FIRE;
    else if ( ph == 1 ) {
        if ( ! fire )
            return 0;
        shots_in_step = shot;
        count = 0;
        sub++;
        return 2;
    } else if ( ph == 2 ) {
        shots_in_step += shot;
        if ( ++count < hold )
            return 0;
        bullet_keys = 0;
    } else {
        shots_in_step += shot;
        return fire ? 0 : 1;
    }
    sub++;
    return 0;
}

// the end of a movement step: no direction and no fire seen any more
static void settle( void ) {
    if ( CTRL == MOVE_NONE && ! fire )
        next_step();
}

// one step; returns 1 when it is done in this iteration and the next one
// may start at once
static uint8_t run_step( void ) {
    const struct step_s *p = &steps[ step ];
    uint8_t a;
    waited++;
    switch ( p->op ) {
        case OP_POS:
            hero_set_position_x( &game_state.hero, p->a == X_RB ? XR_HERO : p->a );
            hero_set_position_y( &game_state.hero, p->b );
            SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
            prev_hx = HXI;
            prev_hy = HYI;
            next_step();
            return 1;
        case OP_FACE:
            if ( sub == 0 ) {
                bullet_keys = p->a;
                sub = 1;
            } else if ( sub == 1 ) {
                if ( CTRL != keys_ctrl( p->a ) )
                    return 0;
                facing = key_dir( p->a );
                bullet_keys = 0;
                sub = 2;
            } else
                settle();
            return 0;
        case OP_FIRE:
            // fire is held for FIRE_HOLD iterations (a shot may come one
            // iteration late, D-54), then released
            cur_tag = p->a;
#if defined( TEST_VARIANT_right31 ) || defined( TEST_VARIANT_topbot )
            if ( sub == 0 )
                shot_events = 0;
#endif
            a = press( 0, FIRE_HOLD );
            if ( a == 2 )
                press_active = prev_active_cnt;
            else if ( a == 1 ) {
                fire_checks( p->a );
                cur_tag = T_NONE;
                next_step();
            }
            return 0;
#if defined( TEST_VARIANT_always ) || defined( TEST_VARIANT_autofire )
        case OP_HOLD:
            if ( press( 0, p->a ) == 1 ) {
#ifdef TEST_VARIANT_autofire
                // three shots (MAX_BULLETS), every RELOAD_DELAY + 1 ticks
                // (checked by observe()), none while all three fly
                chk16( C02, shots_in_step, B_MAX, 30 );
#else
                // edge-triggered: one shot however long fire is held
                chk16( C02, shots_in_step, 1, 30 );
#endif
                next_step();
            }
            return 0;
#endif
#ifdef TEST_VARIANT_always
        case OP_QUICK:
            // a press (one shot), then a second one, released at once
            if ( sub < 4 ) {
                if ( press( 0, FIRE_HOLD ) == 1 ) {
                    chk16( C02, shots_in_step, 1, 31 );
                    sub = 4;
                }
            } else {
                a = press( 4, 0 );
                if ( a == 2 )
                    // the second press came within the reload delay (a
                    // test design check)...
                    chk( C02, prev_reload > 0, 32 );
                else if ( a == 1 ) {
                    // ...and did not shoot
                    chk16( C02, shots_in_step, 0, 33 );
                    next_step();
                }
            }
            return 0;
#endif
        case OP_IDLE:
            if ( sub == 0 ) {
                if ( game_state.bullet.active_bullets || prev_active_cnt ) {
                    // a bullet crosses the arena in less than 200 ticks
                    if ( waited < 400 )
                        return 0;
                    chk16( C02, waited, 0, 40 );
                }
                count = 0;
                sub = 1;
            } else if ( ++count >= B_CLEAR )
                next_step();
            return 0;
        case OP_WAIT:
            if ( waited >= p->a )
                next_step();
            return 0;
#ifdef TEST_VARIANT_weapon_item
        case OP_WALK:
            if ( sub == 0 ) {
                bullet_keys = p->a;
                facing = key_dir( p->a );
                sub = 1;
            } else if ( sub == 1 ) {
                if ( ! gun && waited < 200 )
                    return 0;
                chk( C05, gun, 3 );
                grabbed = gun;
                bullet_keys = 0;
                sub = 2;
            } else
                settle();
            return 0;
#endif
#ifdef TEST_VARIANT_right31
        case OP_STEP:
            game_state.bullet.movement.dx = p->a;
            game_state.bullet.movement.dy = p->b;
            dir_sx[ D_LEFT ] = - (int8_t) p->a;
            dir_sx[ D_RIGHT ] = p->a;
            dir_sy[ D_UP ] = - (int8_t) p->b;
            dir_sy[ D_DOWN ] = p->b;
            next_step();
            return 1;
#endif
#ifdef TEST_VARIANT_topbot
        case OP_PLANT:
            // the tile type map has 24 rows: rows 24 and 31 are whatever
            // memory follows it, so the obstacle is put there as briefly as
            // the shot allows and the bits it replaced are put back
            planted_row = p->a;
            planted_col = p->b;
            planted_old = GET_TILE_TYPE_AT( planted_row, planted_col );
            SET_TILE_TYPE_AT( planted_row, planted_col, TT_OBSTACLE );
            next_step();
            return 1;
        case OP_UNPLANT:
            if ( ( game_state.bullet.active_bullets || prev_active_cnt ) && waited < 400 )
                return 0;
            // guard (#286): the obstacle must still be there after the
            // flight, or memory past the map was rewritten and the shot
            // proved nothing
            chk16( CM, GET_TILE_TYPE_AT( planted_row, planted_col ), TT_OBSTACLE, 34 );
            SET_TILE_TYPE_AT( planted_row, planted_col, planted_old );
            next_step();
            return 1;
#endif
#ifdef TEST_VARIANT_always
        case OP_PUSH:
            if ( sub == 0 ) {
                bullet_keys = p->a;
                facing = key_dir( p->a );
                count = 0;
                sub = 1;
            } else if ( sub == 1 ) {
                if ( CTRL != keys_ctrl( p->a ) )
                    return 0;
                // stopped: 8 iterations with the key held and no move
                count = hero_moved ? 0 : count + 1;
                if ( count < 8 && waited < 200 )
                    return 0;
                bullet_keys = 0;
                sub = 2;
            } else
                settle();
            return 0;
        case OP_DIAG:
            if ( sub == 0 ) {
                bullet_keys = p->a;
                facing = D_DIAG;
                diag_h = ( p->a & K_LEFT ) ? D_LEFT : D_RIGHT;
                count = 0;
                sub = 1;
            } else if ( sub == 1 ) {
                // a few diagonal moves, then fire while still moving
                if ( CTRL == keys_ctrl( p->a ) && hero_moved && ++count >= 3 ) {
                    bullet_keys = p->a | K_FIRE;
                    sub = 2;
                }
            } else if ( sub == 2 ) {
                if ( ! shot && waited < 100 )
                    return 0;
                bullet_keys = 0;
                sub = 3;
            } else
                settle();
            return 0;
#endif
        default:	// OP_END
            report_all();
            done = 1;
            rt_done();
            return 0;
    }
}

#if defined( TEST_VARIANT_always ) || defined( TEST_VARIANT_autofire )
// U-bullet-01-frame: one bullet tick and one fire tick per iteration
// (fails: the iterations without one, a due shot late)
static void report_frame( void ) {
    report( C07, "U-bullet-01-frame" );
}
#endif

static void report_all( void ) {
#if defined( TEST_VARIANT_always )
    // every hit raised E_ENEMY_WAS_HIT once (observe_enemies), both died
    chk16( C06, hit_events, N_ENEMIES, 30 );
    report( C01, "U-bullet-01" );
    report_frame();
    report( C08, "U-bullet-01-blank" );
    report( C02, "U-bullet-02" );
    report( C04, "U-bullet-04" );

    // U-bullet-04-diag: a bullet fired while moving diagonally is a
    // horizontal shot (intended, #173, doc/manual/08-HERO.md BULLET): one shot and one
    // first move in each of the four diagonals
    chk16( C11, diag_shots, 4, 4 );
    chk16( C11, diag_moves, 4, 5 );
    report( C11, "U-bullet-04-diag" );

    report( C06, "U-bullet-06" );
#elif defined( TEST_VARIANT_autofire )
    report_frame();
    report( C02, "U-bullet-02" );
#elif defined( TEST_VARIANT_weapon_item )
    chk16( C05, nogun_presses, 3, 4 );
    chk( C05, grabbed, 5 );
    report( C05, "U-bullet-05" );
#elif defined( TEST_VARIANT_right31 )
    report( C01, "U-bullet-03" );
    report( C09, "U-bullet-03-edge" );
    report( C10, "U-bullet-03-wrap" );
    report( C12, "U-bullet-03-start" );
#elif defined( TEST_VARIANT_topbot )
    report( C01, "U-bullet-03-topbot" );
    report( C12, "U-bullet-03-start" );
#elif defined( TEST_VARIANT_color )
    // the colours were really looked at: the bullet stands still in one of
    // every two iterations of its 53 moves
    chk( C13, hero_looks >= 100, 6 );
    chk( C13, bullet_looks >= 40, 7 );
    report( C13, "U-bullet-07" );
    case_bullet_08();
#endif
}

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

static uint8_t started;

void bullet_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
}

// the oracle itself on known points: the last x and y inside the area and
// the first ones outside; wall WR (x 160-167, y 40-55) from each side
static const struct { int16_t x, y; uint8_t want; } self_checks[] = {
    { AREA_X1 - 7, 28, R_OK }, { AREA_X1 - 6, 28, R_BORDER },
    { AREA_X0, 28, R_OK }, { AREA_X0 - 1, 28, R_BORDER },
    { 184, AREA_Y1 - 7, R_OK }, { 184, AREA_Y1 - 6, R_BORDER },
    { 184, AREA_Y0, R_OK }, { 184, AREA_Y0 - 1, R_BORDER },
    { 152, 44, R_OK }, { 153, 44, R_WALL }, { 167, 44, R_WALL }, { 168, 44, R_OK },
    { 160, 32, R_OK }, { 160, 33, R_WALL }, { 160, 55, R_WALL }, { 160, 56, R_OK },
    { 234, 28, R_OK },
};
#define NUM_SELF_CHECKS	( sizeof( self_checks ) / sizeof( self_checks[ 0 ] ) )

static void start( void ) {
    uint8_t n, i;
    struct enemy_info_s *e;

    // the arena's enemies, by their INITX/INITY
    chk16( C06, game_state.current_screen_ptr->enemy_data.num_enemies, N_ENEMIES, 40 );
    for ( n = 0; n < N_ENEMIES; n++ ) {
        enemy[ n ] = game_state.current_screen_ptr->enemy_data.enemies;
        for ( i = 0; i < game_state.current_screen_ptr->enemy_data.num_enemies; i++ ) {
            e = &game_state.current_screen_ptr->enemy_data.enemies[ i ];
            if ( e->movement.data.linear.initx == enemy_init[ n ][ 0 ] && e->movement.data.linear.inity == enemy_init[ n ][ 1 ] )
                enemy[ n ] = e;
        }
        prev_enemy_active[ n ] = enemy_active( n );
        chk( C06, prev_enemy_active[ n ], 41 );
    }
    chk16( C06, game_state.enemies_alive, N_ENEMIES, 42 );
    chk16( C06, game_state.enemies_killed, 0, 43 );

    // the oracle itself on known points (checks 60...)
    for ( i = 0; i < NUM_SELF_CHECKS; i++ )
        chk16( CM, invalid( self_checks[ i ].x, self_checks[ i ].y ) == self_checks[ i ].want ? 0 : 1, 0, 60 + i );
    prev_hx = HXI;
    prev_hy = HYI;
}

void bullet_user_game_loop( void ) {
    if ( done )
        return;
    if ( ! started ) {
        started = 1;
        start();
    }
#ifdef TEST_VARIANT_color
    observe_colors();
#endif
    observe();
    while ( run_step() )
        ;
    if ( done )
        return;
    // one iteration per tick (see the top of this file)
    intrinsic_halt();
}

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "hero" (doc/testing/TEST-PLAN.md 6.4): scenario cases.
//
// The guest drives the scenario: USER_GAME_LOOP runs a list of phases and
// writes the keys it wants held into hero_keys, which test.jds presses
// (Q up, A down, O left, P right). Each phase may first release every key
// (and wait for the steady frame), then put the hero at a start position
// (hero_set_position_x/y, as the warp code does), then holds its keys until
// the hero has stopped (STILL_N moves of the engine without a position
// change) or, for the item phases, until the phase's item is grabbed.
//
// Every iteration is checked against the previous one (TEST-PLAN.md 3.8):
// the hook runs after do_hero_actions(), and hero_animate_and_move() ran in
// this iteration exactly when movement input is held and the animation
// delay counter changed (it changes on every call with input, since
// ANIMATION_DELAY is 3; once per frame, so not in every iteration). Several
// cases are checked at the same time, so the checks go to per-case
// accumulators (acc[]) that are reported through rt at the end.
//
// Expected values come from the game data and arithmetic, never from the
// engine's own movement code; each is derived where it is defined.

#include <stdint.h>
#include <stdlib.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/dataset.h"
#include "rage1/interrupts.h"
#include "rage1/sprite.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values
////////////////////////////////////////////////////////////////////////////////

// Steps in 8.8 fixed point (256 = 1 px).
// Diagonal steps: TEST-PLAN.md 6.4 says diagonal moves use HSTEP_DIAG and
// VSTEP_DIAG, which datagen.pl (generate_hero) defines as
//   HSTEP * cos( atan2( VSTEP, HSTEP ) ) = HSTEP^2 / sqrt( HSTEP^2 + VSTEP^2 )
//   VSTEP * sin( atan2( VSTEP, HSTEP ) ) = VSTEP^2 / sqrt( HSTEP^2 + VSTEP^2 )
// truncated to 8.8 (int( 256 * v )).
#ifdef TEST_VARIANT_frac_step
// HSTEP 1.5, VSTEP 1 (variants/frac_step/hero.extra)
#define STEP_X		0x0180
#define STEP_Y		0x0100
// 2.25 / sqrt( 3.25 ) = 1.248075 -> int( 319.51 ) = 319
// 1 / sqrt( 3.25 )    = 0.554700 -> int( 142.003 ) = 142
#define DIAG_X		319
#define DIAG_Y		142
#elif defined( TEST_VARIANT_wide )
// HSTEP 24, VSTEP 24 (variants/wide/hero.extra): steps wider than the hero,
// and diagonal ones too: 24 * cos( 45 ) = 16.970563 -> int( 4344.46 ) = 4344
#define STEP_X		0x1800
#define STEP_Y		0x1800
#define DIAG_X		4344
#define DIAG_Y		4344
#else
// HSTEP 2, VSTEP 2 (tests/units/common/game_data/heroes/Hero01.gdata)
#define STEP_X		0x0200
#define STEP_Y		0x0200
// 4 / sqrt( 8 ) = 1.414214 -> int( 362.04 ) = 362
#define DIAG_X		362
#define DIAG_Y		362
#endif

// The hero sprite is 2x2 cells (common Hero.gdata): 16x16 px
#define HERO_W		16
#define HERO_H		16

// Game-area limits of the hero's top left corner (common Game.gdata:
// GAME_AREA TOP=1 LEFT=1 BOTTOM=21 RIGHT=30). Left and top: the first pixel
// of the area, LEFT*8 and TOP*8. Right and bottom: the hero must stay inside
// the area, whose last pixel column is (RIGHT+1)*8-1 = 247 and last row
// (BOTTOM+1)*8-1 = 175; the hero stops flush with them, its corner at
// datagen's HERO_MOVE_XMAX/YMAX = (RIGHT+1)*8-W = 232 and (BOTTOM+1)*8-H =
// 160 (D-07, fixed by #169: the engine stopped one pixel earlier).
#define XMIN		( GAME_AREA_LEFT * 8 )
#define YMIN		( GAME_AREA_TOP * 8 )
#define XMAX_A		( ( GAME_AREA_RIGHT + 1 ) * 8 - HERO_W )
#define YMAX_A		( ( GAME_AREA_BOTTOM + 1 ) * 8 - HERO_H )

// Arena (game_data/map/Screen02.gdata), pixel boxes, inclusive
#define B_X0		200	// block B: cols 25-26, rows 17-18
#define B_X1		215
#define B_Y0		136
#define B_Y1		151
#define C_X0		184	// block C: cols 23-24, rows 19-20
#define C_X1		199
#define C_Y0		152
#define C_Y1		167
// items, 1x1 cells: top left corner and inventory mask (U-hero-07: Gem;
// U-hero-09: GemR and GemD)
#define NUM_ITEMS	3
static const struct {
    uint16_t mask;
    uint8_t x0, y0;
} item[ NUM_ITEMS ] = {
    { INVENTORY_ITEM_GEM, 224, 112 },	// col 28, row 14
    { INVENTORY_ITEM_GEMR, 112, 16 },	// col 14, row 2
    { INVENTORY_ITEM_GEMD, 32, 80 },	// col 4, row 10
};

// Start positions (game_data/map/*.gdata, flow/Screen01.gdata)
#define S1_X		40	// Screen01 STARTUP_XPOS/YPOS
#define S1_Y		40
#define S2_X		72	// Screen02 STARTUP_XPOS/YPOS
#define S2_Y		96

// Animation (common Hero.gdata, ANIMATION_DELAY 3; hero.extra STEADY_FRAMES)
#define ANIM_DELAY	3
static const uint8_t seq_frames[ 4 ][ 2 ] = {	// WalkUp, WalkDown, WalkLeft, WalkRight
    { 0, 1 }, { 2, 3 }, { 4, 5 }, { 6, 7 }
};
static const uint8_t steady_frame[ 4 ] = { 4, 6, 1, 3 };	// UP DOWN LEFT RIGHT
#define HERO_NUM_FRAMES	8

// a phase ends after this many engine moves without a position change: more
// than 2 * ANIM_DELAY, so the internal frame counter wraps while blocked
#define STILL_N		7

////////////////////////////////////////////////////////////////////////////////
// keys (test.jds presses them) and per-case accounting
////////////////////////////////////////////////////////////////////////////////

#define K_UP		1	// Q
#define K_DOWN		2	// A
#define K_LEFT		4	// O
#define K_RIGHT		8	// P

uint8_t hero_keys;

enum { C01, C02, C03, C04, C05, NCASES };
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

// replays a case's accumulated checks through rt: the first failed check,
// and the number of failures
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

////////////////////////////////////////////////////////////////////////////////
// helpers
////////////////////////////////////////////////////////////////////////////////

static uint8_t *frame_ptr( uint8_t n ) {
    return home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ n ];
}

// direction index (0 up, 1 down, 2 left, 3 right) of a single-axis
// controller state, 0xFF otherwise
static uint8_t dir_index( uint8_t ctrl ) {
    if ( ctrl == MOVE_UP ) return 0;
    if ( ctrl == MOVE_DOWN ) return 1;
    if ( ctrl == MOVE_LEFT ) return 2;
    if ( ctrl == MOVE_RIGHT ) return 3;
    return 0xFF;
}

#define HX	( game_state.hero.position.x.value )
#define HY	( game_state.hero.position.y.value )
#define HXI	( game_state.hero.position.x.part.integer )
#define HYI	( game_state.hero.position.y.part.integer )

static uint8_t boxes_overlap( uint8_t x, uint8_t y, uint8_t x0, uint8_t y0, uint8_t x1, uint8_t y1 ) {
    return ( x <= x1 ) && ( x + HERO_W - 1 >= x0 ) && ( y <= y1 ) && ( y + HERO_H - 1 >= y0 );
}

// One axis of one move. dir: +1, -1 or 0 (no input on this axis); step: the
// expected step; lo / hi_a / hi_b: where a shorter step may end (8.8). A
// zero delta is accepted here (blocked, at a limit); whether the hero
// stopped where it should is checked at the end of each phase.
static void check_axis( uint8_t c, uint16_t old, uint16_t new, int8_t dir, uint16_t step,
                        uint16_t lo, uint16_t hi, uint8_t check_no ) {
    if ( new == old )
        return;
    if ( dir > 0 ) {
        if ( new > old && ( new - old == step || ( new - old < step && new == hi ) ) )
            return;
    } else if ( dir < 0 ) {
        if ( new < old && ( old - new == step || ( old - new < step && new == lo ) ) )
            return;
    }
    // record the move: got = new position, want = old one +- step
    chk16( c, new, dir > 0 ? old + step : ( dir < 0 ? old - step : old ), check_no );
}

////////////////////////////////////////////////////////////////////////////////
// per-iteration state and oracles
////////////////////////////////////////////////////////////////////////////////

static uint16_t prev_x, prev_y;
static uint8_t prev_dc, prev_screen, prev_steady, prev_frame;
static uint8_t *prev_lfp;
static uint16_t iter;

// executed / moved in the current iteration (set by observe())
static uint8_t ctrl, executed, moved;

// animation model (U-hero-05)
static uint8_t model_last_ctrl = 0xFF;	// controller state of the last engine move
static uint8_t anim_known;		// vis / anim_moves are valid
static uint8_t anim_first;		// no frame change yet since the restart
static uint8_t anim_moves;		// moves showing the current visible frame
static uint8_t *vis;

// diagonal speed (U-hero-02)
static uint8_t diag_counting, diag_n;
static uint32_t diag_sx, diag_sy;

// items (U-hero-07, U-hero-09)
static uint8_t item_overlap_seen[ NUM_ITEMS ], item_grabbed[ NUM_ITEMS ];
static uint16_t item_overlap_iter[ NUM_ITEMS ], item_grab_iter[ NUM_ITEMS ];

static void snapshot( void ) {
    prev_x = HX;
    prev_y = HY;
    prev_dc = game_state.hero.animation.delay_counter;
    prev_lfp = game_state.hero.animation.last_frame_ptr;
    prev_screen = game_state.current_screen;
    prev_steady = IS_HERO_STEADY( game_state.hero ) ? 1 : 0;
    prev_frame = current_time.frame;
}

static void check_animation( void ) {
    uint8_t d, *lfp;

    d = dir_index( ctrl );
    lfp = game_state.hero.animation.last_frame_ptr;
    if ( d == 0xFF ) {		// diagonal: not modelled
        anim_known = 0;
        return;
    }
    if ( ! moved ) {
        // blocked or at a limit: the visible frame does not change, while
        // the internal frame counter keeps counting (by design)
        chk( C05, lfp == prev_lfp, 1 );
        anim_known = 0;
        return;
    }
    // the visible frame always belongs to the direction's sequence
    chk( C05, lfp == frame_ptr( seq_frames[ d ][ 0 ] ) || lfp == frame_ptr( seq_frames[ d ][ 1 ] ), 2 );
    if ( ctrl != model_last_ctrl ) {
        // direction change: the sequence restarts at its first frame
        chk( C05, lfp == frame_ptr( seq_frames[ d ][ 0 ] ), 3 );
        anim_known = 1;
        anim_first = 1;
        anim_moves = 1;
        vis = lfp;
    } else if ( ! anim_known ) {
        anim_known = 1;
        anim_first = 1;
        anim_moves = 1;
        vis = lfp;
    } else if ( lfp != vis ) {
        // the frame advances every ANIM_DELAY moves; the first change after
        // a restart may come earlier (the delay counter is not reset)
        if ( anim_first )
            chk( C05, anim_moves <= ANIM_DELAY, 4 );
        else
            chk16( C05, anim_moves, ANIM_DELAY, 5 );
        anim_first = 0;
        anim_moves = 1;
        vis = lfp;
    } else {
        anim_moves++;
        chk( C05, anim_moves <= ANIM_DELAY, 6 );
    }
}

static void observe( void ) {
    uint16_t x, y, n;
    int8_t dx_dir, dy_dir;
    uint8_t diag, c, i;

    iter++;
    x = HX;
    y = HY;
    ctrl = game_state.controller.state & MOVE_ALL;
    executed = ( ctrl != MOVE_NONE ) && ( game_state.hero.animation.delay_counter != prev_dc );
    moved = ( x != prev_x ) || ( y != prev_y );

    // the hero box never overlaps an obstacle (U-hero-04)
    chk( C04, ! boxes_overlap( HXI, HYI, B_X0, B_Y0, B_X1, B_Y1 ), 1 );
    chk( C04, ! boxes_overlap( HXI, HYI, C_X0, C_Y0, C_X1, C_Y1 ), 2 );

    // xmax/ymax follow the position
    chk16( C01, game_state.hero.position.xmax, HXI + HERO_W - 1, 1 );
    chk16( C01, game_state.hero.position.ymax, HYI + HERO_H - 1, 2 );

    // items (U-hero-07, U-hero-09): first iteration whose position
    // overlaps the item cell, and the iteration of the pickup
    for ( i = 0; i < NUM_ITEMS; i++ ) {
        if ( ! item_overlap_seen[ i ] && boxes_overlap( HXI, HYI, item[ i ].x0, item[ i ].y0, item[ i ].x0 + 7, item[ i ].y0 + 7 ) ) {
            item_overlap_seen[ i ] = 1;
            item_overlap_iter[ i ] = iter;
        }
        if ( ! item_grabbed[ i ] && ( game_state.inventory.owned_items & item[ i ].mask ) ) {
            item_grabbed[ i ] = 1;
            item_grab_iter[ i ] = iter;
        }
    }

    // a screen switch (the warp) moves the hero without input
    if ( game_state.current_screen != prev_screen )
        return;

    if ( ! executed ) {
        // no move of the engine in this iteration: no position change
        chk16( C01, x, prev_x, 3 );
        chk16( C01, y, prev_y, 4 );
        return;
    }

    diag = ( ctrl & ( MOVE_UP | MOVE_DOWN ) ) && ( ctrl & ( MOVE_LEFT | MOVE_RIGHT ) );
    c = diag ? C02 : C01;
    dx_dir = ( ctrl & MOVE_RIGHT ) ? 1 : ( ( ctrl & MOVE_LEFT ) ? -1 : 0 );
    dy_dir = ( ctrl & MOVE_DOWN ) ? 1 : ( ( ctrl & MOVE_UP ) ? -1 : 0 );
    check_axis( c, prev_x, x, dx_dir, diag ? DIAG_X : STEP_X,
        XMIN * 256U, XMAX_A * 256U, 10 );
    check_axis( c, prev_y, y, dy_dir, diag ? DIAG_Y : STEP_Y,
        YMIN * 256U, YMAX_A * 256U, 11 );

#ifdef TEST_VARIANT_wide
    // U-hero-03-wrap: a move the wrong way on an axis with input is a wrap
    // (check_axis() may miss it: its old +- step wraps in 16 bits too). Got:
    // the new position, want: the old one. The hero is put back before it
    // is drawn there (past the screen edge, where SP1 writes outside the
    // screen), so that the run goes on to the end of the phase
    if ( ( dx_dir > 0 && x < prev_x ) || ( dx_dir < 0 && x > prev_x ) ||
            ( dy_dir > 0 && y < prev_y ) || ( dy_dir < 0 && y > prev_y ) ) {
        chk16( C03, x, prev_x, 40 );
        chk16( C03, y, prev_y, 41 );
        HX = prev_x;
        HY = prev_y;
        game_state.hero.position.xmax = HXI + HERO_W - 1;
        game_state.hero.position.ymax = HYI + HERO_H - 1;
    }
#endif

    // diagonal speed: full diagonal steps on both axes, up to the first
    // move that is not one
    if ( diag && diag_counting ) {
        n = ( x > prev_x ) ? x - prev_x : prev_x - x;
        if ( n == DIAG_X && ( ( y > prev_y ) ? y - prev_y : prev_y - y ) == DIAG_Y ) {
            diag_n++;
            diag_sx += DIAG_X;
            diag_sy += DIAG_Y;
        } else
            diag_counting = 0;
    }

    check_animation();
    model_last_ctrl = ctrl;
}

////////////////////////////////////////////////////////////////////////////////
// phases
////////////////////////////////////////////////////////////////////////////////

enum {
    P_RIGHT_LIMIT, P_LEFT_LIMIT, P_UP_LIMIT, P_DOWN_LIMIT, P_DIAG_UR, P_DIAG_DL,
    P_OBST_R, P_OBST_L, P_OBST_D, P_OBST_U, P_CORNER,
    P_WRAP_R, P_WRAP_L, P_WRAP_U, P_WRAP_UL, P_DIAG_W31,
    P_ITEM, P_ITEM_R, P_ITEM_D	// in the order of item[], last
};

struct phase_s {
    uint8_t kind;
    uint8_t keys;
    uint8_t release;	// release every key first (else switch keys directly)
    uint8_t tx, ty;	// start position, 0: where the hero is
};

static const struct phase_s phases[] = {
#ifdef TEST_VARIANT_wide
    // U-hero-03-wrap (D-110): GAME_AREA TOP=0 LEFT=0 RIGHT=31 and steps
    // wider than the hero (24 px, diagonal 16.97 px). Each phase starts one
    // step short of a limit (8.8 arithmetic: past x or y 255, or below 0,
    // the new position wraps around in 16 bits) and must stop at the limit:
    // right from x 237 (237 + 24 = 261 -> 5), left from x 3 (3 - 24 -> 235),
    // up from (60, 3), up+left from (3, 3); every path clear of the items
    { P_WRAP_R,		K_RIGHT,		1, 237, 40 },
    { P_WRAP_L,		K_LEFT,			1, 3, 40 },
    { P_WRAP_U,		K_UP,			1, 60, 3 },
    { P_WRAP_UL,	K_UP | K_LEFT,		1, 3, 3 },
    // U-hero-04-wrap (D-123): down+left from (20, 156), x between the
    // diagonal step (16.97 px) and the straight one (24 px), its rows next
    // to wall W31 at the other side of the screen: it moves to (3.03, 160),
    // then to (0, 160)
    { P_DIAG_W31,	K_DOWN | K_LEFT,	1, 20, 156 },
#else
    { P_RIGHT_LIMIT,	K_RIGHT,		1, 101, 41 },
    { P_LEFT_LIMIT,	K_LEFT,			0, 0, 0 },	// direct switch
    { P_UP_LIMIT,	K_UP,			1, 0, 0 },
    { P_DOWN_LIMIT,	K_DOWN,			1, 0, 0 },
    { P_DIAG_UR,	K_UP | K_RIGHT,		1, 0, 0 },	// from (8, bottom)
    { P_DIAG_DL,	K_DOWN | K_LEFT,	1, 0, 0 },	// from (right, 8)
    { P_OBST_R,		K_RIGHT,		1, 170, 136 },	// B from the left
    { P_OBST_L,		K_LEFT,			1, 228, 136 },	// B from the right
    { P_OBST_D,		K_DOWN,			1, 200, 104 },	// B from above
    { P_OBST_U,		K_UP,			1, 200, 159 },	// B from below
    { P_CORNER,		K_DOWN | K_RIGHT,	1, 160, 120 },	// corner of B and C
#ifdef TEST_VARIANT_int_step
    { P_ITEM,		K_UP,			1, 220, 136 },	// Gem from below
    // odd start positions, so that the first overlap is 1 px, off the cell
    // grid: x 97 (right side over x 112), y 65 (bottom side over y 80)
    { P_ITEM_R,		K_RIGHT,		1, 81, 12 },	// GemR from the left
    { P_ITEM_D,		K_DOWN,			1, 28, 49 },	// GemD from above
#endif
#endif
};
#define NUM_PHASES	( sizeof( phases ) / sizeof( phases[ 0 ] ) )

enum { ST_WAIT_WARP, ST_RELEASE, ST_MOVE, ST_DONE };
static uint8_t state, phase, phase_ctrl, still, quiet, steady_seen, steady_dir;
#ifdef TEST_VARIANT_wide
static uint8_t moves;	// moves in the phase: a wrapping hero may never stop
#endif
static uint8_t rb_x, rb_y;
static uint16_t start_x, start_y;

// controller state of a K_* key set
static uint8_t keys_ctrl( uint8_t k ) {
    return ( k & K_UP ? MOVE_UP : 0 ) | ( k & K_DOWN ? MOVE_DOWN : 0 ) |
        ( k & K_LEFT ? MOVE_LEFT : 0 ) | ( k & K_RIGHT ? MOVE_RIGHT : 0 );
}

// gap in px between the hero and an obstacle side: >= 0 (no overlap) and
// less than one step (the hero stops only when its next step would enter
// the obstacle); got = the gap when it is not
static void check_gap( int16_t gap, uint16_t step, uint8_t check_no ) {
    chk16( C04, ( gap >= 0 && (uint16_t) gap * 256U < step ) ? 0 : (uint16_t) gap, 0, check_no );
}

static void phase_end( void ) {
    switch ( phases[ phase ].kind ) {
        case P_RIGHT_LIMIT:
            chk16( C01, HXI, XMAX_A, 20 );
            chk16( C01, HYI, 41, 21 );
            rb_x = HXI;
            break;
        case P_LEFT_LIMIT:
            chk16( C03, HX, XMIN * 256U, 1 );
            chk16( C01, HYI, 41, 22 );
            break;
        case P_UP_LIMIT:
            chk16( C03, HY, YMIN * 256U, 2 );
            chk16( C01, HX, XMIN * 256U, 23 );
            break;
        case P_DOWN_LIMIT:
            chk16( C01, HYI, YMAX_A, 24 );
            chk16( C01, HX, XMIN * 256U, 25 );
            rb_y = HYI;
            break;
        case P_DIAG_UR:
        case P_DIAG_DL:
            if ( phases[ phase ].kind == P_DIAG_UR ) {
                chk16( C03, HY, YMIN * 256U, 3 );
                chk16( C02, HXI, XMAX_A, 20 );
            } else {
                chk16( C03, HX, XMIN * 256U, 4 );
                chk16( C02, HYI, YMAX_A, 21 );
            }
            // a long run of full diagonal steps...
            chk( C02, diag_n >= 50, 22 );
#if STEP_X == STEP_Y
            {
                // ...covers the distance of as many single-axis steps,
                // within 1 px: ( n*STEP - 256 )^2 <= dx^2 + dy^2 <=
                // ( n*STEP + 256 )^2, in 8.8 units (only defined when
                // HSTEP == VSTEP)
                uint32_t d2, lo, hi;
                d2 = diag_sx * diag_sx + diag_sy * diag_sy;
                lo = (uint32_t) diag_n * STEP_X - 256;
                hi = (uint32_t) diag_n * STEP_X + 256;
                chk( C02, d2 >= lo * lo && d2 <= hi * hi, 23 );
            }
#endif
            break;
        case P_OBST_R:
            check_gap( B_X0 - ( HXI + HERO_W ), STEP_X, 10 );
            chk16( C04, HYI, 136, 11 );
            break;
        case P_OBST_L:
            check_gap( HXI - ( B_X1 + 1 ), STEP_X, 12 );
            chk16( C04, HYI, 136, 13 );
            break;
        case P_OBST_D:
            check_gap( B_Y0 - ( HYI + HERO_H ), STEP_Y, 14 );
            chk16( C04, HXI, 200, 15 );
            break;
        case P_OBST_U:
            check_gap( HYI - ( B_Y1 + 1 ), STEP_Y, 16 );
            chk16( C04, HXI, 200, 17 );
            break;
        case P_CORNER:
            // stuck in the corner: B on the right, C below
            check_gap( B_X0 - ( HXI + HERO_W ), STEP_X, 18 );
            check_gap( C_Y0 - ( HYI + HERO_H ), STEP_Y, 19 );
            break;
#ifdef TEST_VARIANT_wide
        // U-hero-03-wrap: stopped at the limit (got: where it is), the
        // other axis unchanged, after one move: each phase starts one step
        // or less short of its limit (a hero that wraps keeps moving, up
        // to the 40-move cap)
        case P_WRAP_R:
            chk16( C03, HX, XMAX_A * 256U, 30 );
            chk16( C03, HY, 40 * 256U, 31 );
            chk16( C03, moves, 1, 38 );
            break;
        case P_WRAP_L:
            chk16( C03, HX, XMIN * 256U, 32 );
            chk16( C03, HY, 40 * 256U, 33 );
            chk16( C03, moves, 1, 38 );
            break;
        case P_WRAP_U:
            chk16( C03, HY, YMIN * 256U, 34 );
            chk16( C03, HX, 60 * 256U, 35 );
            chk16( C03, moves, 1, 38 );
            break;
        case P_WRAP_UL:
            chk16( C03, HX, XMIN * 256U, 36 );
            chk16( C03, HY, YMIN * 256U, 37 );
            chk16( C03, moves, 1, 38 );
            break;
        // U-hero-04-wrap: the left part of the move is checked where the
        // diagonal step takes the hero (column 0), not past x 0 (column 31,
        // wall W31): it reaches the left limit in two moves
        case P_DIAG_W31:
            chk16( C04, HX, XMIN * 256U, 30 );
            chk16( C04, HY, YMAX_A * 256U, 31 );
            chk16( C04, moves, 2, 32 );
            break;
#endif
        default:
            break;
    }
}

static void phase_start( void ) {
    const struct phase_s *p = &phases[ phase ];
    if ( p->tx ) {
        hero_set_position_x( &game_state.hero, p->tx );
        hero_set_position_y( &game_state.hero, p->ty );
        SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
    }
    diag_counting = 1;
    diag_n = 0;
    diag_sx = diag_sy = 0;
    still = 0;
#ifdef TEST_VARIANT_wide
    moves = 0;
#endif
    hero_keys = p->keys;
    phase_ctrl = keys_ctrl( p->keys );
    state = ST_MOVE;
}

static void release_keys( void ) {
    hero_keys = 0;
    quiet = 0;
    steady_seen = 0;
    // the steady frame is checked after single-axis moves only
    steady_dir = dir_index( model_last_ctrl );
    state = ST_RELEASE;
}

static void report_all( void ) {
#ifdef TEST_VARIANT_wide
    // U-hero-03-wrap: every move is a full step or a shorter one that ends
    // at the limit (C01, diagonal C02: a wrap shows as a move the wrong way)
    // and each phase stops at its limit (C03)
    rt_case_begin( "U-hero-03-wrap" );
    acc_checks( C01 );
    acc_checks( C02 );
    acc_checks( C03 );
    rt_case_end();
    // U-hero-04-wrap: the diagonal phase (C04), and the hero never
    // overlaps an obstacle
    report( C04, "U-hero-04-wrap" );
#else
    report( C01, "U-hero-01" );
    report( C02, "U-hero-02" );
    report( C03, "U-hero-03" );

    // U-hero-03-rb: the right and bottom phases stop exactly at datagen's
    // HERO_MOVE_XMAX/YMAX (got/want: x << 8 | y), the hero flush with the
    // game area's last pixel (D-07, fixed by #169)
    rt_case_begin( "U-hero-03-rb" );
    rt_check_eq16( ( (uint16_t) rb_x << 8 ) | rb_y, ( (uint16_t) XMAX_A << 8 ) | YMAX_A, 1 );
    rt_check_eq16( ( (uint16_t) HERO_MOVE_XMAX << 8 ) | HERO_MOVE_YMAX, ( (uint16_t) XMAX_A << 8 ) | YMAX_A, 2 );
    rt_case_end();

    report( C04, "U-hero-04" );
#ifdef TEST_VARIANT_int_step
    report( C05, "U-hero-05" );

    // U-hero-07: the item is picked up in the iteration in which the hero
    // first overlaps its cell (got: the delay in iterations). D-09, fixed
    // by #170
    rt_case_begin( "U-hero-07" );
    rt_check( item_overlap_seen[ 0 ] && item_grabbed[ 0 ], 1 );
    rt_check_eq16( item_grab_iter[ 0 ] - item_overlap_iter[ 0 ], 0, 2 );
    rt_case_end();

    // U-hero-09: the same when the hero's right side (GemR, approached
    // from the left) and its bottom side (GemD, from above) first overlap
    // the item by 1 px, off the cell grid: the hero's cells are its pixel
    // extent, not its size from its top left cell (#264)
    rt_case_begin( "U-hero-09" );
    rt_check( item_overlap_seen[ 1 ] && item_grabbed[ 1 ], 1 );
    rt_check_eq16( item_grab_iter[ 1 ] - item_overlap_iter[ 1 ], 0, 2 );
    rt_check( item_overlap_seen[ 2 ] && item_grabbed[ 2 ], 3 );
    rt_check_eq16( item_grab_iter[ 2 ] - item_overlap_iter[ 2 ], 0, 4 );
    rt_case_end();
#endif
#endif
}

static void next_phase( void ) {
    if ( ++phase == NUM_PHASES ) {
        hero_keys = 0;
        state = ST_DONE;
        report_all();
        rt_done();
    } else if ( phases[ phase ].release )
        release_keys();
    else
        phase_start();
}

#ifdef TEST_VARIANT_int_step
// U-hero-06 and U-hero-08, right after the warp
static void cases_at_warp( void ) {
    uint8_t i, ok;

    // U-hero-06: hero_draw() drew the hero at the warp with last_frame_ptr,
    // and nothing has changed it since (no input yet): it must be one of
    // the hero's frames (D-08)
    ok = 0;
    for ( i = 0; i < HERO_NUM_FRAMES; i++ )
        if ( game_state.hero.animation.last_frame_ptr == frame_ptr( i ) )
            ok = 1;
    rt_case_begin( "U-hero-06" );
    rt_check( ok, 1 );
    rt_case_end();

    // U-hero-08: at game start the hero was at the initial screen's start
    // position; after a death it is at the current screen's (Screen02)
    rt_case_begin( "U-hero-08" );
    rt_check_eq16( start_x, S1_X * 256U, 1 );
    rt_check_eq16( start_y, S1_Y * 256U, 2 );
    hero_handle_hit();
    rt_check_eq16( HX, S2_X * 256U, 3 );
    rt_check_eq16( HY, S2_Y * 256U, 4 );
    rt_case_end();
}
#endif

static void run_scenario( void ) {
    switch ( state ) {

        case ST_WAIT_WARP:
            // the ENTER_SCREEN warp of Screen01 runs in the first iteration
            if ( game_state.current_screen == MAP_INITIAL_SCREEN )
                return;
#ifdef TEST_VARIANT_int_step
            cases_at_warp();
#endif
            phase = 0;
            release_keys();
            return;

        case ST_RELEASE:
            if ( ctrl != MOVE_NONE )
                return;		// keys not seen released yet
            if ( steady_dir != 0xFF && ! steady_seen && ! prev_steady && IS_HERO_STEADY( game_state.hero ) ) {
                // the steady branch ran in this iteration: the steady frame
                // of the last direction, and a redraw
                steady_seen = 1;
                chk( C05, game_state.hero.animation.last_frame_ptr == frame_ptr( steady_frame[ steady_dir ] ), 10 );
                chk( C05, GET_LOOP_FLAG( F_LOOP_REDRAW_HERO ), 11 );
                return;
            }
            if ( steady_seen ) {
                // set once: no redraw and no frame change while steady
                chk( C05, ! GET_LOOP_FLAG( F_LOOP_REDRAW_HERO ), 12 );
                chk( C05, game_state.hero.animation.last_frame_ptr == prev_lfp, 13 );
            }
            if ( current_time.frame != prev_frame )
                quiet++;
            if ( quiet < 4 )
                return;
            if ( steady_dir != 0xFF )
                chk( C05, steady_seen, 14 );
            phase_start();
            return;

        case ST_MOVE:
            // only moves with the phase's own keys count (after a direct
            // switch the old keys may still be seen for a frame)
            if ( ctrl != phase_ctrl || ! executed )
                return;
            if ( phases[ phase ].kind >= P_ITEM && item_grabbed[ phases[ phase ].kind - P_ITEM ] ) {
                next_phase();
                return;
            }
            if ( moved ) {
                still = 0;
#ifdef TEST_VARIANT_wide
                // more moves than any phase needs: a hero that wraps
                // around keeps moving; end the phase (its checks fail)
                if ( ++moves >= 40 ) {
                    phase_end();
                    next_phase();
                }
#endif
                return;
            }
            if ( ++still < STILL_N )
                return;
            phase_end();
            next_phase();
            return;

        default:
            return;
    }
}

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

void hero_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );

    // U-hero-08 (reported after the warp): the start position of the game
    start_x = HX;
    start_y = HY;
    state = ST_WAIT_WARP;
    snapshot();
}

void hero_user_game_loop( void ) {
    if ( state == ST_DONE )
        return;
    observe();
    run_scenario();
    snapshot();
}

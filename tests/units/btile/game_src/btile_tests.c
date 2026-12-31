////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "btile" (doc/testing/TEST-PLAN.md 6.9).
//
// U-btile-01 is an rt case run in USER_INIT (the tile-type map is a global
// that needs no game state; the first screen draw clears it afterwards).
// Variants map2bit and map8bit then run U-btile-02..05 as phases of the
// USER_GAME_LOOP hook, which reads what the previous iteration put on the
// screen (the hook runs before its own iteration's gfx_update), asks
// test.jds for keys through btile_keys and asks the flow rules of
// game_data/flow/Screen01.gdata for ENABLE_BTILE, DISABLE_BTILE and a
// redraw through user flags (a rule runs in the next iteration's
// check_flow_rules).
//
// Lockstep: the hook ends with a HALT, so every iteration starts in a new
// frame and runs each once-per-frame step (hero move, tile checks, btile
// animation) at most once: one iteration is one tick, and the hook counts
// ticks by counting its own calls. The animation schedule is not counted
// in ticks but in animation ticks, read from a clock btile, so it does not
// depend on how often the once-per-frame steps really run (#199).
//
// Checks go to per-case accumulators, reported through rt at the end.
// Variant nostate only triggers the rules of U-btile-06; its test.jds
// checks it.
//
// Expected values come from the game data (each btile under
// game_data/btiles/ gives its pixel rows as a formula, repeated here; the
// screen and Game.gdata give positions and colours) and the documented
// semantics (doc/design/DATAGEN.md), never from the engine code under test.
//
// The 128K builds are close to the point where home code that must stay
// below 0xC000 is pushed above it (B-16a): keep this code small.

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/btile.h"
#include "rage1/dataset.h"
#include "rage1/hero.h"
#include "rage1/map.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

// the variants exist to select the tile-type map (TEST-PLAN.md 6.9); map8bit
// gets the 8-bit map through its CRUMB
#if defined( TEST_VARIANT_map2bit ) && ! defined( BUILD_FEATURE_BTILE_2BIT_TYPE_MAP )
#error "variant map2bit must build the 2-bit tile-type map"
#endif
#if defined( TEST_VARIANT_map8bit ) && defined( BUILD_FEATURE_BTILE_2BIT_TYPE_MAP )
#error "variant map8bit must build the 8-bit tile-type map"
#endif

// keys (test.jds presses them)
#define K_RIGHT		8	// P
uint8_t btile_keys;

static uint16_t tick;			// hook calls (= ticks)

#ifndef TEST_VARIANT_nostate

////////////////////////////////////////////////////////////////////////////////
// expected values (game data)
////////////////////////////////////////////////////////////////////////////////

// common Game.gdata: GAME_AREA TOP=1 LEFT=1 BOTTOM=21 RIGHT=30,
// DEFAULT_BG_ATTR INK_CYAN | PAPER_BLACK
#define GA_TOP		1
#define GA_LEFT		1
#define GA_BOTTOM	21
#define GA_RIGHT	30
#define BG_ATTR		0x05

// tile types (doc/manual/07-SCREENS.md: DECORATION, OBSTACLE, HARMFUL)
#define TYPE_DECORATION	0
#define TYPE_OBSTACLE	1
#define TYPE_HARMFUL	3

// common Hero01.gdata: LIVES NUM_LIVES=3, HSTEP 2; common Hero.gdata: 16x16
#define NUM_LIVES	3
#define HSTEP		2
#define HERO_W		16

// game_data/map/Screen01.gdata
#define START_X		24	// HERO STARTUP_XPOS/YPOS
#define START_Y		24
#define BT_CLIPREF	0	// screen btile table entries (order of the lines)
#define BT_A3		3
#define BT_D1		6
#define BT_O1		7
#define BT_CLK		9	// after H1
#define CLIPREF_ROW	12
#define CLIPREF_COL	12
#define A_ROW		6	// A1..A6: row 6, cols 20, 22, 24, 26, 28, 30
#define A1_COL		20
#define A2_COL		22
#define A3_COL		24
#define A4_COL		26
#define A5_COL		28
#define A6_COL		30
#define D1_ROW		4
#define D1_COL		24
#define O1_ROW		10
#define O1_COL		16
#define O1_X0		( O1_COL * 8 )	// 128
#define O1_X1		( O1_X0 + 15 )	// 143
#define WALK_X		( O1_X0 - 32 )	// where the hero starts walking right
#define H1_ROW		16	// HARMFUL directive
#define H1_COL		6
#define HD_ROW		16	// SCREEN_DATA line 15, cell 11, + GAME_AREA TOP/LEFT
#define HD_COL		12

// animation (Screen01.gdata A1..A5): ANIMATION_DELAY 4, SEQUENCE_DELAY 7.
// doc/design/DATAGEN.md: each frame of the sequence is shown ANIMATION_DELAY
// frames, and a run of the sequence starts SEQUENCE_DELAY frames after the
// previous one ended, so the last frame stays ANIMATION_DELAY +
// SEQUENCE_DELAY; one period of First (frames 0, 1, 2) is 3 * A + S.
// The unit is the animation tick (one run of animate_btiles), counted with
// the clock btile Clk, whose first frame lasts CLK_DELAY ticks: its frame
// delay counter starts at CLK_DELAY at each screen draw and goes down by
// one per tick, so CLK_DELAY - counter is the number of ticks since the
// draw (the test never runs that long between draws).
#define ANIM_A		4
#define ANIM_S		7
#define PERIOD		( 3 * ANIM_A + ANIM_S )
#define CLK_DELAY	250

// pixel rows and attributes (game_data/btiles/*.gdata). Pixel row k of:
// Clip3 cell n: ( n << 4 ) | ( k + 1 ); Anim/Anim2 frame f:
// ( 0x10 << f ) | ( k + 1 ); Block2 cell n: ( n << 6 ) | 0x20 | k;
// Stat1: 0x50 | k. cell_is() takes them as ( base | k ) + add.
static const uint8_t clip_attr[ 9 ] = {
    0x39,	// INK_BLUE | PAPER_WHITE
    0x3A,	// INK_RED | PAPER_WHITE
    0x3B,	// INK_MAGENTA | PAPER_WHITE
    0x04,	// INK_GREEN | PAPER_BLACK
    0x0D,	// INK_CYAN | PAPER_BLUE
    0x0E,	// INK_YELLOW | PAPER_BLUE
    0x17,	// INK_WHITE | PAPER_RED
    0x30,	// INK_BLACK | PAPER_YELLOW
    0x67,	// INK_WHITE | PAPER_GREEN | BRIGHT
};
static const uint8_t anim_attr[ 4 ] = {
    0x0F,	// INK_WHITE | PAPER_BLUE
    0x16,	// INK_YELLOW | PAPER_RED
    0x1C,	// INK_GREEN | PAPER_MAGENTA
    0x28,	// INK_BLACK | PAPER_CYAN
};
static const uint8_t block_attr[ 4 ] = {
    0x32,	// INK_RED | PAPER_YELLOW
    0x31,	// INK_BLUE | PAPER_YELLOW
    0x30,	// INK_BLACK | PAPER_YELLOW
    0x33,	// INK_MAGENTA | PAPER_YELLOW
};
#define STAT_ATTR		0x1F	// INK_WHITE | PAPER_MAGENTA

// a phase that waits for something fails after this many ticks
#define TIMEOUT		100

////////////////////////////////////////////////////////////////////////////////
// per-case accounting: checks go to the case in cc
////////////////////////////////////////////////////////////////////////////////

enum { C02, C03, C03S, C03F, C04, C05, NCASES };
static const char * const case_id[ NCASES ] = {
    "U-btile-02", "U-btile-03", "U-btile-03-seq", "U-btile-03-first", "U-btile-04", "U-btile-05"
};
static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];
static uint8_t cc;

static void chk16( uint16_t got, uint16_t want, uint8_t check_no ) {
    if ( got == want )
        return;
    if ( ! acc[ cc ].fails ) {
        acc[ cc ].check = check_no;
        acc[ cc ].got = got;
        acc[ cc ].want = want;
    }
    if ( acc[ cc ].fails < 255 )
        acc[ cc ].fails++;
}

static void chk( uint8_t cond, uint8_t check_no ) {
    chk16( cond ? 1 : 0, 1, check_no );
}

////////////////////////////////////////////////////////////////////////////////
// U-btile-01 (rt, USER_INIT): tile-type map get/set over all 768 cells
////////////////////////////////////////////////////////////////////////////////

#ifdef BUILD_FEATURE_BTILE_2BIT_TYPE_MAP
#define TMASK		0x03	// 2 bits per cell
#else
#define TMASK		0xFF	// 1 byte per cell
#endif

// a value for every cell (all four in 2-bit mode); pattern 1 is the
// complement of pattern 0, so every cell changes between the two; pattern 2
// is TT_DECORATION everywhere
static uint8_t pattern( uint8_t r, uint8_t c, uint8_t p ) {
    uint8_t v = ( r * 37 + c * 11 + 5 ) & TMASK;
    if ( p == 2 )
        return TYPE_DECORATION;
    return p ? v ^ TMASK : v;
}

// set (when set) and get cell (r, c); mode 0: btile_set/get_tile_type
// (2-bit map only), mode 1: the macros
static uint8_t map_access( uint8_t mode, uint8_t r, uint8_t c, uint8_t set, uint8_t v ) {
#ifdef BUILD_FEATURE_BTILE_2BIT_TYPE_MAP
    if ( ! mode ) {
        if ( set )
            btile_set_tile_type( r, c, v );
        return btile_get_tile_type( r, c );
    }
#else
    (void) mode;
#endif
    if ( set )
        SET_TILE_TYPE_AT( r, c, v );
    return GET_TILE_TYPE_AT( r, c );
}

// the number of cells that do not hold pattern p
static uint16_t map_bad( uint8_t mode, uint8_t p ) {
    uint8_t r, c;
    uint16_t bad = 0;
    for ( r = 0; r < 24; r++ )
        for ( c = 0; c < 32; c++ )
            if ( map_access( mode, r, c, 0, 0 ) != pattern( r, c, p ) )
                bad++;
    return bad;
}

static void case_01_mode( uint8_t mode, uint8_t check_no ) {
    uint8_t r, c;

    // forward, then every cell holds its own value: setting a cell never
    // changed one set before it
    for ( r = 0; r < 24; r++ )
        for ( c = 0; c < 32; c++ )
            map_access( mode, r, c, 1, pattern( r, c, 0 ) );
    rt_check_eq16( map_bad( mode, 0 ), 0, check_no );

    // backward with the complement: nor one set after it
    r = 24;
    while ( r-- ) {
        c = 32;
        while ( c-- )
            map_access( mode, r, c, 1, pattern( r, c, 1 ) );
    }
    rt_check_eq16( map_bad( mode, 1 ), 0, check_no + 1 );

    // btile_clear_type_all_screen() sets every cell to TT_DECORATION
    btile_clear_type_all_screen();
    rt_check_eq16( map_bad( mode, 2 ), 0, check_no + 2 );
}

static void case_01( void ) {
    rt_case_begin( "U-btile-01" );
#ifdef BUILD_FEATURE_BTILE_2BIT_TYPE_MAP
    case_01_mode( 0, 1 );
#endif
    case_01_mode( 1, 4 );
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// screen helpers
////////////////////////////////////////////////////////////////////////////////

// ULA address of pixel row k of cell (r, c); of its attribute
static uint8_t *pix_addr( uint8_t r, uint8_t c, uint8_t k ) {
    return (uint8_t *) ( 0x4000 + ( ( r & 0x18 ) << 8 ) + ( k << 8 ) + ( ( r & 7 ) << 5 ) + c );
}

static uint8_t *attr_addr( uint8_t r, uint8_t c ) {
    return (uint8_t *) ( 0x5800 + r * 32 + c );
}

// 1 if cell (r, c) shows pixel rows ( base | k ) + add with attribute attr;
// attr BG_ATTR (no btile cell has it) means the background: no pixels
static uint8_t cell_is( uint8_t r, uint8_t c, uint8_t base, uint8_t add, uint8_t attr ) {
    uint8_t k;
    for ( k = 0; k < 8; k++ )
        if ( *pix_addr( r, c, k ) != ( attr == BG_ATTR ? 0 : ( base | k ) + add ) )
            return 0;
    return *attr_addr( r, c ) == attr;
}

#define cell_blank( r, c )	cell_is( ( r ), ( c ), 0, 0, BG_ATTR )

#define BLANK		0xFF
#define UNKNOWN		0xFE

// which frame of Anim/Anim2 cell (r, c) shows: 0..3, BLANK or UNKNOWN
static uint8_t anim_frame( uint8_t r, uint8_t c ) {
    uint8_t f;
    if ( cell_blank( r, c ) )
        return BLANK;
    for ( f = 0; f < 4; f++ )
        if ( cell_is( r, c, 0x10 << f, 1, anim_attr[ f ] ) )
            return f;
    return UNKNOWN;
}

// the number of O1's 2x2 cells that: with type 0xFF, do not show Block2
// (shown) or are not blank (! shown); else, have another tile type
static uint8_t o1_bad( uint8_t shown, uint8_t type ) {
    uint8_t n, r, c, bad = 0;
    for ( n = 0; n < 4; n++ ) {
        r = O1_ROW + ( n >> 1 );
        c = O1_COL + ( n & 1 );
        if ( type != 0xFF ) {
            if ( GET_TILE_TYPE_AT( r, c ) != type )
                bad++;
        } else if ( ! ( shown ? cell_is( r, c, ( n << 6 ) | 0x20, 0, block_attr[ n ] ) : cell_blank( r, c ) ) ) {
            bad++;
        }
    }
    return bad;
}

// the F_BTILE_ACTIVE state of screen btile i (2 when it has no state)
static uint8_t btile_active( uint8_t i ) {
    uint8_t s = game_state.current_screen_ptr->btile_data.btiles_pos[ i ].state_index;
    if ( s == ASSET_NO_STATE )
        return 2;
    return IS_BTILE_ACTIVE( game_state.current_screen_asset_state_table_ptr[ s ].asset_state ) ? 1 : 0;
}

#define HXI		( game_state.hero.position.x.part.integer )
#define HYI		( game_state.hero.position.y.part.integer )
#define LIVES		( game_state.hero.health.num_lives )

static void place_hero( uint8_t x, uint8_t y ) {
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

////////////////////////////////////////////////////////////////////////////////
// phases
////////////////////////////////////////////////////////////////////////////////

enum {
    ST_START,
    ST_03_RUN, ST_03_DIS, ST_03_OFF, ST_03_WAIT1, ST_03_WARP, ST_03_AFTER,
    ST_02_DRAW, ST_02_SHOW, ST_02_REMOVED,
    ST_04_D1, ST_04_D1_SHOW, ST_04_O1_OFF, ST_04_O1_OFF_SHOW, ST_04_WALK1,
    ST_04_O1_ON, ST_04_O1_ON_SHOW, ST_04_WALK2,
    ST_05_H1, ST_05_HD,
    ST_DONE
};

static uint8_t state;
static uint16_t t_state;		// tick the current state began

static void go( uint8_t s ) {
    state = s;
    t_state = tick;
}

#define SINCE		( tick - t_state )

// 1 (and a failed check) when the current state has waited too long
static uint8_t timed_out( uint8_t check_no ) {
    if ( SINCE <= TIMEOUT )
        return 0;
    chk( 0, check_no );
    return 1;
}

////////////////////////////////////////////////////////////////////////////////
// U-btile-03: animated btiles
////////////////////////////////////////////////////////////////////////////////

// A1 (sequence First = 0, 1, 2) is checked against the documented schedule
// in animation ticks since the last draw (k): frame 0 for ANIM_A ticks,
// 1 for ANIM_A, 2 for ANIM_A + ANIM_S, then again from 0
static struct animation_data_s *clk;	// the clock's animation state
static uint8_t k, k_prev;		// ticks since the draw, now and before
static uint16_t a1_t0;			// first tick that shows the redrawn screen
static uint8_t a1, a1_prev;		// A1 in this tick, in the previous one

static void a1_track( void ) {
    uint8_t o = k % PERIOD;
    // at most one animation tick per iteration
    chk( (uint8_t) ( k - k_prev ) <= 1, 1 );
    chk16( a1, o < ANIM_A ? 0 : ( o < 2 * ANIM_A ? 1 : 2 ), 4 );
}

// i = 0: A2 (Anim's second sequence, Second = 0, 3: U-btile-03-seq);
// i = 1: A5 (Anim2's only sequence, Late = 2, 3: U-btile-03-first).
// From the first draw on each shows only the frames of its sequence, the
// first one first, then alternating.
static uint8_t seq_prev[ 2 ];

static void seq_track( uint8_t i, uint8_t first ) {
    uint8_t f = anim_frame( A_ROW, i ? A5_COL : A2_COL );
    uint8_t f0 = ( i ? 2 : 0 );		// the second frame is 3 in both
    cc = ( i ? C03F : C03S );
    if ( first ) {
        // the first frame shown is the sequence's first frame
        chk16( f, f0, 1 );
    } else if ( f != f0 && f != 3 ) {
        // a frame of the sequence
        chk16( f, f0, 2 );
    } else if ( f != seq_prev[ i ] ) {
        // the next frame of the sequence
        chk16( f, seq_prev[ i ] == f0 ? 3 : f0, 3 );
    }
    seq_prev[ i ] = f;
    cc = C03;
}

static void phase_03( void ) {
    uint8_t a3 = anim_frame( A_ROW, A3_COL );

    cc = C03;
    a1 = anim_frame( A_ROW, A1_COL );
    k_prev = k;
    k = CLK_DELAY - clk->current.frame_delay_counter;
    // A4 is inactive: never drawn, never animated
    chk16( anim_frame( A_ROW, A4_COL ), BLANK, 6 );

    switch ( state ) {
        case ST_03_RUN:
            a1_track();
            seq_track( 0, 0 );
            seq_track( 1, 0 );
            // A3 is A1 with state, active: the same frames
            chk16( a3, a1, 5 );
            if ( k >= 2 * PERIOD ) {
                SET_USER_FLAG( 0x10 );	// DISABLE_BTILE A3
                go( ST_03_DIS );
            }
            break;

        case ST_03_DIS:
            // the rule ran in this iteration: A3 inactive
            a1_track();
            chk16( btile_active( BT_A3 ), 0, 7 );
            go( ST_03_OFF );
            break;

        case ST_03_OFF:
            // removed, and no longer animated, for more than a period
            a1_track();
            chk16( a3, BLANK, 8 );
            if ( SINCE > PERIOD + ANIM_A )
                go( ST_03_WAIT1 );
            break;

        case ST_03_WAIT1:
            // redraw just after a change to frame 1: if the animation did not
            // restart, the next change would be to frame 2
            a1_track();
            if ( a1 == 1 && a1_prev != 1 ) {
                SET_USER_FLAG( 0x01 );	// warp to the same screen
                go( ST_03_WARP );
            } else if ( timed_out( 9 ) ) {
                go( ST_02_DRAW );
            }
            break;

        case ST_03_WARP:
            // the rule ran (warp, redraw) in this iteration; the screen
            // shown is still the old one; the new one shows from the next
            chk( ! GET_USER_FLAG( 0x01 ), 10 );
            a1_t0 = tick + 1;
            go( ST_03_AFTER );
            break;

        case ST_03_AFTER:
            if ( tick == a1_t0 ) {
                // the redraw restarts the animation: the first frame
                // again, at most one tick since the draw
                chk16( a1, 0, 11 );
                chk( k <= 1, 2 );
                break;
            }
            a1_track();
            if ( k > PERIOD + ANIM_A || timed_out( 12 ) )
                go( ST_02_DRAW );
            break;
    }
    a1_prev = a1;
}

////////////////////////////////////////////////////////////////////////////////
// U-btile-02: btile_draw clipping at each game-area edge, btile_remove
////////////////////////////////////////////////////////////////////////////////

// Clip3 (3x3) across the top, bottom, left and right edges and the
// bottom-right corner of the game area, and once inside it (removed later)
#define NCLIP		6
static const uint8_t clip_row[ NCLIP ] = { 0, 20, 8, 8, 20, CLIPREF_ROW };
static const uint8_t clip_col[ NCLIP ] = { 20, 20, 0, 29, 29, CLIPREF_COL };
#define CLIP_INSIDE	5

static struct btile_s *clip3;

// every cell of every copy. what 0: the tile type, TT_OBSTACLE inside the
// game area and TT_DECORATION (nothing is placed there) outside; what 1:
// the screen, Clip3's cell inside and not Clip3's cell (clipped) outside.
// Checks check_no (outside) and check_no + 1 (inside).
static void clip_check( uint8_t what, uint8_t check_no ) {
    uint8_t i, n, r, c, in;
    for ( i = 0; i < NCLIP; i++ )
        for ( n = 0; n < 9; n++ ) {
            r = clip_row[ i ] + n / 3;
            c = clip_col[ i ] + n % 3;
            in = ( r >= GA_TOP && r <= GA_BOTTOM && c >= GA_LEFT && c <= GA_RIGHT );
            if ( what )
                chk16( cell_is( r, c, n << 4, 1, clip_attr[ n ] ), in, check_no + in );
            else
                chk16( GET_TILE_TYPE_AT( r, c ), in ? TYPE_OBSTACLE : TYPE_DECORATION, check_no + in );
        }
}

static void phase_02( void ) {
    uint8_t i, n;
    struct btile_pos_s *p;

    cc = C02;
    switch ( state ) {
        case ST_02_DRAW:
            // Clip3 through the screen's ClipRef entry (inactive, never drawn)
            p = &game_state.current_screen_ptr->btile_data.btiles_pos[ BT_CLIPREF ];
            chk( p->row == CLIPREF_ROW && p->col == CLIPREF_COL, 1 );
            clip3 = dataset_get_banked_btile_ptr( p->btile_id );
            for ( i = 0; i < NCLIP; i++ )
                btile_draw( clip_row[ i ], clip_col[ i ], clip3, TT_OBSTACLE, &game_area );
            // the tile types change at once
            clip_check( 0, 2 );
            go( ST_02_SHOW );
            break;

        case ST_02_SHOW:
            // drawn by the previous iteration's update
            clip_check( 1, 4 );
            // remove the copy inside the game area: TT_DECORATION at once
            btile_remove( CLIPREF_ROW, CLIPREF_COL, clip3 );
            for ( n = 0; n < 9; n++ )
                chk16( GET_TILE_TYPE_AT( CLIPREF_ROW + n / 3, CLIPREF_COL + n % 3 ), TYPE_DECORATION, 6 );
            go( ST_02_REMOVED );
            break;

        case ST_02_REMOVED:
            // the background is back: DEFAULT_BG_ATTR, no pixels
            for ( n = 0; n < 9; n++ )
                chk( cell_blank( CLIPREF_ROW + n / 3, CLIPREF_COL + n % 3 ), 7 );
            go( ST_04_D1 );
            break;
    }
}

////////////////////////////////////////////////////////////////////////////////
// U-btile-04: ENABLE_BTILE / DISABLE_BTILE on stateful btiles
////////////////////////////////////////////////////////////////////////////////

static uint8_t still;			// ticks without hero movement
static uint8_t prev_x;

// at the start: O1 drawn, active, an obstacle; D1 not drawn, inactive
static void check_04_initial( void ) {
    struct btile_pos_s *p = game_state.current_screen_ptr->btile_data.btiles_pos;
    cc = C04;
    chk( p[ BT_D1 ].row == D1_ROW && p[ BT_D1 ].col == D1_COL && p[ BT_O1 ].row == O1_ROW &&
        p[ BT_O1 ].col == O1_COL && p[ BT_A3 ].row == A_ROW && p[ BT_A3 ].col == A3_COL, 1 );
    chk16( btile_active( BT_D1 ), 0, 2 );
    chk( cell_blank( D1_ROW, D1_COL ), 3 );
    chk16( btile_active( BT_O1 ), 1, 4 );
    chk16( o1_bad( 1, 0xFF ), 0, 5 );
    chk16( o1_bad( 0, TYPE_OBSTACLE ), 0, 6 );
}

static void walk_right( void ) {
    place_hero( WALK_X, O1_ROW * 8 );
    prev_x = WALK_X;
    still = 0;
    btile_keys = K_RIGHT;
}

static void phase_04( void ) {
    cc = C04;
    switch ( state ) {
        case ST_04_D1:
            SET_USER_FLAG( 0x02 );	// ENABLE_BTILE D1
            go( ST_04_D1_SHOW );
            break;

        case ST_04_D1_SHOW:
            // the rule ran in this iteration: active; drawn in the next
            if ( SINCE == 1 ) {
                chk16( btile_active( BT_D1 ), 1, 7 );
                break;
            }
            chk( cell_is( D1_ROW, D1_COL, 0x50, 0, STAT_ATTR ), 8 );
            // U-btile-03-first: A6, enabled by the same rule, shows the
            // first frame of its sequence (Late = 2, 3)
            cc = C03F;
            chk16( anim_frame( A_ROW, A6_COL ), 2, 5 );
            cc = C04;
            SET_USER_FLAG( 0x04 );	// DISABLE_BTILE O1
            go( ST_04_O1_OFF );
            break;

        case ST_04_O1_OFF:
            // inactive, and no longer an obstacle
            chk16( btile_active( BT_O1 ), 0, 9 );
            chk16( o1_bad( 0, TYPE_DECORATION ), 0, 10 );
            go( ST_04_O1_OFF_SHOW );
            break;

        case ST_04_O1_OFF_SHOW:
            // removed: the background is back
            chk16( o1_bad( 0, 0xFF ), 0, 11 );
            // walk right through it, from the left of it on its rows
            walk_right();
            go( ST_04_WALK1 );
            break;

        case ST_04_WALK1:
            // the hero passes O1: reaches its right side
            if ( HXI > O1_X1 || timed_out( 12 ) ) {
                btile_keys = 0;
                go( ST_04_O1_ON );
            }
            break;

        case ST_04_O1_ON:
            SET_USER_FLAG( 0x08 );	// ENABLE_BTILE O1
            go( ST_04_O1_ON_SHOW );
            break;

        case ST_04_O1_ON_SHOW:
            if ( SINCE == 1 ) {
                // the rule ran in this iteration: active, an obstacle again
                chk16( btile_active( BT_O1 ), 1, 13 );
                chk16( o1_bad( 0, TYPE_OBSTACLE ), 0, 14 );
                break;
            }
            // drawn again; walk right into it from the same place
            chk16( o1_bad( 1, 0xFF ), 0, 15 );
            walk_right();
            go( ST_04_WALK2 );
            break;

        case ST_04_WALK2:
            // never on O1
            chk( HXI + HERO_W <= O1_X0, 16 );
            // blocked: the hero has moved, then stops left of O1, less
            // than a step from it
            if ( HXI != prev_x ) {
                still = 0;
            } else if ( HXI != WALK_X && ++still == 8 ) {
                chk( O1_X0 - ( HXI + HERO_W ) < HSTEP, 17 );
                btile_keys = 0;
                go( ST_05_H1 );
                break;
            }
            prev_x = HXI;
            if ( timed_out( 18 ) ) {
                btile_keys = 0;
                go( ST_05_H1 );
            }
            break;
    }
}

////////////////////////////////////////////////////////////////////////////////
// U-btile-05: HARMFUL from the directive and from SCREEN_DATA
////////////////////////////////////////////////////////////////////////////////

static uint8_t placed;

static void phase_05( void ) {
    uint8_t h1 = ( state == ST_05_H1 );
    uint8_t lives_before = ( h1 ? NUM_LIVES : NUM_LIVES - 1 );

    cc = C05;
    if ( ! placed ) {
        // no damage before (the hero never stood on a harmful cell)
        chk16( LIVES, lives_before, 3 );
        // the hero's top left cell on the harmful cell
        place_hero( ( h1 ? H1_COL : HD_COL ) * 8, ( h1 ? H1_ROW : HD_ROW ) * 8 );
        placed = 1;
        return;
    }
    if ( LIVES == lives_before && ! timed_out( 4 ) )
        return;
    // one hit: a life less, E_HERO_DIED, back at the start position
    chk16( LIVES, lives_before - 1, 5 );
    chk( GET_GAME_EVENT( E_HERO_DIED ), 6 );
    chk16( HXI, START_X, 7 );
    chk16( HYI, START_Y, 8 );
    placed = 0;
    go( h1 ? ST_05_HD : ST_DONE );
}

////////////////////////////////////////////////////////////////////////////////
// start and report
////////////////////////////////////////////////////////////////////////////////

// the screen drawn in the first iteration: the first frame of each animated
// btile, the initial state of the stateful and harmful btiles
static void check_start( void ) {
    uint8_t i;
    struct animated_btile_s *ab = game_state.current_screen_ptr->animated_btile_data.btiles;

    cc = C03;
    // the clock: the animated btile at Clk's entry
    for ( i = 0; i < game_state.current_screen_ptr->animated_btile_data.num_btiles; i++ )
        if ( ab[ i ].btile_pos_id == BT_CLK )
            break;
    chk( i < game_state.current_screen_ptr->animated_btile_data.num_btiles, 3 );
    clk = &ab[ i ].anim;
    k = CLK_DELAY - clk->current.frame_delay_counter;
    chk( k <= 1, 2 );
    a1 = anim_frame( A_ROW, A1_COL );
    chk16( a1, 0, 14 );
    chk16( anim_frame( A_ROW, A3_COL ), 0, 14 );
    chk16( anim_frame( A_ROW, A4_COL ), BLANK, 6 );
    seq_track( 0, 1 );
    seq_track( 1, 1 );
    // A6 (Anim2, Late, inactive) is not drawn until ENABLE_BTILE
    cc = C03F;
    chk16( anim_frame( A_ROW, A6_COL ), BLANK, 4 );
    a1_prev = a1;
    check_04_initial();
    // both harmful cells have the HARMFUL type in the tile-type map
    cc = C05;
    chk16( GET_TILE_TYPE_AT( H1_ROW, H1_COL ), TYPE_HARMFUL, 1 );
    chk16( GET_TILE_TYPE_AT( HD_ROW, HD_COL ), TYPE_HARMFUL, 2 );
}

static void report_all( void ) {
    uint8_t c, i;
    btile_keys = 0;
    for ( c = 0; c < NCASES; c++ ) {
        rt_case_begin( case_id[ c ] );
        if ( acc[ c ].fails ) {
            rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
            for ( i = 1; i < acc[ c ].fails; i++ )
                rt_check( 0, acc[ c ].check );
        }
        rt_case_end();
    }
    rt_done();
}

#endif // ! TEST_VARIANT_nostate

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

void btile_user_init( void ) {
#ifndef TEST_VARIANT_nostate
    case_01();
#endif
}

void btile_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
}

#ifdef TEST_VARIANT_nostate
// U-btile-06 (test.jds watches the writes): ENABLE_BTILE, then
// DISABLE_BTILE on the stateless btile N1, then the end
void btile_user_game_loop( void ) {
    if ( tick == 0xFFFF )
        return;
    tick++;
    if ( tick == 3 )
        SET_USER_FLAG( 0x02 );
    else if ( tick == 5 )
        SET_USER_FLAG( 0x04 );
    else if ( tick == 7 ) {
        tick = 0xFFFF;
        rt_done();
        return;
    }
    intrinsic_halt();
}
#else
void btile_user_game_loop( void ) {
    if ( state == ST_DONE )
        return;

    tick++;

    if ( state == ST_START ) {
        // the first iteration draws the screen (F_GAME_START) after this
        // hook: it shows from the second one on
        if ( tick == 2 ) {
            check_start();
            go( ST_03_RUN );
        }
    } else if ( state < ST_02_DRAW ) {
        phase_03();
    } else if ( state < ST_04_D1 ) {
        phase_02();
    } else if ( state < ST_05_H1 ) {
        phase_04();
    } else {
        phase_05();
    }

    if ( state == ST_DONE ) {
        report_all();
        return;
    }

    // lockstep: the next iteration starts in a new frame
    intrinsic_halt();
}
#endif

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "map" (doc/testing/TEST-PLAN.md 6.8).
//
// The guest drives the scenarios from its USER_GAME_LOOP hook: it runs a
// list of phases, puts the hero where a phase needs it
// (hero_set_position_x/y and a redraw, as the warp code does), and asks the
// flow rules of game_data/flow/ for screen changes and state changes
// through user flags (a warp asked from the hook itself was lost before
// #220, TEST-PLAN.md D-03). Every rule of interest calls the custom action
// map_trace(code), which records the code; the hook takes the codes of its
// iteration (the flow rules run before it) and clears the buffer, so each
// iteration sees exactly the rules that ran in it. A screen is recognised
// by the code of its ENTER_SCREEN rule, i.e. by the flow data the engine
// switched to.
//
// The hook ends with a HALT, so every iteration starts in a new frame
// (waits are counted in iterations). Screen contents are read from screen
// memory one iteration after the screen was drawn (the redraw is at the end
// of the iteration). Checks go to per-case accumulators reported through rt
// at the end; a case also checks that all its parts ran (check 99).
//
// Expected values come from the game data (game_data/, the common game) and
// the documented semantics (doc/DATAGEN.md: SCREEN, HOTZONE, BACKGROUND,
// TITLE, WARP_TO_SCREEN with omitted DEST_HERO_X/Y keeping the hero's
// coordinate, flow rule moments; TEST-PLAN.md 6.8), never from the engine
// code under test. Pixel rows below are the btiles' PIXELS lines, one bit
// per "##"/"..", MSB first; attributes are the arch/spectrum.h INK_*,
// PAPER_* (ink << 3) and BRIGHT (0x40) values of their ATTR lines.
//
// The code is kept small: on 128K JSP the home code of the engine and this
// program must leave the engine's LOWMEM symbols below 0xC000 (B-02).

#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <intrinsic.h>
#include <alloc/malloc.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/enemy.h"
#include "rage1/map.h"
#include "rage1/gfx.h"
#include "rage1/btile.h"
#include "rage1/screen.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// trace (custom action, game_data/flow/*.gdata)
////////////////////////////////////////////////////////////////////////////////

#define TRACE_MAX	16
static uint8_t trace[ TRACE_MAX ], ntrace;	// filled by the rules
static uint8_t tr[ TRACE_MAX ], ntr;		// this iteration's codes

void map_trace( uint8_t param ) {
    if ( ntrace < TRACE_MAX )
        trace[ ntrace++ ] = param;
}

static uint8_t seen( uint8_t code ) {
    return memchr( tr, code, ntr ) != NULL;
}

// rule codes (game_data/flow/Map.gdata, variants/lost_warp/game_data/flow)
#define T_ENTER1	0x10
#define T_EXIT1		0x11
#define T_LOOP1		0x12
#define T_ENTER2	0x20
#define T_LOOP2		0x22
#define T_ENTER3	0x30
#define T_FLAG3		0x33
#define T_PZ		0x70
#define T_SZ		0x71
#define T_TZ		0x72
#define T_ENTER4	0x44
#define T_ENTER5	0x55
#define T_ENTER6	0x66
#define T_EXIT6		0x61

// user flags the rules react to
#define U_LEAVE		0x01	// Screen01 -> Screen02 (64,64); 02, 03 -> 01 (24,24)
#define U_TO3		0x02	// Screen01 -> Screen03 (120,120)
#define U_SZ_ON		0x04
#define U_SZ_OFF	0x08
#define U_STATE3	0x10	// Screen03: screen flag 0x01, Door and E3 off
#define U_TO5		0x20	// lost_warp: Screen01 -> Screen05
#define U_TO6		0x40	// lost_warp: Screen01 -> Screen06 -> Screen02

////////////////////////////////////////////////////////////////////////////////
// expected values (game data)
////////////////////////////////////////////////////////////////////////////////

// hero start on Screen01 (the initial screen; Screen00, the first defined
// screen, starts at (200,40))
#define S1_X		24
#define S1_Y		24

// DEFAULT_BG_ATTR INK_CYAN | PAPER_BLACK (common Game.gdata)
#define BG_ATTR		0x05
static const uint8_t blank_pix[ 8 ] = { 0, 0, 0, 0, 0, 0, 0, 0 };
// HomeTile: INK_MAGENTA | PAPER_YELLOW
#define HOME_ATTR	0x33
static const uint8_t home_pix[ 8 ] = { 0x80, 0x40, 0x20, 0x10, 0x08, 0x04, 0x02, 0x01 };

#ifdef TEST_VARIANT_base
// Wall1x1 (common): INK_RED | PAPER_WHITE
#define WALL_ATTR	0x3A
static const uint8_t wall_pix[ 8 ] = { 0x00, 0x77, 0x77, 0x77, 0x00, 0xDD, 0xDD, 0xDD };
// Gem: INK_YELLOW | PAPER_BLACK | BRIGHT
#define GEM_ATTR	0x46
static const uint8_t gem_pix[ 8 ] = { 0x10, 0x38, 0x7C, 0xFE, 0x7C, 0x38, 0x10, 0x00 };
// Pill: INK_GREEN | PAPER_BLACK
#define PILL_ATTR	0x04
static const uint8_t pill_pix[ 8 ] = { 0x00, 0x38, 0x7C, 0x7C, 0x7C, 0x38, 0x00, 0x00 };
// Big, top-left cell: INK_GREEN | PAPER_BLACK | BRIGHT
#define BIG_ATTR	0x44
static const uint8_t big_tl_pix[ 8 ] = { 0xFF, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80 };
// Dot (background): INK_WHITE | PAPER_BLACK, one pixel in row 3
#define DOT_ATTR	0x07
static const uint8_t dot_pix[ 8 ] = { 0x00, 0x00, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00 };

// Screen03: BACKGROUND rows 1-6, cols 1-30; TITLE "MAP SCREEN 03" in
// TITLE_AREA (row 22 from col 8, game_config.extra); the title is printed
// with the ROM font (SP1_IFLAG_OVERWRITE_TILES maps character codes to the
// ROM character set at 0x3C00)
#define BG_TOP		1
#define BG_BOTTOM	6
#define BG_LEFT		1
#define BG_RIGHT	30
#define BG_CELLS	( ( BG_BOTTOM - BG_TOP + 1 ) * ( BG_RIGHT - BG_LEFT + 1 ) )
#define TITLE_ROW	22
#define TITLE_COL	8
#define TITLE_LEN	13
#define ROM_GLYPH( ch )	( (const uint8_t *) ( 0x3C00 + ( ch ) * 8 ) )

// the only item (Gem, item number 0): item id 2^0
#define GEM_ID		0x0001

// U-map-01: hero placed on each warp hotzone (Screen01, rows 4-5) and the
// position expected on Screen02: explicit (136,72); keep X (Y 88); keep Y
// (X 40); keep both
static const uint8_t w_place[ 4 ][ 2 ] = { { 80, 32 }, { 112, 32 }, { 144, 32 }, { 176, 32 } };
static const uint8_t w_dest[ 4 ][ 2 ] = { { 136, 72 }, { 112, 88 }, { 40, 32 }, { 176, 32 } };

// U-map-02: the rules of the switch iteration and of the next one
static const uint8_t trace_switch[ 3 ] = { T_LOOP1, T_EXIT1, T_ENTER2 };
static const uint8_t trace_after[ 1 ] = { T_LOOP2 };

// U-map-04
#define PINGPONG	1000
#endif // TEST_VARIANT_base

// a wait fails after this many iterations
#define TIMEOUT		50

////////////////////////////////////////////////////////////////////////////////
// keys (test.jds presses them) and per-case accounting
////////////////////////////////////////////////////////////////////////////////

#define K_FIRE		16	// SPACE

uint8_t map_keys;

// the cases of each variant, in report order, with the number of parts
// each must complete
#ifdef TEST_VARIANT_base
enum { C01, C02, C04, C05, C06, C06S, C07, C08, NCASES };
static const char * const case_id[ NCASES ] = { "U-map-01", "U-map-02", "U-map-04", "U-map-05",
    "U-map-06", "U-map-06-static", "U-map-07", "U-map-08" };
static const uint8_t case_parts[ NCASES ] = { 4, 1, 1, 1, 8, 1, 1, 2 };
#endif
#ifdef TEST_VARIANT_lost_warp
enum { C03, C03X, NCASES };
static const char * const case_id[ NCASES ] = { "U-map-03", "U-map-03-exit" };
static const uint8_t case_parts[ NCASES ] = { 2, 1 };
#endif
#ifdef TEST_VARIANT_home_btile
enum { C08H, NCASES };
static const char * const case_id[ NCASES ] = { "U-map-08-home" };
static const uint8_t case_parts[ NCASES ] = { 1 };
#endif

static struct acc_s {
    uint8_t fails, check, parts;
    uint16_t got, want;
} acc[ NCASES ];

static uint8_t cc;	// the case the checks go to

static void chk16( uint16_t got, uint16_t want, uint8_t check_no ) __z88dk_callee {
    struct acc_s *a;
    if ( got == want )
        return;
    a = &acc[ cc ];
    if ( ! a->fails ) {
        a->check = check_no;
        a->got = got;
        a->want = want;
    }
    if ( a->fails < 255 )
        a->fails++;
}

static void chk( uint8_t cond, uint8_t check_no ) __z88dk_callee {
    chk16( cond ? 1 : 0, 1, check_no );
}

////////////////////////////////////////////////////////////////////////////////
// helpers
////////////////////////////////////////////////////////////////////////////////

#define HXI		( game_state.hero.position.x.part.integer )
#define HYI		( game_state.hero.position.y.part.integer )

static void place_hero( uint8_t x, uint8_t y ) __z88dk_callee {
    // the hero never moves by input here, so its frame pointer is still
    // the NULL of hero_reset_position() (D-08): JSP would park its sprite
    // and the tile checks (item, crumb) would use the parked sprite's cell;
    // give it the frame hero_reset_position() draws
    if ( ! game_state.hero.animation.last_frame_ptr )
        game_state.hero.animation.last_frame_ptr =
            home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ HERO_SPRITE_STEADY_FRAME_DOWN ];
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

#ifndef TEST_VARIANT_home_btile
// the hero is at (x,y): checks check_no (x) and check_no + 1 (y)
static void hero_at( uint8_t x, uint8_t y, uint8_t check_no ) __z88dk_callee {
    chk16( HXI, x, check_no );
    chk16( HYI, y, check_no + 1 );
}
#endif

// the cell (r,c) of the screen shows the given 8 pixel rows and attribute
static uint8_t cell_is( uint8_t r, uint8_t c, uint8_t attr, const uint8_t *rows ) __z88dk_callee {
    uint8_t k;
    uint8_t *p = (uint8_t *) ( 0x4000 + ( (uint16_t) ( r & 0x18 ) << 8 ) + ( ( r & 7 ) << 5 ) + c );
    if ( *(uint8_t *) ( 0x5800 + (uint16_t) r * 32 + c ) != attr )
        return 0;
    for ( k = 0; k < 8; k++, p += 256 )
        if ( *p != rows[ k ] )
            return 0;
    return 1;
}

#define HOME_ROW	18

#ifdef TEST_VARIANT_base
static uint8_t cell_blank( uint8_t r, uint8_t c ) {
    return cell_is( r, c, BG_ATTR, blank_pix );
}

// a list of cell checks, numbered from check_no
struct cell_chk {
    uint8_t r, c, attr;
    const uint8_t *pix;
};
static void cells( const struct cell_chk *t, uint8_t n, uint8_t check_no ) __z88dk_callee {
    while ( n-- ) {
        chk( cell_is( t->r, t->c, t->attr, t->pix ), check_no++ );
        t++;
    }
}

// the iteration's rule codes are exactly these, in this order
static uint8_t trace_is( const uint8_t *want, uint8_t n ) __z88dk_callee {
    const uint8_t *p = tr;
    if ( ntr != n )
        return 0;
    while ( n-- )
        if ( *p++ != *want++ )
            return 0;
    return 1;
}

// the home btile (DATASET home), drawn from home code whatever dataset is
// active (U-map-08), is checked an iteration later
static void draw_home( uint8_t col ) {
    btile_draw( HOME_ROW, col, BTILE_HOMETILE, TT_DECORATION, &game_area );
}

// the home btile is drawn at (HOME_ROW, col) (check check_no) and, on 128K,
// dataset ds is active (check check_no + 1)
static void home_is( uint8_t col, uint8_t ds, uint8_t check_no ) __z88dk_callee {
    chk( cell_is( HOME_ROW, col, HOME_ATTR, home_pix ), check_no );
#ifdef BUILD_FEATURE_ZX_TARGET_128
    chk16( game_state.active_dataset, ds, check_no + 1 );
#else
    (void) ds;
#endif
}

////////////////////////////////////////////////////////////////////////////////
// U-map-04 probes: free heap (z88dk heap_info over the engine's malloc
// heap) or, with JSP, which has no heap, free sprite pool slots (allocated
// until the pool is empty, then given back)
////////////////////////////////////////////////////////////////////////////////

#ifdef BUILD_FEATURE_SPRITE_ENGINE_SP1
static uint16_t heap_free_sum;

static void heap_visit( heap_info_t *hi ) {
    if ( hi->type == 2 )	// free block
        heap_free_sum += hi->size;
}

static uint16_t free_heap( void ) {
    heap_free_sum = 0;
    heap_info( _malloc_heap, heap_visit );
    return heap_free_sum;
}
#else
static struct jsp_sprite_s *probe_spr[ GFX_JSP_MAX_SPRITES + 1 ];
static uint8_t free_pool( void ) {
    uint8_t n = 0, i;
    while ( n <= GFX_JSP_MAX_SPRITES && ( probe_spr[ n ] = jsp_sprite_alloc( 1, 1 ) ) )
        n++;
    i = n;
    while ( i-- )
        jsp_sprite_free( probe_spr[ i ] );
    return n;
}
#endif
#endif // TEST_VARIANT_base

////////////////////////////////////////////////////////////////////////////////
// phases
////////////////////////////////////////////////////////////////////////////////

enum {
    ST_START,
#ifdef TEST_VARIANT_base
    ST_08_HOME, ST_02_GO, ST_02_ARRIVE, ST_02_NEXT, ST_02_HOME, ST_02_BACK,
    ST_01_PLACE, ST_01_ARRIVE, ST_01_BACK,
    ST_06_STEP, ST_06_WAIT,
    ST_05_GO, ST_05_ARRIVE, ST_05_DRAWN, ST_05_IDLE,
    ST_07_MOVING, ST_07_ITEM, ST_07_CRUMB, ST_07_OUT, ST_07_IN, ST_07_CHECK, ST_07_STILL,
    ST_04_START, ST_04_LOOP,
#endif
#ifdef TEST_VARIANT_lost_warp
    ST_EV_FIRE, ST_EV_WAIT, ST_EN_GO, ST_EN_WAIT5, ST_EN_WAIT4,
    ST_EX_GO, ST_EX_WAIT6, ST_EX_WAIT,
    ST_RESET, ST_RESET_WAIT,
#endif
#ifdef TEST_VARIANT_home_btile
    ST_HB_ARRIVE, ST_HB_CHECK,
#endif
    ST_DONE
};

static uint8_t state, wait, ran_once, n;
static uint16_t it;

static void finish( void );

// wait for the ENTER_SCREEN code of a screen; on a timeout, fail check
// check_no of the current case and end the program
static uint8_t arrived( uint8_t code, uint8_t check_no ) __z88dk_callee {
    if ( seen( code ) ) {
        wait = 0;
        return 1;
    }
    if ( ++wait > TIMEOUT ) {
        chk( 0, check_no );
        finish();
    }
    return 0;
}

#ifdef TEST_VARIANT_base

// U-map-08 at game start: the game starts on SCREEN INITIAL (Screen01), not
// on the first defined screen (Screen00, index 0 with Makefile.common's
// sorted wildcard): the hero is at Screen01's start, Screen01's marker is
// drawn and Screen00's is not
static const struct cell_chk cells_08[] = {
    { 20, 2, WALL_ATTR, wall_pix },
    { 20, 4, BG_ATTR, blank_pix },
};

// U-map-05: Screen03 as drawn (the same screen is also captured):
// overlapping btiles in definition order (Big then Wall1x1 at (10,5) shows
// Wall1x1; Wall1x1 then Big at (9,10) shows Big), the item and the crumb,
// the title in TITLE_AREA in DEFAULT_BG_ATTR (first and last characters,
// then an empty cell)
static const struct cell_chk cells_05[] = {
    { 10, 5, WALL_ATTR, wall_pix },
    { 9, 10, BIG_ATTR, big_tl_pix },
    { 14, 20, GEM_ATTR, gem_pix },
    { 14, 24, PILL_ATTR, pill_pix },
    { TITLE_ROW, TITLE_COL, BG_ATTR, ROM_GLYPH( 'M' ) },
    { TITLE_ROW, TITLE_COL + TITLE_LEN - 1, BG_ATTR, ROM_GLYPH( '3' ) },
    { TITLE_ROW, TITLE_COL + TITLE_LEN, BG_ATTR, blank_pix },
};

// U-map-07: Screen03 before (drawn) and after (empty) the state changes:
// Door, the item, the crumb
static const struct cell_chk cells_07_before[] = {
    { 16, 4, WALL_ATTR, wall_pix },
    { 14, 20, GEM_ATTR, gem_pix },
    { 14, 24, PILL_ATTR, pill_pix },
};
static const struct cell_chk cells_07_after[] = {
    { 16, 4, BG_ATTR, blank_pix },
    { 14, 20, BG_ATTR, blank_pix },
    { 14, 24, BG_ATTR, blank_pix },
};

// U-map-06 steps: put the hero at (x,y) (x = 0: stay) and/or set a user
// flag, then, two iterations later, the rule with code must have run (want
// 1) or not (want 0)
static const struct step_06 {
    uint8_t x, y, flag, code, want, c;
} steps_06[] = {
    { 96, 88, 0, T_PZ, 1, C06 },	// covers the pixel hotzone
    { 85, 88, 0, T_PZ, 0, C06 },	// 1 px left of it (overlaps its cells)
    { 107, 88, 0, T_PZ, 0, C06 },	// 1 px right of it
    { 96, 77, 0, T_PZ, 0, C06 },	// 1 px above it
    { 96, 99, 0, T_PZ, 0, C06 },	// 1 px below it
    { 80, 120, 0, T_SZ, 0, C06 },	// on SZ: ACTIVE=0, CAN_CHANGE_STATE=1
    { 0, 0, U_SZ_ON, T_SZ, 1, C06 },	// ENABLE_HOTZONE SZ
    { 0, 0, U_SZ_OFF, T_SZ, 0, C06 },	// DISABLE_HOTZONE SZ
    { 128, 120, 0, T_TZ, 0, C06S },	// on TZ: ACTIVE=0, no CAN_CHANGE_STATE
};
#define NSTEPS_06	( sizeof( steps_06 ) / sizeof( steps_06[ 0 ] ) )

// the enemy of the current screen
static struct enemy_info_s *en( void ) {
    return game_state.current_screen_ptr->enemy_data.enemies;
}
static uint8_t enemy_on( void ) {
    return IS_ENEMY_ACTIVE( game_state.current_screen_asset_state_table_ptr[ en()->state_index ].asset_state ) ? 1 : 0;
}

static const struct step_06 *st;
static uint8_t e_x, e_y;
static uint16_t ref_heap[ 2 ];
static uint8_t ref_pool[ 2 ], have_ref[ 2 ];
static uint16_t switches;

// enemy_moved(): the enemy moved since the last call
static uint8_t enemy_moved( void ) {
    struct enemy_info_s *e = en();
    uint8_t moved = e->position.x.part.integer != e_x || e->position.y.part.integer != e_y;
    e_x = e->position.x.part.integer;
    e_y = e->position.y.part.integer;
    return moved;
}

// the item or crumb was grabbed; on a timeout, fail check_no and end
static uint8_t grabbed( uint8_t got, uint8_t check_no ) __z88dk_callee {
    if ( got ) {
        wait = 0;
        return 1;
    }
    if ( ++wait > TIMEOUT ) {
        chk( 0, check_no );
        finish();
    }
    return 0;
}

static void phase_base( void ) {
    uint8_t i, dots, other, r, c;

    switch ( state ) {

        // U-map-08: the home btile drawn on Screen01 (dataset 0)
        case ST_08_HOME:
            cc = C08;
            home_is( 6, 0, 6 );
            acc[ C08 ].parts++;
            state = ST_02_GO;
            break;

        // U-map-02: EXIT_SCREEN of the old screen, ENTER_SCREEN of the new
        // one (both in the iteration of the switch, after the old screen's
        // GAME_LOOP rules that asked for it), then GAME_LOOP of the new one
        case ST_02_GO:
            SET_USER_FLAG( U_LEAVE );
            state = ST_02_ARRIVE;
            break;
        case ST_02_ARRIVE:
            cc = C02;
            chk( trace_is( trace_switch, sizeof( trace_switch ) ), 1 );
            state = ST_02_NEXT;
            break;
        case ST_02_NEXT:
            chk( trace_is( trace_after, sizeof( trace_after ) ), 2 );
            acc[ C02 ].parts++;
            draw_home( 4 );
            state = ST_02_HOME;
            break;
        // U-map-08: the home btile drawn on Screen02 (dataset 1)
        case ST_02_HOME:
            cc = C08;
            home_is( 4, 1, 8 );
            acc[ C08 ].parts++;
            SET_USER_FLAG( U_LEAVE );
            cc = C02;
            state = ST_02_BACK;
            break;
        case ST_02_BACK:
            if ( ! arrived( T_ENTER1, 3 ) )
                break;
            n = 0;
            cc = C01;
            state = ST_01_PLACE;
            break;

        // U-map-01: a hotzone warp to Screen02 lands where WARP_TO_SCREEN
        // says, keeping the coordinates it omits
        case ST_01_PLACE:
            place_hero( w_place[ n ][ 0 ], w_place[ n ][ 1 ] );
            state = ST_01_ARRIVE;
            break;
        case ST_01_ARRIVE:
            i = n * 4;
            if ( ! arrived( T_ENTER2, i + 1 ) )
                break;
            hero_at( w_dest[ n ][ 0 ], w_dest[ n ][ 1 ], i + 2 );
            acc[ C01 ].parts++;
            SET_USER_FLAG( U_LEAVE );
            state = ST_01_BACK;
            break;
        case ST_01_BACK:
            if ( ! arrived( T_ENTER1, n * 4 + 4 ) )
                break;
            if ( ++n < 4 ) {
                state = ST_01_PLACE;
                break;
            }
            n = 0;
            state = ST_06_STEP;
            break;

        // U-map-06: pixel hotzone, inactive and enabled/disabled hotzones
        case ST_06_STEP:
            st = &steps_06[ n ];
            if ( st->x )
                place_hero( st->x, st->y );
            SET_USER_FLAG( st->flag );
            wait = 0;
            state = ST_06_WAIT;
            break;
        case ST_06_WAIT:
            if ( ++wait < 2 )
                break;
            cc = st->c;
            chk( seen( st->code ) == st->want, n + 1 );
            acc[ cc ].parts++;
            if ( ++n < NSTEPS_06 ) {
                state = ST_06_STEP;
                break;
            }
            place_hero( S1_X, S1_Y );
            cc = C05;
            state = ST_05_GO;
            break;

        // U-map-05: Screen03 drawn (random background from a fixed seed)
        case ST_05_GO:
            srand( 5 );
            SET_USER_FLAG( U_TO3 );
            state = ST_05_ARRIVE;
            break;
        case ST_05_ARRIVE:
            if ( ! arrived( T_ENTER3, 20 ) )
                break;
            // U-map-07: the screen flag is not set yet
            cc = C07;
            chk( ! seen( T_FLAG3 ), 1 );
            state = ST_05_DRAWN;
            break;
        case ST_05_DRAWN:
            cc = C05;
            cells( cells_05, sizeof( cells_05 ) / sizeof( cells_05[ 0 ] ), 1 );
            // background: every cell of its box is a Dot or empty (with
            // both present at PROBABILITY=128), and the row below the box
            // is empty
            dots = other = 0;
            for ( r = BG_TOP; r <= BG_BOTTOM + 1; r++ )
                for ( c = BG_LEFT; c <= BG_RIGHT; c++ ) {
                    if ( r <= BG_BOTTOM && cell_is( r, c, DOT_ATTR, dot_pix ) )
                        dots++;
                    else if ( ! cell_blank( r, c ) )
                        other++;
                }
            chk16( other, 0, 8 );
            chk( dots > 0 && dots < BG_CELLS, 9 );
            acc[ C05 ].parts++;
            // the script captures the screen (paused) from here
            rt_mark( 5 );
            wait = 0;
            state = ST_05_IDLE;
            break;
        case ST_05_IDLE:
            if ( ++wait < 30 )
                break;
            // U-map-07: Screen03's initial state: Door, item and crumb
            // drawn, the enemy active and moving
            cc = C07;
            cells( cells_07_before, 3, 2 );
            chk( enemy_on(), 5 );
            enemy_moved();	// the position to compare with
            wait = 0;
            state = ST_07_MOVING;
            break;

        // U-map-07: change Screen03's state, leave it and come back
        case ST_07_MOVING:
            if ( ++wait < 5 )
                break;
            chk( enemy_moved(), 6 );
            // screen flag 0x01, Door and E3 disabled (flow rule), then the
            // hero grabs the item and the crumb
            SET_USER_FLAG( U_STATE3 );
            place_hero( 160, 104 );
            wait = 0;
            state = ST_07_ITEM;
            break;
        case ST_07_ITEM:
            if ( ! grabbed( INVENTORY_HAS_ITEM( &game_state.inventory, GEM_ID ) != 0, 7 ) )
                break;
            place_hero( 192, 104 );
            state = ST_07_CRUMB;
            break;
        case ST_07_CRUMB:
            if ( ! grabbed( GET_GAME_EVENT( E_CRUMB_WAS_GRABBED ) != 0, 8 ) )
                break;
            place_hero( 120, 120 );
            SET_USER_FLAG( U_LEAVE );
            state = ST_07_OUT;
            break;
        case ST_07_OUT:
            if ( ! arrived( T_ENTER1, 9 ) )
                break;
            SET_USER_FLAG( U_TO3 );
            state = ST_07_IN;
            break;
        case ST_07_IN:
            if ( ! arrived( T_ENTER3, 10 ) )
                break;
            // the screen flag set before leaving is still set
            chk( seen( T_FLAG3 ), 11 );
            state = ST_07_CHECK;
            break;
        case ST_07_CHECK:
            // Door not drawn, item and crumb gone, item still owned, enemy
            // still disabled (and not moving)
            cells( cells_07_after, 3, 12 );
            chk( INVENTORY_HAS_ITEM( &game_state.inventory, GEM_ID ), 15 );
            chk( ! enemy_on(), 16 );
            enemy_moved();	// the position to compare with
            wait = 0;
            state = ST_07_STILL;
            break;
        case ST_07_STILL:
            if ( ++wait < 5 )
                break;
            chk( ! enemy_moved(), 17 );
            acc[ C07 ].parts++;
            SET_USER_FLAG( U_LEAVE );
            wait = 0;
            cc = C04;
            state = ST_04_START;
            break;

        // U-map-04: ping-pong between Screen01 (dataset 0) and Screen02
        // (dataset 1); at every arrival the free heap (JSP: the free pool
        // slots) equal those of the first arrival at that screen
        case ST_04_START:
            if ( ! arrived( T_ENTER1, 1 ) )
                break;
            switches = 0;
            SET_USER_FLAG( U_LEAVE );
            state = ST_04_LOOP;
            break;
        case ST_04_LOOP:
            // i: 1 on Screen02, 0 on Screen01
            i = seen( T_ENTER2 );
            if ( ! i && ! seen( T_ENTER1 ) ) {
                arrived( T_ENTER1, 2 );		// times out: no switch
                break;
            }
            wait = 0;
            // the screen arrived at is the other one: Screen02 (1) after
            // an even number of switches, Screen01 (0) after an odd one
            chk( ( i ^ (uint8_t) switches ) & 1, 3 );
            // the screen data is the current screen's
            chk16( game_state.current_screen_ptr->global_screen_num, game_state.current_screen, 4 );
#ifdef BUILD_FEATURE_ZX_TARGET_128
            // Screen01 is in dataset 0, Screen02 in dataset 1
            chk16( game_state.active_dataset, i, 5 );
#endif
            if ( ! have_ref[ i ] ) {
                have_ref[ i ] = 1;
                // the probe sees a heap (with JSP, a free pool slot:
                // Screen00's two enemies size the pool)
#ifdef BUILD_FEATURE_SPRITE_ENGINE_SP1
                chk( ( ref_heap[ i ] = free_heap() ) != 0, 8 );
#else
                chk( ( ref_pool[ i ] = free_pool() ) != 0, 9 );
#endif
            } else {
#ifdef BUILD_FEATURE_SPRITE_ENGINE_SP1
                chk16( free_heap(), ref_heap[ i ], 6 );
#else
                chk16( free_pool(), ref_pool[ i ], 7 );
#endif
            }
            if ( ++switches < PINGPONG ) {
                SET_USER_FLAG( U_LEAVE );
                break;
            }
            acc[ C04 ].parts++;
            finish();
            break;
    }
}
#endif // TEST_VARIANT_base

#ifdef TEST_VARIANT_lost_warp
// U-map-03: WARP_TO_SCREEN from an __EVENTS__ rule (on E_BULLET_WAS_SHOT)
// and from Screen05's ENTER_SCREEN rule after a screen switch must take
// effect: the game ends up on Screen04 at (120,120) (D-03, fixed in #220).
// U-map-03-exit: a warp asked by Screen06's EXIT_SCREEN rule while leaving
// for Screen02 (64,64) redirects the warp in progress (a feature, #171):
// Screen02 is never entered, Screen04 is entered once, Screen06's
// EXIT_SCREEN rule runs once, and the hero is at the EXIT_SCREEN rule's
// position: X kept from Screen06 (100), Y 100
static uint8_t n_enter2, n_enter4, n_exit6, next_state;

static void phase_lost_warp( void ) {
    switch ( state ) {
        case ST_EV_FIRE:
            map_keys = K_FIRE;
            if ( ! GET_GAME_EVENT( E_BULLET_WAS_SHOT ) ) {
                if ( ++wait > TIMEOUT ) {
                    chk( 0, 1 );	// no shot
                    finish();
                }
                break;
            }
            map_keys = 0;
            wait = 0;
            next_state = ST_EN_GO;
            state = ST_EV_WAIT;
            // fall through: the warp may already have happened
        case ST_EV_WAIT:
        case ST_EN_WAIT4:
        wait4:
            // the warp to Screen04 (checks 2-4 from the event, 6-8 from
            // ENTER_SCREEN)
            n = state == ST_EV_WAIT ? 2 : 6;
            if ( seen( T_ENTER4 ) ) {
                hero_at( 120, 120, n );
            } else if ( ++wait <= TIMEOUT )
                break;
            else
                chk( 0, n + 2 );	// the warp was lost
            acc[ C03 ].parts++;
            state = ST_RESET;
            break;

        case ST_EN_GO:
            SET_USER_FLAG( U_TO5 );
            next_state = ST_EX_GO;
            state = ST_EN_WAIT5;
            break;
        case ST_EN_WAIT5:
            if ( ! arrived( T_ENTER5, 5 ) )
                break;
            // the warp may happen in the same iteration
            state = ST_EN_WAIT4;
            goto wait4;

        case ST_EX_GO:
            cc = C03X;
            SET_USER_FLAG( U_TO6 );
            state = ST_EX_WAIT6;
            break;
        case ST_EX_WAIT6:
            if ( ! arrived( T_ENTER6, 1 ) )
                break;
            // leave for Screen02; Screen06's EXIT_SCREEN rule asks for
            // Screen04
            SET_USER_FLAG( U_TO6 );
            state = ST_EX_WAIT;
            break;
        case ST_EX_WAIT:
            // count the rule codes for TIMEOUT iterations: one switch,
            // no loop
            n_enter2 += seen( T_ENTER2 );
            n_enter4 += seen( T_ENTER4 );
            n_exit6 += seen( T_EXIT6 );
            if ( ++wait <= TIMEOUT )
                break;
            chk16( n_enter2, 0, 2 );
            chk16( n_enter4, 1, 3 );
            chk16( n_exit6, 1, 4 );
            hero_at( 100, 100, 5 );
            acc[ C03X ].parts++;
            finish();
            break;

        // back to the initial state on Screen01 (the hero at its start),
        // then on to the next part; Screen01's ENTER_SCREEN rule does not
        // run again: rt_reset_game() sets F_GAME_START from the hook, and
        // the screen is drawn and the flag cleared at the end of this
        // iteration, before the next check_flow_rules()
        case ST_RESET:
            rt_reset_game();
            wait = 0;
            state = ST_RESET_WAIT;
            break;
        case ST_RESET_WAIT:
            if ( ++wait < 2 )
                break;
            hero_at( S1_X, S1_Y, 9 );
            wait = 0;
            state = next_state;
            break;
    }
}
#endif // TEST_VARIANT_lost_warp

#ifdef TEST_VARIANT_home_btile
// U-map-08-home: the home btile used as a DECORATION of Screen02 (dataset
// 1; variants/home_btile): drawn there like any other btile
static void phase_home_btile( void ) {
    switch ( state ) {
        case ST_HB_ARRIVE:
            if ( arrived( T_ENTER2, 1 ) )
                state = ST_HB_CHECK;
            break;
        case ST_HB_CHECK:
            chk( cell_is( HOME_ROW, 4, HOME_ATTR, home_pix ), 2 );
            acc[ C08H ].parts++;
            finish();
            break;
    }
}
#endif // TEST_VARIANT_home_btile

////////////////////////////////////////////////////////////////////////////////
// report and hooks
////////////////////////////////////////////////////////////////////////////////

// every case of the variant, in order; a case whose phases were cut short
// (a timeout ends the program) fails check 99
static void finish( void ) {
    uint8_t i;
    struct acc_s *a;

    map_keys = 0;
    state = ST_DONE;
    for ( cc = 0; cc < NCASES; cc++ ) {
        a = &acc[ cc ];
        chk16( a->parts, case_parts[ cc ], 99 );
        rt_case_begin( case_id[ cc ] );
        if ( a->fails ) {
            rt_check_eq16( a->got, a->want, a->check );
            for ( i = 1; i < a->fails; i++ )
                rt_check( 0, a->check );
        }
        rt_case_end();
    }
    rt_done();
}

void map_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );

    // USER_GAME_INIT runs once per game
    if ( ran_once )
        return;
    ran_once = 1;
    state = ST_START;
}

void map_user_game_loop( void ) {
    // the codes of the rules that ran in this iteration
    memcpy( tr, trace, ntrace );
    ntr = ntrace;
    ntrace = 0;

    if ( state == ST_DONE )
        return;
    it++;

    switch ( state ) {
        case ST_START:
            // the first iteration draws the initial screen (F_GAME_START)
            // after this hook: look at it in the second one
            if ( it < 2 )
                break;
#ifdef TEST_VARIANT_base
            cc = C08;
            chk( game_state.current_screen != 0, 1 );
            hero_at( S1_X, S1_Y, 2 );
            cells( cells_08, 2, 4 );
            draw_home( 6 );
            state = ST_08_HOME;
#endif
#ifdef TEST_VARIANT_lost_warp
            wait = 0;
            state = ST_EV_FIRE;
#endif
#ifdef TEST_VARIANT_home_btile
            SET_USER_FLAG( U_LEAVE );
            state = ST_HB_ARRIVE;
#endif
            break;
        default:
#ifdef TEST_VARIANT_base
            phase_base();
#endif
#ifdef TEST_VARIANT_lost_warp
            phase_lost_warp();
#endif
#ifdef TEST_VARIANT_home_btile
            phase_home_btile();
#endif
            break;
    }

    // lockstep: the next iteration starts in a new frame
    if ( state != ST_DONE )
        intrinsic_halt();
}

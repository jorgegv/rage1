////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "gfx" (doc/testing/TEST-PLAN.md 6.17).
//
// The guest drives every phase from its USER_GAME_LOOP hook, which ends
// with a HALT (each iteration starts in a new frame); screen contents are
// read from screen memory one iteration after they were drawn (the redraw
// is at the end of the iteration). Checks go to per-case accumulators
// reported through rt at the end.
//
// Variants full and mono: the scene of Screen01 (Pat drawn by the map, Pat
// removed, PatH, its copy in the home dataset, drawn across each game-area
// edge, a printed text) is
// checked cell by cell (full: U-gfx-05; mono: U-gfx-04); in full the
// script then captures it (U-gfx-05.scr, compared with the reference made
// on 48:sp1, so SP1 and JSP must give the same screen). Then Screen02: its
// still enemies, four across the game-area edges and two inside at
// aligned positions, two across the right and bottom edges at a pixel
// offset, are checked cell by cell (full: U-gfx-02; mono: U-gfx-04). In
// full, also on Screen02: the size (U-gfx-07) and position (U-gfx-08)
// queries of its sprites; the bullet sprite moved by cell, then off the
// screen with a NULL frame (U-gfx-09); a string with every print control
// code printed in a rect (U-gfx-10). Last, in full, U-gfx-01: the hero
// walks (keys pressed by test.jds through gfx_keys) past an item and a
// HARMFUL cell one cell to its right and below it, then onto them; the
// guest writes the game-event trace (rt_event: "EV 0 <step>"
// at each step, "EV <game_events> <lives>" in every iteration with
// events), which postcheck.sh compares with ref/U-gfx-01.ev.
// Variant charset (U-gfx-03): the characters 32-127 printed; charset255
// (U-gfx-06): init_program() returns with a charset up to 255 (D-20), and
// characters up to 255 show their glyphs.
//
// Expected values come from the game data and the docs, never from the
// engine: Pat, PatH and Box pixel rows are px() (their .gdata files), Pat's
// attributes its ATTR lines, the game area (rows 1-21, cols 1-30) and
// DEFAULT_BG_ATTR the common Game.gdata, GAMEAREA_ATTR the mono fragment,
// the printed text the ROM font (SP1 and JSP map characters 32-127 to the
// ROM font at 0x3C00), custom glyphs the formula the .ch8 files were made
// with (variants/charset*/game_config.extra). The contract of the calls is
// in engine/include/rage1/gfx.h: SP1 and JSP draw the cells of a sprite
// inside the clip rectangle and not those outside (#303). A sprite's colour
// replaces only the ink (attribute mask 0xF8, sprite.c and gfx_jsp.c; ENEMY
// COLOR in doc/manual/14-COLOUR.md).
// The row under an aligned sprite is checked blank in DEFAULT_BG_ATTR:
// JSP coloured it until JSP v0.2.0 (#307, D-134). The column right of it
// (SP1's extra column, TEST-PLAN.md 3.8) is not checked.
//
// The code is kept small: on 128K JSP the home code must stay below
// 0xC000 (B-22).

#include <stdint.h>
#include <string.h>
#include <intrinsic.h>
#include <arch/spectrum.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/gfx.h"
#include "rage1/btile.h"
#include "rage1/screen.h"
#include "rage1/sprite.h"
#include "rage1/interrupts.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values (game data)
////////////////////////////////////////////////////////////////////////////////

// game area (common Game.gdata)
#define GA_TOP		1
#define GA_LEFT		1
#define GA_BOTTOM	21
#define GA_RIGHT	30
#define IN_GA( r, c )	( ( r ) >= GA_TOP && ( r ) <= GA_BOTTOM && ( c ) >= GA_LEFT && ( c ) <= GA_RIGHT )

// DEFAULT_BG_ATTR INK_CYAN | PAPER_BLACK (common Game.gdata)
#define BG_ATTR		0x05

// Pat and Box: pixel row k of cell n (0 top-left, 1 top-right, 2
// bottom-left, 3 bottom-right)
static uint8_t px( uint8_t n, uint8_t k ) __z88dk_callee {
    return 0x81 | ( n << 5 ) | ( k << 1 );
}

// the text printed on row 22 (outside the game area) and its attribute
// INK_BLACK | PAPER_YELLOW; the ROM font is at 0x3C00 (character c at
// 0x3C00 + 8 * c)
#define TEXT_ROW	22
#define TEXT_COL	2
#define TEXT_ATTR	0x30
#define ROM_GLYPH( ch )	( (const uint8_t *) ( 0x3C00 + (uint16_t) ( ch ) * 8 ) )

// custom glyph row r of character c (variants/charset*/game_config.extra)
#define CS_ROW( c, r )	( ( c ) == 32 ? 0 : 0x80 | ( ( ( c ) * 7 + ( r ) * 13 ) & 0x7F ) )

#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
// Pat's attributes (Pat.gdata); in mono every map btile takes
// GAMEAREA_ATTR INK_WHITE | PAPER_BLUE (variants/mono/game_config.extra)
#ifdef TEST_VARIANT_mono
#define PAT_ATTR( n )	0x0F
#else
static const uint8_t pat_attr[ 4 ] = { 0x0E, 0x17, 0x28, 0x5C };
#define PAT_ATTR( n )	( pat_attr[ n ] )
#endif

// Box sprite colour INK_YELLOW (Screen02.gdata) on BG_ATTR: ink replaced
#define SPR_ATTR	( ( BG_ATTR & 0xF8 ) | 0x06 )

// Screen01: 2x2 placements of Pat: drawn by the map (Keep), removed by the
// guest (Gone), drawn by the guest across the top, left, right and bottom
// edges, and an empty place
#define P_DRAW		0
#define P_EMPTY		1
static const struct place_s {
    uint8_t r, c, what;
} places[] = {
    { 3, 20, P_DRAW },		// Keep (map)
    { 3, 24, P_EMPTY },		// Gone, removed
    { 0, 26, P_DRAW },		// top edge
    { 7, 0, P_DRAW },		// left edge
    { 7, 30, P_DRAW },		// right edge
    { 21, 26, P_DRAW },		// bottom edge
    { 12, 4, P_EMPTY },		// nothing there
};
#define NPLACES		( sizeof( places ) / sizeof( places[ 0 ] ) )
#define FIRST_CLIP	2	// places[ 2.. ] up to the empty one are drawn by the guest
#define NCLIP		4

// not const: gfx_print_string() takes a non-const string (z88dk 2.5 warns
// when a const object is cast to one, #271)
static char text[] = "GFX 05 Az09!?~";
#define TEXT_LEN	( sizeof( text ) - 1 )

// Screen02 enemies (x, y), in .gdata order: ET, EB, EL, ER across the
// edges and EI1, EI2 inside, at aligned positions (2x2 cells); ERS, EBS
// across the right and bottom edges at a pixel offset (3x3 cells)
static const uint8_t enemies[][ 2 ] = {
    { 160, 0 }, { 160, 168 }, { 0, 80 }, { 240, 80 }, { 8, 8 }, { 232, 160 },
    { 236, 108 }, { 196, 164 },
};
#define NENEMIES	( sizeof( enemies ) / sizeof( enemies[ 0 ] ) )
#define NALIGNED	6

// screens: Screen01 is SCREEN INITIAL, Screen02 the next file in the
// sorted list Makefile.common passes to datagen
#define S1		MAP_INITIAL_SCREEN
#define S2		1
#define HERO_X		120	// hero during the scene and on Screen02
#define HERO_Y		96
#endif

#ifdef TEST_VARIANT_full
// U-gfx-07: sizes of the graphics (Box.gdata, common Hero.gdata and
// Bullet01.gdata), and what each backend's size query adds to them
// (gfx.h): SP1 its extra column and row, JSP nothing
#define BOX_CELLS	2
#define HERO_CELLS	2
#define BULLET_CELLS	1
#ifdef BUILD_FEATURE_SPRITE_ENGINE_SP1
#define SIZE_EXTRA	1
#else
#define SIZE_EXTRA	0
#endif

// U-gfx-09: the cell the bullet sprite is moved to (empty on Screen02), and
// Bullet01's pixel rows (common Bullet01.gdata; no colour: the cell keeps
// DEFAULT_BG_ATTR)
#define BUL_ROW		10
#define BUL_COL		5
static const uint8_t bullet_px[ 8 ] = { 0x70, 0x98, 0xB8, 0xF8, 0x70, 0, 0, 0 };

// U-gfx-10: a 3x2 rect at (22,16), right of the U-gfx-05 text: ink 2, 'A'
// at (0,0); CR, bright 1, 'B' at (1,0); AT 1,2, 'C' at (1,2) and 'D' at
// (1,3), outside the rect (not drawn: (23,19) stays blank)
static gfx_rect_t prt_rect = { 22, 16, 3, 2 };
static gfx_print_ctx_t prt_ctx = GFX_PRINT_CTX_INIT( prt_rect, TEXT_ATTR );
// not const, as text above (#271)
static char prt_text[] = "\x10\x02" "A" "\r" "\x13\x01" "B" "\x16\x01\x02" "CD";
static const struct prt_cell_s {
    uint8_t r, c, ch, attr;
} prt_cells[] = {
    { 22, 16, 'A', ( TEXT_ATTR & 0xF8 ) | 2 },
    { 23, 16, 'B', ( TEXT_ATTR & 0xF8 ) | 2 | BRIGHT },
    { 23, 18, 'C', ( TEXT_ATTR & 0xF8 ) | 2 | BRIGHT },
    { 23, 19, ' ', BG_ATTR },
};
#define NPRT		( sizeof( prt_cells ) / sizeof( prt_cells[ 0 ] ) )
#endif

#ifdef TEST_VARIANT_full
// U-gfx-01 steps: place the hero at (x,y), hold key until the coordinate
// reaches the target (x when walking left or right, y when walking down);
// steps 1-2 pass the item (10,10) and the HARMFUL cell (19,18) one cell
// away, steps 3-4 walk onto them (with 8 px to spare after the first
// touch)
#define K_DOWN		2	// A
#define K_LEFT		4	// O
#define K_RIGHT		8	// P
static const struct walk_s {
    uint8_t x, y, key, target;
} walks[] = {
    { 64, 40, K_DOWN, 120 },	// cols 8-9, rows 5-16
    { 104, 136, K_RIGHT, 184 },	// rows 17-18, cols 13-24
    { 96, 80, K_LEFT, 72 },	// rows 10-11: covers col 10 from x 87
    { 144, 120, K_DOWN, 152 },	// cols 18-19: covers row 19 from y 137
};
#define NWALKS		( sizeof( walks ) / sizeof( walks[ 0 ] ) )
#define TIMEOUT		400	// iterations a walk may take
#define SETTLE		4	// iterations after a walk, before the next step
#endif

////////////////////////////////////////////////////////////////////////////////
// keys (test.jds presses them) and per-case accounting
////////////////////////////////////////////////////////////////////////////////

uint8_t gfx_keys;

#ifdef TEST_VARIANT_full
enum { C02, C05, C07, C08, C09, C10, NCASES };
static const char * const case_id[ NCASES ] = { "U-gfx-02", "U-gfx-05", "U-gfx-07", "U-gfx-08", "U-gfx-09", "U-gfx-10" };
#endif
#ifdef TEST_VARIANT_mono
enum { C04, NCASES };
#define C02	C04
#define C05	C04
static const char * const case_id[ NCASES ] = { "U-gfx-04" };
#endif
#ifdef TEST_VARIANT_charset
enum { C03, NCASES };
static const char * const case_id[ NCASES ] = { "U-gfx-03" };
#endif
#ifdef TEST_VARIANT_charset255
enum { C06, NCASES };
static const char * const case_id[ NCASES ] = { "U-gfx-06" };
#endif

static struct acc_s {
    uint8_t fails, check, ran;
    uint16_t got, want;
} acc[ NCASES ];

static uint8_t cc;	// the case the checks go to

static void chk( uint8_t cond, uint8_t check_no ) __z88dk_callee {
    struct acc_s *a = &acc[ cc ];
    if ( cond )
        return;
    if ( ! a->fails ) {
        a->check = check_no;
        a->got = 0;
        a->want = 1;
    }
    if ( a->fails < 255 )
        a->fails++;
}

////////////////////////////////////////////////////////////////////////////////
// screen helpers
////////////////////////////////////////////////////////////////////////////////

static uint8_t want[ 8 ];	// expected pixel rows of a cell

// the cell (r,c) shows the pixel rows in want[] and the attribute attr
static uint8_t cell_is( uint8_t r, uint8_t c, uint8_t attr ) __z88dk_callee {
    uint8_t k;
    uint8_t *p = (uint8_t *) ( 0x4000 + ( (uint16_t) ( r & 0x18 ) << 8 ) + ( ( r & 7 ) << 5 ) + c );
    if ( *(uint8_t *) ( 0x5800 + (uint16_t) r * 32 + c ) != attr )
        return 0;
    for ( k = 0; k < 8; k++, p += 256 )
        if ( *p != want[ k ] )
            return 0;
    return 1;
}

#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
static void want_px( uint8_t n ) __z88dk_fastcall {
    uint8_t k;
    for ( k = 0; k < 8; k++ )
        want[ k ] = px( n, k );
}

// the 2x2 cells from (r,c): cell n shows px(n) and attr( n ) where shown
// says so, blank and BG_ATTR elsewhere; checks check_no..check_no + 3
static uint8_t shown_attr;
static void cells_2x2( uint8_t r, uint8_t c, uint8_t shown, uint8_t check_no ) __z88dk_callee {
    uint8_t n, rr, cn, attr;
    for ( n = 0; n < 4; n++ ) {
        rr = r + ( n >> 1 );
        cn = c + ( n & 1 );
        memset( want, 0, 8 );
        attr = BG_ATTR;
        if ( shown & ( 1 << n ) ) {
            want_px( n );
            attr = shown_attr ? shown_attr : PAT_ATTR( n );
        }
        chk( cell_is( rr, cn, attr ), check_no + n );
    }
}

// the cells of a 2x2 object at (r,c) inside the game area, as a bit mask
static uint8_t in_ga_mask( uint8_t r, uint8_t c ) __z88dk_callee {
    uint8_t n, m = 0;
    for ( n = 0; n < 4; n++ )
        if ( IN_GA( r + ( n >> 1 ), c + ( n & 1 ) ) )
            m |= 1 << n;
    return m;
}

// a Box sprite at pixel (x,y), not cell-aligned: its 16x16 pixels shifted
// by (x & 7, y & 7) cover 3x3 cells from (y/8, x/8); the cells inside the
// game area show the shifted pixel rows in SPR_ATTR (on a blank
// background, so the mask does not matter), those outside are blank in
// BG_ATTR; checks check_no..check_no + 8
static void cells_shifted( uint8_t x, uint8_t y, uint8_t check_no ) __z88dk_callee {
    uint8_t dr, dc, k, yy, l, rt, s = x & 7, r, c;
    for ( dr = 0; dr < 3; dr++ )
        for ( dc = 0; dc < 3; dc++ ) {
            r = ( y >> 3 ) + dr;
            c = ( x >> 3 ) + dc;
            for ( k = 0; k < 8; k++ ) {
                want[ k ] = 0;
                // pixel row yy of the sprite, if this cell row shows one
                yy = dr * 8 + k - ( y & 7 );
                if ( yy >= 16 || ! IN_GA( r, c ) )
                    continue;
                l = px( ( yy >> 3 ) << 1, yy & 7 );		// left cell
                rt = px( ( ( yy >> 3 ) << 1 ) + 1, yy & 7 );	// right cell
                want[ k ] = dc == 0 ? l >> s :
                    dc == 1 ? (uint8_t) ( l << ( 8 - s ) ) | ( rt >> s ) :
                    (uint8_t) ( rt << ( 8 - s ) );
            }
            chk( cell_is( r, c, IN_GA( r, c ) ? SPR_ATTR : BG_ATTR ), check_no++ );
        }
}
#endif

////////////////////////////////////////////////////////////////////////////////
// phases
////////////////////////////////////////////////////////////////////////////////

enum {
    ST_START,
#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
    ST_SCENE_CHECK, ST_SCENE_IDLE, ST_SPR_WAIT, ST_SPR_CHECK,
#endif
#ifdef TEST_VARIANT_full
    ST_CELL_CHECK, ST_HIDE_CHECK,
    ST_WALK_PLACE, ST_WALK_START, ST_WALK, ST_WALK_SETTLE,
#endif
#if defined( TEST_VARIANT_charset ) || defined( TEST_VARIANT_charset255 )
    ST_CS_CHECK,
#endif
    ST_DONE
};

static uint8_t state, ran_once, n;
static uint16_t it, wait;

static void finish( void );

#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
static gfx_print_ctx_t text_ctx = GFX_PRINT_CTX_INIT( full_screen, TEXT_ATTR );

static void place_hero( uint8_t x, uint8_t y ) __z88dk_callee {
    // the hero has not moved by input yet, so its frame pointer may still
    // be the NULL of hero_reset_position() (D-08): JSP would park it; give
    // it the frame hero_reset_position() draws
    if ( ! game_state.hero.animation.last_frame_ptr )
        game_state.hero.animation.last_frame_ptr =
            home_assets->all_sprite_graphics[ HERO_SPRITE_ID ].frame_data.frames[ HERO_SPRITE_STEADY_FRAME_DOWN ];
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

static void go_to( uint8_t screen, uint8_t x, uint8_t y ) __z88dk_callee {
    game_state.warp_next_screen.num_screen = screen;
    game_state.warp_next_screen.hero_x = x;
    game_state.warp_next_screen.hero_y = y;
    game_state_switch_to_next_screen();
}

static uint8_t last_frame;

#ifdef TEST_VARIANT_full
static gfx_sprite_t *bullet_spr;

// a sprite's size queries give rows x cols plus the backend's extra
static void size_is( gfx_sprite_t *s, uint8_t cells, uint8_t check_no ) __z88dk_callee {
    chk( gfx_sprite_get_width( s ) == cells + SIZE_EXTRA, check_no );
    chk( gfx_sprite_get_height( s ) == cells + SIZE_EXTRA, check_no + 1 );
}

// a sprite's position queries give the cell of (x,y)
static void pos_is( gfx_sprite_t *s, uint8_t x, uint8_t y, uint8_t check_no ) __z88dk_callee {
    chk( gfx_sprite_get_row( s ) == y >> 3, check_no );
    chk( gfx_sprite_get_col( s ) == x >> 3, check_no + 1 );
}

// Screen02, after the U-gfx-02 checks: U-gfx-07 and U-gfx-08 on the sprites
// of the screen, then the moves and the print U-gfx-09 and U-gfx-10 check
// in the next iterations
static void phase_queries( void ) {
    uint8_t i;
    gfx_sprite_t *s;

    for ( i = 0; i < NENEMIES; i++ ) {
        s = game_state.current_screen_ptr->enemy_data.enemies[ i ].sprite;
        cc = C07;
        size_is( s, BOX_CELLS, 1 + i * 2 );
        cc = C08;
        pos_is( s, enemies[ i ][ 0 ], enemies[ i ][ 1 ], 1 + i * 2 );
    }
    cc = C07;
    size_is( game_state.hero.sprite, HERO_CELLS, 20 );
    bullet_spr = game_state.bullet.bullets[ 0 ].sprite;
    size_is( bullet_spr, BULLET_CELLS, 22 );
    cc = C08;
    pos_is( game_state.hero.sprite, HERO_X, HERO_Y, 20 );
    acc[ C07 ].ran++;
    acc[ C08 ].ran++;

    gfx_sprite_move_cell( bullet_spr, &game_area, game_state.bullet.frames[ 0 ], BUL_ROW, BUL_COL );
    // GFX_PRINT_CTX_INIT leaves SP1's position unset (gfx.h)
    gfx_print_set_pos( &prt_ctx, 0, 0 );
    gfx_print_string( &prt_ctx, (void *) prt_text );
}

static void phase_cell_hide( void ) {
    uint8_t i;
    const struct prt_cell_s *p;

    if ( state == ST_CELL_CHECK ) {
        // U-gfx-09: the bullet at the cell, its position queries
        cc = C09;
        memcpy( want, bullet_px, 8 );
        chk( cell_is( BUL_ROW, BUL_COL, BG_ATTR ), 1 );
        pos_is( bullet_spr, BUL_COL * 8, BUL_ROW * 8, 2 );
        // U-gfx-10: the printed cells
        cc = C10;
        for ( i = 0; i < NPRT; i++ ) {
            p = &prt_cells[ i ];
            memcpy( want, ROM_GLYPH( p->ch ), 8 );
            chk( cell_is( p->r, p->c, p->attr ), i + 1 );
        }
        acc[ C10 ].ran++;
        // off the screen with a NULL frame, as the engine does
        sprite_move_offscreen( bullet_spr );
        state = ST_HIDE_CHECK;
        return;
    }
    // U-gfx-09: the bullet's cell is blank again
    cc = C09;
    memset( want, 0, 8 );
    chk( cell_is( BUL_ROW, BUL_COL, BG_ATTR ), 4 );
    acc[ C09 ].ran++;
    go_to( S1, HERO_X, HERO_Y );
    n = 0;
    state = ST_WALK_PLACE;
}
#endif

static void phase_scene_sprites( void ) {
    uint8_t i, r, c, m;

    switch ( state ) {

        // the scene, an iteration after it was drawn
        case ST_SCENE_CHECK:
            cc = C05;
            shown_attr = 0;
            for ( i = 0; i < NPLACES; i++ ) {
                r = places[ i ].r;
                c = places[ i ].c;
                cells_2x2( r, c, places[ i ].what == P_DRAW ? in_ga_mask( r, c ) : 0, i * 4 + 1 );
            }
            for ( i = 0; i <= TEXT_LEN; i++ ) {
                if ( i < TEXT_LEN ) {
                    memcpy( want, ROM_GLYPH( text[ i ] ), 8 );
                    m = TEXT_ATTR;
                } else {
                    memset( want, 0, 8 );	// the cell after the text
                    m = BG_ATTR;
                }
                chk( cell_is( TEXT_ROW, TEXT_COL + i, m ), 40 + i );
            }
            acc[ C05 ].ran++;
#ifdef TEST_VARIANT_full
            // the script pauses the game and captures the scene
            rt_mark( 5 );
            last_frame = current_time.frame;
            wait = 0;
            state = ST_SCENE_IDLE;
#else
            go_to( S2, HERO_X, HERO_Y );
            wait = 0;
            state = ST_SPR_WAIT;
#endif
            break;

#ifdef TEST_VARIANT_full
        // nothing changes until the capture is done: the pause (more than
        // 8 frames, tests/lib/capture.jds) shows as a gap between two
        // iterations
        case ST_SCENE_IDLE:
            i = current_time.frame - last_frame;
            last_frame = current_time.frame;
            if ( i < 8 ) {
                if ( ++wait > 500 ) {
                    chk( 0, 60 );
                    finish();
                }
                break;
            }
            go_to( S2, HERO_X, HERO_Y );
            wait = 0;
            state = ST_SPR_WAIT;
            break;
#endif

        // Screen02 drawn at the end of the switch iteration
        case ST_SPR_WAIT:
            if ( ++wait < 2 )
                break;
            state = ST_SPR_CHECK;
            break;

        // the enemies: the cells inside the game area are drawn, those
        // outside are not (gfx.h)
        case ST_SPR_CHECK:
            cc = C02;
            chk( game_state.current_screen == S2, 70 );
            shown_attr = SPR_ATTR;
            for ( i = 0; i < NALIGNED; i++ ) {
                r = enemies[ i ][ 1 ] >> 3;
                c = enemies[ i ][ 0 ] >> 3;
                cells_2x2( r, c, in_ga_mask( r, c ), 71 + i * 4 );
                // the row under it, inside the game area: blank in BG_ATTR
                // (neither backend draws nor colours it, D-134)
                memset( want, 0, 8 );
                for ( m = 0; m < 2; m++ )
                    if ( IN_GA( r + 2, c + m ) )
                        chk( cell_is( r + 2, c + m, BG_ATTR ), 120 + i * 2 + m );
            }
            for ( ; i < NENEMIES; i++ )
                cells_shifted( enemies[ i ][ 0 ], enemies[ i ][ 1 ], 100 + ( i - NALIGNED ) * 9 );
            acc[ C02 ].ran++;
#ifdef TEST_VARIANT_full
            phase_queries();
            state = ST_CELL_CHECK;
#else
            finish();
#endif
            break;
    }
}
#endif // full, mono

#ifdef TEST_VARIANT_full
static const struct walk_s *w;

static uint8_t walk_done( void ) {
    if ( w->key == K_DOWN )
        return game_state.hero.position.y.part.integer >= w->target;
    if ( w->key == K_RIGHT )
        return game_state.hero.position.x.part.integer >= w->target;
    return game_state.hero.position.x.part.integer <= w->target;
}

// U-gfx-01: the walks; the trace is checked by postcheck.sh
static void phase_walk( void ) {
    switch ( state ) {
        case ST_WALK_PLACE:
            w = &walks[ n ];
            rt_event( 0, n + 1 );
            place_hero( w->x, w->y );
            wait = 0;
            state = ST_WALK_START;
            break;
        // the tile checks see the new position from the next iteration
        // (the sprite is moved at the end of this one)
        case ST_WALK_START:
            if ( ++wait < 2 )
                break;
            gfx_keys = w->key;
            wait = 0;
            state = ST_WALK;
            break;
        case ST_WALK:
            if ( ! walk_done() && ++wait < TIMEOUT )
                break;
            gfx_keys = 0;
            wait = 0;
            state = ST_WALK_SETTLE;
            break;
        case ST_WALK_SETTLE:
            if ( ++wait < SETTLE )
                break;
            if ( ++n < NWALKS ) {
                state = ST_WALK_PLACE;
                break;
            }
            rt_event( 0, n + 1 );
            finish();
            break;
    }
}
#endif // TEST_VARIANT_full

#ifdef TEST_VARIANT_charset
// U-gfx-03: characters 32-127, one row of 32 per print, from row 13
static char line[ 33 ];
static gfx_print_ctx_t cs_ctx = GFX_PRINT_CTX_INIT( full_screen, TEXT_ATTR );
#define CS_ROW0		13

static void cs_print( void ) {
    uint8_t r, c;
    for ( r = 0; r < 3; r++ ) {
        for ( c = 0; c < 32; c++ )
            line[ c ] = 32 + r * 32 + c;
        gfx_print_set_pos( &cs_ctx, CS_ROW0 + r, 0 );
        gfx_print_string( &cs_ctx, (void *) line );
    }
}

// 32-90 (RANGE) show the custom glyphs, 91-127 the ROM font
static void cs_check( void ) {
    uint8_t ch, k;
    for ( ch = 32; ch < 128; ch++ ) {
        for ( k = 0; k < 8; k++ )
            want[ k ] = ch <= 90 ? CS_ROW( ch, k ) : ROM_GLYPH( ch )[ k ];
        chk( cell_is( CS_ROW0 + ( ( ch - 32 ) >> 5 ), ( ch - 32 ) & 31, TEXT_ATTR ), ch );
    }
}
#endif

#ifdef TEST_VARIANT_charset255
// U-gfx-06: characters past 127, up to 255, show their custom glyphs
static const uint8_t cs255[] = { 33, 127, 128, 200, 254, 255 };
#define CS_ROW0		13

static void cs_print( void ) {
    uint8_t i;
    for ( i = 0; i < sizeof( cs255 ); i++ )
        gfx_tile_put( CS_ROW0, i, TEXT_ATTR, cs255[ i ] );
}

static void cs_check( void ) {
    uint8_t i, k, ch;
    for ( i = 0; i < sizeof( cs255 ); i++ ) {
        ch = cs255[ i ];
        for ( k = 0; k < 8; k++ )
            want[ k ] = CS_ROW( ch, k );
        chk( cell_is( CS_ROW0, i, TEXT_ATTR ), i + 1 );
    }
}
#endif

////////////////////////////////////////////////////////////////////////////////
// report and hooks
////////////////////////////////////////////////////////////////////////////////

// every case of the variant; a case whose phase did not run (a timeout
// ends the program) fails check 99
static void finish( void ) {
    uint8_t i;
    struct acc_s *a;

    gfx_keys = 0;
    state = ST_DONE;
    for ( cc = 0; cc < NCASES; cc++ ) {
        a = &acc[ cc ];
        chk( a->ran, 99 );
        rt_case_begin( case_id[ cc ] );
        for ( i = 0; i < a->fails; i++ )
            rt_check( 0, a->check );
        rt_case_end();
    }
    rt_done();
}

void gfx_user_game_init( void ) {
    // USER_GAME_INIT runs once per game
    if ( ran_once )
        return;
    ran_once = 1;
    state = ST_START;
}

void gfx_user_game_loop( void ) {
#ifdef TEST_VARIANT_full
    // U-gfx-01 trace: the events of this iteration
    if ( state >= ST_WALK_PLACE && game_state.game_events )
        rt_event( game_state.game_events, game_state.hero.health.num_lives );
#endif

    if ( state == ST_DONE )
        return;
    it++;

    switch ( state ) {
        case ST_START:
            // the first iteration draws the initial screen (F_GAME_START)
            // after this hook: draw on it in the second one
            if ( it < 2 )
                break;
#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
            place_hero( HERO_X, HERO_Y );
            btile_remove( places[ 1 ].r, places[ 1 ].c, BTILE_PATH );
            for ( n = FIRST_CLIP; n < FIRST_CLIP + NCLIP; n++ )
                btile_draw( places[ n ].r, places[ n ].c, BTILE_PATH, TT_DECORATION, &game_area );
            gfx_print_set_pos( &text_ctx, TEXT_ROW, TEXT_COL );
            gfx_print_string( &text_ctx, (void *) text );
            state = ST_SCENE_CHECK;
#endif
#if defined( TEST_VARIANT_charset ) || defined( TEST_VARIANT_charset255 )
            cs_print();
            state = ST_CS_CHECK;
#endif
            break;
#if defined( TEST_VARIANT_charset ) || defined( TEST_VARIANT_charset255 )
        case ST_CS_CHECK:
            cc = 0;
            cs_check();
            acc[ 0 ].ran++;
            finish();
            break;
#endif
        default:
#if defined( TEST_VARIANT_full ) || defined( TEST_VARIANT_mono )
            if ( state <= ST_SPR_CHECK ) {
                phase_scene_sprites();
                break;
            }
#endif
#ifdef TEST_VARIANT_full
            if ( state <= ST_HIDE_CHECK ) {
                phase_cell_hide();
                break;
            }
            phase_walk();
#endif
            break;
    }

    // lockstep: the next iteration starts in a new frame
    if ( state != ST_DONE )
        intrinsic_halt();
}

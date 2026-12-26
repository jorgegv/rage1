////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// CPC tier U program "gfx" (doc/testing/TEST-PLAN.md §6a.2), run under
// z88dk-ticks: the JSP gfx backend on the CPC (engine/src/gfx_jsp.c,
// rage1/gfx_jsp.h), checked in the guest from the CPC screen memory at
// 0xC000 (mode 1: 80 bytes per cell row, the 8 pixel lines of a cell 0x800
// apart, 4 pixels per byte: pen bit 0 of the leftmost pixel in bit 7, pen
// bit 1 in bit 3).  The expected pixels are computed here from the tile or
// glyph data, not from the backend's own code.
//
// Variants: base (CPC_MODE 1_MONO, the game at CPC cell 0,0), pens (base with
// a CPC_PALETTE: sprites in pens 1 to 3, UC-gfx-05) and moved
// (CPC_MODE 1, 4 colours, CPC_SCREEN_POSITION TOP=1 LEFT=4): the game's
// cell (r, c) is the CPC cell (r + ROW0, c + COL0) and its pixel (x, y)
// the CPC pixel (x + 8 COL0, y + 8 ROW0).
//
// UC-gfx-01..03, 05 and 06 run in USER_INIT, on the blank screen gfx_init() leaves;
// UC-gfx-04 (the screen hash, compared by the runner) in the second
// game-loop iteration (USER_GAME_LOOP), with the first screen drawn: the
// first iteration draws it at its end (check_loop_flags()).  The program
// ends there (rt_done).

#include <stdint.h>

#include "features.h"

#include "rage1/gfx.h"
#include "rage1/game_state.h"
#include "rage1/bullet.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

#define ROW0	GFX_JSP_ROW0
#define COL0	GFX_JSP_COL0

#define CPC_COLS	40
#define CPC_ROWS	25

// pen of the CPC screen pixel (x, y)
// (shifts, no multiplication: it runs some 40000 times)
static uint8_t pen_at( uint16_t x, uint8_t y ) {
    uint16_t row = y >> 3;
    uint8_t b = *(uint8_t *)( 0xC000 + ( (uint16_t) ( y & 7 ) << 11 ) + ( row << 6 ) + ( row << 4 ) + ( x >> 2 ) );
    b <<= ( x & 3 );
    return ( ( b & 0x80 ) ? 1 : 0 ) | ( ( b & 0x08 ) ? 2 : 0 );
}

// pen of pixel j of line l of an 8x8 cell graphic, as JSP takes it on CPC:
// CPC_MODE 1, 16 bytes, the left 4 pixels of the 8 lines then the right 4,
// in screen byte format; CPC_MODE 1_MONO, 8 bytes of 1 bpp, a set pixel is
// pen 1
#ifdef CPC_MODE1
#define TEXT_INK	CPC_TEXT_INK_PEN
#define TEXT_PAPER	CPC_TEXT_PAPER_PEN
static uint8_t tile_pen( const uint8_t *t, uint8_t l, uint8_t j ) {
    uint8_t b = t[ ( j < 4 ) ? l : 8 + l ];
    uint8_t k = j & 3;
    return ( ( b >> ( 7 - k ) ) & 1 ) | ( ( ( b >> ( 3 - k ) ) & 1 ) << 1 );
}
#else
#define TEXT_INK	1
#define TEXT_PAPER	0
static uint8_t tile_pen( const uint8_t *t, uint8_t l, uint8_t j ) {
    return ( t[ l ] >> ( 7 - j ) ) & 1;
}
#endif

// pixels of the CPC screen cell (r, c) that differ from graphic t (NULL:
// blank, every pixel pen 0)
static uint8_t cell_bad( uint8_t r, uint8_t c, const uint8_t *t ) {
    uint8_t l, j, n = 0;
    for ( l = 0; l < 8; l++ )
        for ( j = 0; j < 8; j++ )
            if ( pen_at( c * 8 + j, r * 8 + l ) != ( t ? tile_pen( t, l, j ) : 0 ) )
                n++;
    return n;
}

// the CPC cell (r, c) is blank, if it is on the screen (r, c may have
// wrapped below 0)
static void blank_if_on_screen( uint8_t r, uint8_t c, uint8_t check_no ) {
    if ( r < CPC_ROWS && c < CPC_COLS )
        rt_check_eq16( cell_bad( r, c, NULL ), 0, check_no );
}

////////////////////////////////////////////////////////////////////////////////
// UC-gfx-01: cell mapping.  gfx_tile_put() of a tile (a direct graphic
// pointer) at the game's corner cells and one in the middle, then
// gfx_update(): each is drawn at its CPC cell, pixel by pixel, and the 4
// cells around it stay blank (the ones off the game area too); then a blank
// tile at each leaves them blank again.  Checks 1 + 8 * position + n.
////////////////////////////////////////////////////////////////////////////////

#ifdef CPC_MODE1
static const uint8_t tile_a[ 16 ] = {
    0x81, 0x42, 0x24, 0x18, 0xF0, 0x0F, 0xAA, 0x55,
    0x18, 0x24, 0x42, 0x81, 0x0F, 0xF0, 0x55, 0xAA,
};
#else
static const uint8_t tile_a[ 8 ] = { 0x81, 0x42, 0x24, 0x18, 0xF0, 0x0F, 0xAA, 0x55 };
#endif

#define NUM_CELLS	5
static const uint8_t cell_pos[ NUM_CELLS ][ 2 ] = { { 0, 0 }, { 0, 31 }, { 23, 0 }, { 23, 31 }, { 11, 15 } };

static void case_gfx_01( void ) {
    uint8_t i, r, c, n;

    rt_case_begin( "UC-gfx-01" );

    for ( i = 0; i < NUM_CELLS; i++ )
        gfx_tile_put( cell_pos[ i ][ 0 ], cell_pos[ i ][ 1 ], GFX_DEFAULT_BG_ATTR, (gfx_tile_id_t) tile_a );
    gfx_update();
    for ( i = 0; i < NUM_CELLS; i++ ) {
        r = cell_pos[ i ][ 0 ] + ROW0;
        c = cell_pos[ i ][ 1 ] + COL0;
        n = 1 + i * 8;
        rt_check_eq16( cell_bad( r, c, tile_a ), 0, n );
        blank_if_on_screen( r - 1, c, n + 1 );
        blank_if_on_screen( r + 1, c, n + 2 );
        blank_if_on_screen( r, c - 1, n + 3 );
        blank_if_on_screen( r, c + 1, n + 4 );
    }

    for ( i = 0; i < NUM_CELLS; i++ )
        gfx_tile_put( cell_pos[ i ][ 0 ], cell_pos[ i ][ 1 ], GFX_DEFAULT_BG_ATTR, ' ' );
    gfx_update();
    for ( i = 0; i < NUM_CELLS; i++ )
        rt_check_eq16( cell_bad( cell_pos[ i ][ 0 ] + ROW0, cell_pos[ i ][ 1 ] + COL0, NULL ), 0, 1 + i * 8 + 5 );

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-gfx-02: pixel mapping.  The bullet sprite (one cell, Bullet01) is
// drawn by gfx_sprite_move_pixel() at a base position and its pens are
// read in a 24x24 window around it; at each offset (dx, dy) from the base,
// the window must hold the same pens moved by (dx, dy): every horizontal
// shift 0..8 and some vertical ones, so both the sub-byte shifts and the
// pixel lines of a cell are covered.  The second base is at the right edge
// of the 32x24 rect the sprite is clipped to, so the cells past its column
// 31 are not drawn: there the pixels at game x >= 256 must stay blank.
// Last, a NULL frame hides the sprite.
// Checks: 1, 2 on the base capture; 10 + 9 * k + dx for the offsets of
// base k (k: base 0 dy 0, 3, 7; base 1 dy 0, 5); 60 the hidden sprite; with
// CPC_FAST_SPRITES (#521), 61 a move waits for the redraw, 62 it is drawn
// without the redraw of cells, which writes jsp_frame_count.
////////////////////////////////////////////////////////////////////////////////

#define WIN	24

static uint8_t ref[ WIN ][ WIN ];

// game pixel (x, y) to CPC pixel
#define SX( x )	( (uint16_t) ( x ) + COL0 * 8 )
#define SY( y )	( (uint8_t) ( ( y ) + ROW0 * 8 ) )

static gfx_sprite_t *spr;
static uint8_t *spr_frame;
static gfx_rect_t clip32 = { 0, 0, 32, 24 };

static void spr_at( uint16_t x, uint16_t y ) {
    gfx_sprite_move_pixel( spr, &clip32, spr_frame, x, y );
    gfx_update();
}

// window at game pixel (wx, wy): pixels that differ from ref moved by (dx,
// dy), blank where that is off ref or at game x >= xlim
static uint16_t win_bad( uint16_t wx, uint8_t wy, uint8_t dx, uint8_t dy, uint16_t xlim ) {
    uint8_t i, j, want;
    uint16_t n = 0;
    for ( j = 0; j < WIN; j++ )
        for ( i = 0; i < WIN; i++ ) {
            want = 0;
            if ( i >= dx && j >= dy && wx + i < xlim )
                want = ref[ j - dy ][ i - dx ];
            if ( pen_at( SX( wx + i ), SY( wy + j ) ) != want )
                n++;
        }
    return n;
}

#define NUM_SHIFTS	5
static const uint8_t shift_base[ NUM_SHIFTS ]	= { 0, 0, 0, 1, 1 };
static const uint8_t shift_dy[ NUM_SHIFTS ]	= { 0, 3, 7, 0, 5 };
static const uint16_t base_x[ 2 ]		= { 64, 244 };
static const uint8_t base_y[ 2 ]		= { 64, 100 };

static void case_gfx_02( void ) {
    uint8_t i, j, k, dx, lit, out;
    uint16_t bx, wx;
    uint8_t by, wy;

    rt_case_begin( "UC-gfx-02" );

    spr = game_state.bullet.bullets[ 0 ].sprite;
    spr_frame = game_state.bullet.frames[ 0 ];

    // the base capture: at (64, 64), window from (60, 60); every lit pixel
    // inside the sprite's 8x8 cell, and some lit
    spr_at( base_x[ 0 ], base_y[ 0 ] );
    lit = 0;
    out = 0;
    for ( j = 0; j < WIN; j++ )
        for ( i = 0; i < WIN; i++ ) {
            ref[ j ][ i ] = pen_at( SX( base_x[ 0 ] - 4 + i ), SY( base_y[ 0 ] - 4 + j ) );
            if ( ref[ j ][ i ] ) {
                lit++;
                if ( i < 4 || i >= 12 || j < 4 || j >= 12 )
                    out++;
            }
        }
    rt_check( lit > 0, 1 );
    rt_check_eq16( out, 0, 2 );

    for ( k = 0; k < NUM_SHIFTS; k++ ) {
        bx = base_x[ shift_base[ k ] ];
        by = base_y[ shift_base[ k ] ];
        wx = bx - 4;
        wy = by - 4;
        for ( dx = 0; dx <= 8; dx++ ) {
            spr_at( bx + dx, by + shift_dy[ k ] );
            rt_check_eq16( win_bad( wx, wy, dx, shift_dy[ k ], 256 ), 0, 10 + 9 * k + dx );
        }
    }

#ifdef BUILD_FEATURE_CPC_FAST_SPRITES
    // JSP has the option: a move is kept for the redraw (#521)
    gfx_sprite_move_pixel( spr, &clip32, spr_frame, base_x[ 1 ], base_y[ 1 ] );
    rt_check( spr->flags.moved, 61 );
    // and the redraw draws it in one go
    spr_at( 64, 64 );
    spr_at( 65, 64 );
    jsp_frame_count = 0xAA;
    spr_at( 66, 64 );
    rt_check_eq16( jsp_frame_count, 0xAA, 62 );
    spr_at( base_x[ 1 ], base_y[ 1 ] );     // for check 60
#endif

    // hidden: the window at the last position is blank
    gfx_sprite_move_pixel( spr, &clip32, NULL, 0, 0 );
    gfx_update();
    for ( j = 0; j < WIN; j++ )
        for ( i = 0; i < WIN; i++ )
            ref[ j ][ i ] = 0;
    rt_check_eq16( win_bad( base_x[ 1 ] - 4, base_y[ 1 ] - 4, 0, 0, 256 ), 0, 60 );

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-gfx-03: font and text.
// - The font gfx_init() registers (#344, #353): the glyph of each character
//   33..127 (jsp_tile_table) has the pixels of the 8 bytes at 0x3800 + 8 ch,
//   the lower ROM's font on a CPC (under z88dk-ticks, the RAM there), in the
//   text pens: ink where the bit is set, paper where it is clear (in
//   CPC_MODE 1_MONO, pens 1 and 0).  Checks 1 (got/want: the character of
//   the first bad glyph), 2 (some pixel lit).
// - gfx_print_string() in a 10x3 rect at row 2, column 3: printable
//   characters from the rect origin, 22 r c (AT), 13 (next row), 16 n
//   (ink: read and ignored on CPC), and a character past the rect's right
//   edge not drawn.  Each cell holds its character's glyph, pixel by pixel.
//   Checks 10 + n.
// Variants nofont and pensnofont (CPC_ROM_FONT 0, #518): the same with every glyph blank
// (pen 0), and no check 2.
////////////////////////////////////////////////////////////////////////////////

#define FONT_FIRST	33

static gfx_rect_t text_rect = { 2, 3, 10, 3 };
static gfx_print_ctx_t text_ctx = GFX_PRINT_CTX_INIT( text_rect, GFX_DEFAULT_BG_ATTR );

// "Hi!", AT 1,8 "XYZ" (Z past the right edge), CR, ink 2, "q"
static const char text[] = "Hi!\x16\x01\x08XYZ\x0d\x10\x02q";

#define NUM_TEXT_CELLS	8
// row, col (game cells), character (0: blank)
static const uint8_t text_cells[ NUM_TEXT_CELLS ][ 3 ] = {
    { 2, 3, 'H' }, { 2, 4, 'i' }, { 2, 5, '!' }, { 2, 6, 0 },
    { 3, 11, 'X' }, { 3, 12, 'Y' }, { 3, 13, 0 }, { 4, 3, 'q' },
};

static void case_gfx_03( void ) {
    const uint8_t *g, *rom;
    uint8_t ch, l, j, bad, first_bad, lit;

    rt_case_begin( "UC-gfx-03" );

    first_bad = 0;
    lit = 0;
    for ( ch = FONT_FIRST; ch < 128; ch++ ) {
        g = jsp_tile_table[ ch ];
        rom = (const uint8_t *) ( 0x3800 + 8 * (uint16_t) ch );
        bad = 0;
        for ( l = 0; l < 8; l++ )
            for ( j = 0; j < 8; j++ ) {
#ifdef BUILD_FEATURE_CPC_NO_ROM_FONT
                if ( tile_pen( g, l, j ) )
#else
                if ( tile_pen( g, l, j ) != ( ( ( rom[ l ] >> ( 7 - j ) ) & 1 ) ? TEXT_INK : TEXT_PAPER ) )
#endif
                    bad = 1;
                if ( ( rom[ l ] >> ( 7 - j ) ) & 1 )
                    lit = 1;
            }
        if ( bad && ! first_bad )
            first_bad = ch;
    }
    rt_check_eq16( first_bad, 0, 1 );
#ifndef BUILD_FEATURE_CPC_NO_ROM_FONT
    rt_check( lit, 2 );
#endif

    gfx_print_set_pos( &text_ctx, 0, 0 );
    gfx_print_string( &text_ctx, (char *) text );
    gfx_update();
    for ( l = 0; l < NUM_TEXT_CELLS; l++ ) {
        ch = text_cells[ l ][ 2 ];
        rt_check_eq16( cell_bad( text_cells[ l ][ 0 ] + ROW0, text_cells[ l ][ 1 ] + COL0,
                                 ch ? jsp_tile_table[ ch ] : NULL ), 0, 10 + l );
    }

    gfx_clear_rect( &text_rect, GFX_DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE );
    gfx_update();

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-gfx-04: the screen hash.  With the first screen drawn (the Wall1x1
// obstacle, the hero, the 3 lives), the 16K of CPC screen memory hashed
// (32-bit FNV-1a); the runner compares it with
// ref/UC-gfx-04@<variant>@<target>.hash.  Nothing on that screen depends
// on the font, which under z88dk-ticks is whatever the binary holds at
// 0x3800, nor on the time.
////////////////////////////////////////////////////////////////////////////////

static void case_gfx_04( void ) {
    const uint8_t *p = (const uint8_t *) 0xC000;
    uint32_t h = 2166136261UL;

    gfx_update();
    do {
        h ^= *p++;
        h *= 16777619UL;
    } while ( p );     // to 0xFFFF, then p wraps to 0
    rt_hash( "UC-gfx-04", h );
}

#ifdef BUILD_FEATURE_CPC_MONO_SPRITE_PENS
////////////////////////////////////////////////////////////////////////////////
// UC-gfx-05 (#514): gfx_sprite_set_color() picks the sprite's pen: the
// bullet sprite is drawn in the pen of a colour of CPC_PALETTE, and in the
// nearest one for a colour that is not there (INK_RED, and INK_BLACK, which
// must not be pen 0), with the pixels it has in pen 1.  Checks: 1, 2 a
// sprite whose colour was never set is in pen 1; 3 + 4 * k + n for colour k:
// the pixels in its pen, the ones in pen 0, a tile in the next cell drawn
// as it is and, with the sprite over half of it, the tile's others in pen 1.
////////////////////////////////////////////////////////////////////////////////

#define NUM_PEN_COLORS	6
static const uint8_t pen_color[ NUM_PEN_COLORS ] = {
    INK_WHITE | BRIGHT, INK_RED | BRIGHT, INK_CYAN | BRIGHT, INK_RED, INK_WHITE | BRIGHT, INK_BLACK
};
static const uint8_t color_pen[ NUM_PEN_COLORS ] = { 2, 3, 1, 3, 2, 3 };

// pixels of the 8x8 square at game pixel (x, y) in pen p
static uint8_t count_pen( uint16_t x, uint8_t y, uint8_t p ) {
    uint8_t i, j, n = 0;
    for ( j = 0; j < 8; j++ )
        for ( i = 0; i < 8; i++ )
            if ( pen_at( SX( x + i ), SY( y + j ) ) == p )
                n++;
    return n;
}

static void case_gfx_05( void ) {
    uint8_t k, lit;

    rt_case_begin( "UC-gfx-05" );

    spr_at( 64, 64 );
    lit = count_pen( 64, 64, 1 );
    rt_check( lit > 0, 1 );
    rt_check_eq16( count_pen( 64, 64, 0 ), 64 - lit, 2 );

    gfx_tile_put( 8, 9, GFX_DEFAULT_BG_ATTR, (gfx_tile_id_t) tile_a );
    for ( k = 0; k < NUM_PEN_COLORS; k++ ) {
        gfx_sprite_set_color( spr, pen_color[ k ] );
        spr_at( 64, 64 );
        rt_check_eq16( count_pen( 64, 64, color_pen[ k ] ), lit, 3 + 4 * k );
        rt_check_eq16( count_pen( 64, 64, 0 ), 64 - lit, 4 + 4 * k );
        rt_check_eq16( cell_bad( 8 + ROW0, 9 + COL0, tile_a ), 0, 5 + 4 * k );
        spr_at( 68, 64 );
        rt_check( count_pen( 72, 64, 1 ) > 0, 6 + 4 * k );
    }

    gfx_tile_put( 8, 9, GFX_DEFAULT_BG_ATTR, ' ' );
    gfx_sprite_move_pixel( spr, &clip32, NULL, 0, 0 );
    gfx_update();
    rt_case_end();
}
#endif

#ifdef BUILD_FEATURE_CPC_SPRITE_SECOND_PEN
////////////////////////////////////////////////////////////////////////////////
// UC-gfx-06: CPC_SPRITE_SECOND_PEN.  A sprite of one cell with the four kinds
// of pixel in each line, over a cell of pen 1: mask 1 and graph 0 shows the
// tile, mask 0 and graph 0 is pen 0, mask 0 and graph 1 the sprite's pen, and
// both 1 the second pen, jsp_mono_second_pen, which is 1 at the start.  Checks:
// 1 that value; 2 + n the wrong pixels for the n-th of the sprite's colours (its
// pens 1 to 3), of the second pens 0 to 3 and of the places 0, 1, 2 and 5
// pixels to the right of the tile's cell.
////////////////////////////////////////////////////////////////////////////////

// mask, graph; blank lines above and below, that the shifted sprite reads
#define BLANK8		0xFF,0, 0xFF,0, 0xFF,0, 0xFF,0, 0xFF,0, 0xFF,0, 0xFF,0, 0xFF,0
#define KINDS2		0xCC,0x55, 0x33,0xAA
static const uint8_t second_frame[] = { BLANK8, KINDS2, KINDS2, KINDS2, KINDS2, BLANK8 };
static const uint8_t second_color[ 3 ] = { INK_CYAN | BRIGHT, INK_WHITE | BRIGHT, INK_RED | BRIGHT };
static const uint8_t second_dx[ 4 ] = { 0, 1, 2, 5 };
static const uint8_t solid_tile[ 8 ] = { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };

static void case_gfx_06( void ) {
    uint8_t p, q, k, x, y, m, g, want, bad, n = 2;

    rt_case_begin( "UC-gfx-06" );
    rt_check_eq16( jsp_mono_second_pen, 1, 1 );
    gfx_tile_put( 8, 8, GFX_DEFAULT_BG_ATTR, (gfx_tile_id_t) solid_tile );
    for ( p = 1; p <= 3; p++ ) {
        gfx_sprite_set_color( spr, second_color[ p - 1 ] );
        for ( q = 0; q < 4; q++ ) {
            jsp_mono_second_pen = q;
            for ( k = 0; k < 4; k++, n++ ) {
                gfx_sprite_move_pixel( spr, &clip32, (uint8_t *) second_frame + 16, 64 + second_dx[ k ], 64 );
                gfx_update();
                bad = 0;
                for ( y = 0; y < 8; y++ )
                    for ( x = 0; x < 16; x++ ) {
                        want = x < 8;
                        if ( x >= second_dx[ k ] && x < second_dx[ k ] + 8 ) {
                            m = ( y & 1 ? 0x33 : 0xCC ) << ( x - second_dx[ k ] ) & 0x80;
                            g = ( y & 1 ? 0xAA : 0x55 ) << ( x - second_dx[ k ] ) & 0x80;
                            if ( g )
                                want = m ? q : p;
                            else if ( ! m )
                                want = 0;
                        }
                        if ( pen_at( SX( 64 + x ), SY( 64 + y ) ) != want )
                            bad++;
                    }
                rt_check_eq16( bad, 0, n );
            }
        }
    }

    jsp_mono_second_pen = 1;
    gfx_tile_put( 8, 8, GFX_DEFAULT_BG_ATTR, ' ' );
    gfx_sprite_move_pixel( spr, &clip32, NULL, 0, 0 );
    gfx_update();
    rt_case_end();
}
#endif

void gfx_user_init( void ) {
    case_gfx_01();
    case_gfx_02();
    case_gfx_03();
#ifdef BUILD_FEATURE_CPC_MONO_SPRITE_PENS
    case_gfx_05();
#endif
#ifdef BUILD_FEATURE_CPC_SPRITE_SECOND_PEN
    case_gfx_06();
#endif
}

static uint8_t loops;

void gfx_user_game_loop( void ) {
    if ( ++loops < 2 )
        return;
    case_gfx_04();
    rt_done();
}

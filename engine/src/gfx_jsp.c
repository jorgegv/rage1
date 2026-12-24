////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// ZX arch include routed through the platform shim (byte-identical on ZX,
// see rage1/platform.h).
#include "rage1/platform.h"

#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/debug.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_GFX_BACKEND_JSP

// Pool storage.  The recompositing JSP model needs no per-sprite drawing
// buffers — the pool is simply an array of sprite descriptors.
static struct jsp_sprite_s _sprite_pool[ GFX_JSP_MAX_SPRITES ];

#ifdef GFX_JSP_CPC

// CPC (JSP v0.3.0, #339): CPC_MODE 1_MONO, 1 (4 colours, #352),
// 1_IMASK (1 with graph-only sprites, pen 0 transparent, #399), 2
// (80x25 cells in two colours, the ZX 1 bpp cells as they are, #430), 0
// (20x25 cells in 16 colours, #431) and 0_IMASK (0 with graph-only sprites,
// pen 0 transparent, #432)
#if !defined( CPC_MODE1_MONO ) && !defined( CPC_MODE1 ) && !defined( CPC_MODE1_IMASK ) && !defined( CPC_MODE2 ) && !defined( CPC_MODE0 ) && !defined( CPC_MODE0_IMASK )
#error "gfx_jsp: the CPC backend supports CPC_MODE 1_MONO, 1, 1_IMASK, 2, 0 and 0_IMASK only"
#endif

// the gate array's video mode
#if defined( CPC_MODE2 )
#define GFX_JSP_CPC_VIDEO_MODE  2
#elif defined( CPC_MODE0 ) || defined( CPC_MODE0_IMASK )
#define GFX_JSP_CPC_VIDEO_MODE  0
#else
#define GFX_JSP_CPC_VIDEO_MODE  1
#endif

// the modes whose pens datagen gives (CPC_PALETTE_INKS in features.h): 4
// in mode 1, 16 in mode 0; the others use the two of DEFAULT_BG_ATTR
#if defined( CPC_MODE1 ) || defined( CPC_MODE1_IMASK )
#define GFX_JSP_CPC_PENS        4
#elif defined( CPC_MODE0 ) || defined( CPC_MODE0_IMASK )
#define GFX_JSP_CPC_PENS        16
#endif

// the pens whose inks come from CPC_PALETTE_INKS: those, and the 4 of a
// CPC_MODE1_MONO game with a CPC_PALETTE, whose sprites are drawn in pens 1-3
// (JSP_MONO_PENS) and its cells and text in pens 0 and 1
#if defined( GFX_JSP_CPC_PENS )
#define GFX_JSP_CPC_INKS        GFX_JSP_CPC_PENS
#elif defined( BUILD_FEATURE_CPC_MONO_SPRITE_PENS )
#define GFX_JSP_CPC_INKS        4
#endif

// JSP_CELL_BYTES zeros: as wide as a cell of any mode (MONO reads 8 of them).
// Not const: jsp_init() takes a non-const pointer
static uint8_t _blank_tile[ JSP_CELL_BYTES ] = { 0 };

// video mode, palette and border: the program's job on CPC (JSP's
// doc/CPC-USAGE.md §5), with the primitives of engine/src/cpc/cpct_video.asm
extern void cpct_setVideoMode( uint8_t mode )                __z88dk_fastcall;
extern void cpct_setPALColour( uint8_t pen, uint8_t hw_ink ) __z88dk_callee;
extern void cpct_setBorder( uint8_t hw_ink )                 __z88dk_fastcall;

// CPC hardware inks of the ZX colours 0..7, then of the same colours with
// BRIGHT: the firmware colours of the table in lib/RAGE/Datagen/ColorTokens.pm
// (black 0, blue 1, red 3, magenta 4, green 9, cyan 10, yellow 12, white 13;
// bright: 0, 2, 6, 8, 18, 20, 24, 26) as gate array ink numbers
static const uint8_t _cpc_ink[ 16 ] = {
    0x14, 0x04, 0x1C, 0x18, 0x16, 0x06, 0x1E, 0x00,
    0x14, 0x15, 0x0C, 0x0D, 0x12, 0x13, 0x0A, 0x0B,
};

// the border in the CPC ink of ZX colour 0..7
void gfx_jsp_cpc_set_border( uint8_t color ) __z88dk_fastcall {
    cpct_setBorder( _cpc_ink[ color & 0x07 ] );
}

// The font (#344).  JSP has none on the CPC, so the firmware's is copied
// from the lower ROM: 256 chars at 0x3800, 8 bytes each, top row first,
// leftmost pixel in bit 7 (the same in the 464, 664 and 6128 ROMs), which
// is a 1 bpp cell as CPC_MODE1_MONO and CPC_MODE2 draw it.  Chars 33-127
// are copied to RAM and registered, so that 32-127 start as a ROM font as
// on ZX (32 is JSP's blank cell).  CPC_MODE1 (#353) expands each glyph in place to a
// 16-byte mode 1 cell, in the text pens datagen gives in features.h;
// CPC_MODE0 (#431) to a 32-byte mode 0 cell.  With CPC_ROM_FONT 0 (#518)
// all this is left out, and those chars start as JSP's blank cell.
#ifndef BUILD_FEATURE_CPC_NO_ROM_FONT
#define CPC_FONT_FIRST          33
#define CPC_FONT_CHARS          ( 128 - CPC_FONT_FIRST )
#define CPC_GLYPH_BYTES         ( 8 * GFX_JSP_CELL_BYTECOLS )
static uint8_t _cpc_font[ CPC_FONT_CHARS * CPC_GLYPH_BYTES ];

// the gate array's mode and ROM byte, both ROMs off (cpct_video.asm)
extern uint8_t cpct_mode_rom_status;

// Copies the font with the lower ROM paged in and interrupts off.  While
// the ROM is in, 0x0000-0x3FFF reads the ROM, where the code and the stack
// may be.
// fastcall: L = cpct_mode_rom_status
#pragma save
// disable "unreferenced function argument" warning
#pragma disable_warning 85
#ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
// Memory map S (#412): the stack is below 0x4000, under the lower ROM, and
// the program is at 0x8000-0xFFFF.  So the copy runs in place, and touches
// no stack while the ROM is in.
static void _cpc_copy_rom_font( uint8_t rmr ) __z88dk_fastcall __naked {
    __asm
    ld a,i                  ;; P/V = IFF2
    push af
    di
    ld a,l                  ;; a = the mode byte, both ROMs off
    ld c,a
    res 2,c                 ;; c = the mode byte, lower ROM on
    ld b,0x7f
    out (c),c               ;; lower ROM on
    ld hl,0x3800 + 8 * CPC_FONT_FIRST
    ld de,__cpc_font
    ld bc,8 * CPC_FONT_CHARS
    ldir
    ld b,0x7f
    out (c),a               ;; lower ROM off
    pop af
    ret po                  ;; interrupts were off
    ei
    ret
    __endasm;
}
#else
// cpc-flat: the stack is at 0x0040-0x00FF, below the program (#456, #459),
// under the lower ROM, and the program may be too.  So the copy code runs
// from the start of JSP's tables, JSP_CPC_DATA_START, which is the BTT,
// _jsp_btt (above 0x4000 in every CPC_MODE), before jsp_init() clears them
// (gfx_init), and touches no stack while the ROM is in: the call pushes its
// return before the ROM is paged in, and the ret pops it after the ROM is
// out (#459).  (The asm takes _jsp_btt: JSP_CPC_DATA_START would bring the
// // comments of JSP's own macros into it)
#if JSP_CPC_DATA_START < 0x4000
#error "the ROM font copy runs from the start of the JSP tables, which must be at 0x4000 or above, out of the lower ROM"
#endif
static void _cpc_copy_rom_font( uint8_t rmr ) __z88dk_fastcall __naked {
    __asm
    extern _jsp_btt
    ld a,i                  ;; P/V = IFF2
    push af
    di
    ld a,l                  ;; a = the mode byte, both ROMs off
    ld hl,cpcf_code
    ld de,_jsp_btt
    ld bc,cpcf_len
    ldir                    ;; the copy code to the BTT
    ld c,a
    res 2,c                 ;; c = the mode byte, lower ROM on
    ld de,__cpc_font
    call _jsp_btt
    pop af
    ret po                  ;; interrupts were off
    ei
    ret
cpcf_code:
    ld b,0x7f
    out (c),c               ;; lower ROM on
    ld hl,0x3800 + 8 * CPC_FONT_FIRST
    ld bc,8 * CPC_FONT_CHARS
    ldir
    ld b,0x7f
    out (c),a               ;; lower ROM off
    ret
cpcf_end:
    defc cpcf_len = cpcf_end - cpcf_code
    __endasm;
}
#endif
#pragma restore

#if defined( CPC_MODE1 ) || defined( CPC_MODE1_IMASK )
// a mode 1 byte with the 4 pixels of nibble n (leftmost in bit 3) in pen p:
// pen bit 0 of the pixels in bits 7-4, pen bit 1 in bits 3-0
static uint8_t _m1_nibble( uint8_t n, uint8_t p ) {
    return (uint8_t)( ( ( p & 1 ) ? ( n << 4 ) : 0 ) | ( ( p & 2 ) ? n : 0 ) );
}

// the 8-byte glyphs at the start of _cpc_font to 16-byte mode 1 cells
// (left byte column, then right), the last glyph first so that none is
// written over before it is read
static void _cpc_font_expand( void ) {
    uint8_t g[ 8 ];
    uint8_t *dst;
    uint8_t i, l, b;
    i = CPC_FONT_CHARS;
    while ( i-- ) {
        for ( l = 0; l < 8; l++ )
            g[ l ] = _cpc_font[ i * 8 + l ];
        dst = &_cpc_font[ i * 16 ];
        for ( l = 0; l < 8; l++ ) {
            b = g[ l ];
            dst[ l ]     = _m1_nibble( b >> 4, CPC_TEXT_INK_PEN ) | _m1_nibble( ( ~b >> 4 ) & 0x0F, CPC_TEXT_PAPER_PEN );
            dst[ l + 8 ] = _m1_nibble( b & 0x0F, CPC_TEXT_INK_PEN ) | _m1_nibble( ~b & 0x0F, CPC_TEXT_PAPER_PEN );
        }
    }
}

#endif

#if defined( CPC_MODE0 ) || defined( CPC_MODE0_IMASK )
// a mode 0 byte with its left pixel in pen p: the gate array reads pen bits
// 0, 1, 2 and 3 of the left pixel from bits 7, 3, 5 and 1 (those of the
// right pixel are one bit lower).  The uint8_t cast keeps the right pixel's
// ">> 1" a logical shift: without it SDCC folds _M0_LEFT( 1 ) >> 1 to 0xC0,
// not 0x40, which set the left pixel of a byte with the right one (#447)
#define _M0_LEFT( p )   ( (uint8_t)( ( ( (p) & 1 ) << 7 ) | ( ( (p) & 2 ) << 2 ) | ( ( (p) & 4 ) << 3 ) | ( ( (p) & 8 ) >> 2 ) ) )

// the 8-byte glyphs at the start of _cpc_font to 32-byte mode 0 cells
// (4 byte columns, left to right, 8 lines each), the last glyph first so
// that none is written over before it is read
static void _cpc_font_expand( void ) {
    uint8_t g[ 8 ];
    uint8_t *dst;
    uint8_t i, l, c, b;
    i = CPC_FONT_CHARS;
    while ( i-- ) {
        for ( l = 0; l < 8; l++ )
            g[ l ] = _cpc_font[ i * 8 + l ];
        dst = &_cpc_font[ i * 32 ];
        for ( c = 0; c < 4; c++ ) {
            for ( l = 0; l < 8; l++ ) {
                b = (uint8_t)( g[ l ] << ( 2 * c ) );
                *dst++ = ( ( b & 0x80 ) ? _M0_LEFT( CPC_TEXT_INK_PEN ) : _M0_LEFT( CPC_TEXT_PAPER_PEN ) )
                       | ( ( b & 0x40 ) ? ( _M0_LEFT( CPC_TEXT_INK_PEN ) >> 1 ) : ( _M0_LEFT( CPC_TEXT_PAPER_PEN ) >> 1 ) );
            }
        }
    }
}
#endif
#endif // BUILD_FEATURE_CPC_NO_ROM_FONT

#ifdef GFX_JSP_CPC_INKS
// the gate array inks of pens 0-3, 0-15 in mode 0 (CPC_PALETTE, or
// datagen's choice)
static const uint8_t _cpc_palette[ GFX_JSP_CPC_INKS ] = { CPC_PALETTE_INKS };
#endif

// the whole CPC screen, in its own cells
static struct jsp_rect _cpc_screen = { 0, 0, JSP_GRID_COLS, JSP_GRID_ROWS };

// the game's start pens and border (see gfx_init); CPC_MODE1_MONO without a
// CPC_PALETTE and CPC_MODE2 read bg_attr and bright, the others ch, from the
// caller
#ifdef GFX_JSP_CPC_INKS
#define _CPC_START_INKS() \
    for ( ch = 0; ch < GFX_JSP_CPC_INKS; ch++ ) \
        cpct_setPALColour( ch, _cpc_palette[ ch ] ); \
    gfx_set_border( GFX_BLACK )
#else
#define _CPC_START_INKS() \
    cpct_setPALColour( 0, _cpc_ink[ bright + ( ( bg_attr >> 3 ) & 0x07 ) ] ); \
    cpct_setPALColour( 1, _cpc_ink[ bright + ( bg_attr & 0x07 ) ] ); \
    gfx_set_border( GFX_BLACK )
#endif

#ifdef BUILD_FEATURE_FLOW_RULE_ACTION_CPC_SET_INK
// CPC_SET_INK changes them while a game runs (#433): main() sets them back
// when each game ends
void gfx_jsp_cpc_start_inks( void ) {
#ifdef GFX_JSP_CPC_INKS
    uint8_t ch;
#else
    gfx_attr_t bg_attr = GFX_DEFAULT_BG_ATTR;
    uint8_t bright = ( bg_attr & BRIGHT ) ? 8 : 0;
#endif
    _CPC_START_INKS();
}
#endif

// Mode 1 (mode 2 in CPC_MODE2, 0 in CPC_MODE0), and its pens: in
// CPC_MODE1_MONO and CPC_MODE2 the two from the game's default attribute:
// pen 0 (clear pixels) its paper, pen 1 (set pixels) its ink, BRIGHT for
// both; in CPC_MODE1, and CPC_MODE1_MONO with a CPC_PALETTE (#514), the 4 of
// the game's palette, in CPC_MODE0 its 16.
// All set before the first redraw, which paints every cell of the 40x25
// grid, 80x25 in mode 2, 20x25 in mode 0 (the whole visible screen, also
// the cells outside the game's when CPC_SCREEN_POSITION moves it).
void gfx_init( gfx_attr_t bg_attr, uint8_t bg_char ) {
#ifndef GFX_JSP_CPC_INKS
    uint8_t bright = ( bg_attr & BRIGHT ) ? 8 : 0;
#endif
#if defined( GFX_JSP_CPC_INKS ) || !defined( BUILD_FEATURE_CPC_NO_ROM_FONT )
    uint8_t ch;
#endif
    (void) bg_char;
    cpct_setVideoMode( GFX_JSP_CPC_VIDEO_MODE );
    _CPC_START_INKS();
#ifndef BUILD_FEATURE_CPC_NO_ROM_FONT
    // before jsp_init(): on cpc-flat the copy runs from JSP's tables (#459)
    _cpc_copy_rom_font( cpct_mode_rom_status );
#endif
    jsp_init( _blank_tile, bg_attr );
#ifndef BUILD_FEATURE_CPC_NO_ROM_FONT
#ifdef GFX_JSP_CPC_PENS
    _cpc_font_expand();
#endif
    for ( ch = CPC_FONT_FIRST; ch < 128; ch++ )
        jsp_tile_register( ch, &_cpc_font[ ( ch - CPC_FONT_FIRST ) * CPC_GLYPH_BYTES ] );
#endif
    jsp_sprite_pool_init( _sprite_pool, GFX_JSP_MAX_SPRITES );
    jsp_invalidate_rect( &_cpc_screen );
    gfx_update();
}

#ifdef GFX_JSP_SCREEN_MOVED
// CPC_SCREEN_POSITION (#347): rects and positions given to JSP in CPC
// screen cells, the game's moved by GFX_JSP_ROW0, GFX_JSP_COL0 (gfx_jsp.h)

// rect in CPC screen cells
static void _cpc_rect( struct jsp_rect *dst, gfx_rect_t *src ) {
    dst->row    = src->row + GFX_JSP_ROW0;
    dst->col    = src->col + GFX_JSP_COL0;
    dst->width  = src->width;
    dst->height = src->height;
}

// for the calls that read the rect only while they run
static struct jsp_rect _rect;

void gfx_jsp_invalidate( gfx_rect_t *rect ) __z88dk_fastcall {
    _cpc_rect( &_rect, rect );
    jsp_invalidate_rect( &_rect );
}

void gfx_jsp_clear_rect( gfx_rect_t *rect, gfx_attr_t attr, uint8_t ch, uint8_t flags ) {
    _cpc_rect( &_rect, rect );
    jsp_clear_rect( &_rect, attr, ch, flags );
}

// JSP keeps a sprite's clip rect and reads it at every redraw: one per sprite
static struct jsp_rect _sprite_clip[ GFX_JSP_MAX_SPRITES ];
#endif // GFX_JSP_SCREEN_MOVED

#else // ZX

// not const: jsp_init() takes a non-const pointer
static uint8_t _blank_tile[8] = {0,0,0,0,0,0,0,0};

void gfx_init( gfx_attr_t bg_attr, uint8_t bg_char ) {
    (void) bg_char;
    gfx_set_border( GFX_BLACK );
    jsp_init( _blank_tile, bg_attr );
    jsp_sprite_pool_init( _sprite_pool, GFX_JSP_MAX_SPRITES );
    gfx_invalidate( &full_screen );
    gfx_update();
}

#endif // GFX_JSP_CPC

// rows and cols in 8x8 cells; a JSP sprite counts its width in bytes of its
// graphic (GFX_JSP_CELL_BYTECOLS per cell on CPC, gfx_jsp.h)
gfx_sprite_t *gfx_sprite_create( uint8_t rows, uint8_t cols ) {
#ifdef GFX_JSP_CPC
    cols = (uint8_t)( cols * GFX_JSP_CELL_BYTECOLS );
#endif
    gfx_sprite_t *s = jsp_sprite_alloc( rows, cols );
    DEBUG_ASSERT( s, PANIC_SPRITE_IS_NULL );
    return s;
}

#ifdef BUILD_FEATURE_CPC_MONO_SPRITE_PENS
// the pen of each ZX colour, then of the same with BRIGHT
static const uint8_t _cpc_sprite_pen[ 16 ] = { CPC_MONO_SPRITE_PENS };
#endif

void gfx_sprite_set_color( gfx_sprite_t *s, gfx_attr_t color ) {
#ifdef BUILD_FEATURE_CPC_MONO_SPRITE_PENS
    color = _cpc_sprite_pen[ ( color & 0x07 ) | ( ( color & BRIGHT ) ? 8 : 0 ) ];
#endif
    // 0xF8 mask: preserve PAPER and BRIGHT bits, replace INK only
    // (matches SP1's attr_mask = 0xF8 used in sprite.c)
    jsp_sprite_set_color( s, color, 0xF8 );
}

// Moves like sp1_MoveSprPix: the cells of the sprite outside clip are not
// drawn (JSP's per-cell clip, jsp_sprite_s.clip).  A NULL frame hides the
// sprite (jsp_sprite_park), its position unchanged.
void gfx_jsp_move_sprite_clipped( gfx_sprite_t *s, gfx_rect_t *clip,
                                   uint8_t *frame, gfx_xpos_t x, gfx_ypos_t y )
{
    if ( frame == NULL ) {
        jsp_sprite_park( s );
        return;
    }
#ifdef GFX_JSP_SCREEN_MOVED
    {
        // the sprite's slot: s->clip once set, else (NULL: the first
        // move since jsp_sprite_alloc, which clears it) found by its index,
        // a 16-bit division done once per sprite
        struct jsp_rect *c = s->clip;
        if ( c == NULL )
            c = &_sprite_clip[ s - _sprite_pool ];
        _cpc_rect( c, clip );
        clip = c;
        x += GFX_JSP_COL0 * 8;
        y += GFX_JSP_ROW0 * 8;
    }
#endif
    jsp_sprite_set_clip( s, clip );
#if defined( CPC_MODE1_IMASK ) || defined( CPC_MODE0_IMASK )
    jsp_move_sprite_imask_frame( s, frame, x, y );
#else
    jsp_move_sprite_mask2_frame( s, frame, x, y );
#endif
}

// Prints like sp1_PrintString with the flags of GFX_PRINT_CTX_INIT: ctx->row
// and ctx->col are relative to ctx->clip (never NULL), characters outside the
// rect are not drawn (no wrap), and the SP1 control codes used by RAGE1 and
// its games are handled: 13 (carriage return), 16 n (ink), 19 n (bright),
// 22 r c (AT, relative to the rect).  Other codes < 32 are ignored.
// On CPC the rect is moved by CPC_SCREEN_POSITION (#347) as gfx_tile_put is,
// and the colour codes 16 and 19 are read and do nothing: they change
// ctx->attr, which jsp_tile_put ignores there (#344).
//
// Implemented below in asm to keep it small (the 128K JSP build has little
// room left below 0xC000).  Equivalent C:
//
// void gfx_jsp_print_string( gfx_print_ctx_t *ctx, char *str ) {
//     uint8_t ch;
//     while ( ( ch = *str++ ) ) {
//         if ( ch >= 32 ) {
//             if ( ( ctx->row < ctx->clip->height ) && ( ctx->col < ctx->clip->width ) )
//                 jsp_tile_put( ctx->clip->row + ctx->row, ctx->clip->col + ctx->col, ctx->attr, ch );
//             ctx->col++;
//         } else if ( ch == 13 ) {
//             ctx->col = 0;
//             ctx->row++;
//         } else if ( ch == 16 )
//             ctx->attr = ( ctx->attr & 0xF8 ) | ( *str++ & 0x07 );
//         else if ( ch == 19 )
//             ctx->attr = ( *str++ & 0x01 ) ? ( ctx->attr | BRIGHT ) : ( ctx->attr & ~BRIGHT );
//         else if ( ch == 22 ) {
//             ctx->row = *str++;
//             ctx->col = *str++;
//         }
//     }
// }

#pragma save
// disable "unreferenced function argument" warning
#pragma disable_warning 85
void gfx_jsp_print_string( gfx_print_ctx_t *ctx, char *str ) __naked {
    __asm
    push ix
    ld hl,4
    add hl,sp
    ld e,(hl)
    inc hl
    ld d,(hl)               ;; de = ctx
    inc hl
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a                  ;; hl = str
    push de
    pop ix                  ;; ix = ctx: +0 clip, +2 attr, +3 row, +4 col
gjps_loop:
    ld a,(hl)
    inc hl
    or a
    jp Z,gjps_done
    cp 32
    jr NC,gjps_char
    cp 13
    jr Z,gjps_cr
    cp 16
    jr Z,gjps_ink
    cp 19
    jr Z,gjps_bright
    cp 22
    jr NZ,gjps_loop
    ld a,(hl)               ;; 22: AT row col
    inc hl
    ld (ix+3),a
    ld a,(hl)
    inc hl
    ld (ix+4),a
    jr gjps_loop
gjps_cr:
    ld (ix+4),0
    inc (ix+3)
    jr gjps_loop
gjps_ink:
    ld a,(ix+2)
    and 0xf8
    ld c,a
    ld a,(hl)
    inc hl
    and 0x07
    or c
    ld (ix+2),a
    jr gjps_loop
gjps_bright:
    ld a,(hl)
    inc hl
    res 6,(ix+2)
    rra
    jr NC,gjps_loop
    set 6,(ix+2)
    jr gjps_loop
gjps_char:
    push hl                 ;; save str
    ld d,a                  ;; d = ch
    ld b,(ix+3)             ;; b = row
    ld e,(ix+4)             ;; e = col
    inc (ix+4)
    ld l,(ix+0)
    ld h,(ix+1)             ;; hl = clip: +0 row, +1 col, +2 width, +3 height
    inc hl
    inc hl
    ld a,e
    cp (hl)
    jr NC,gjps_noput        ;; col >= width
    inc hl
    ld a,b
    cp (hl)
    jr NC,gjps_noput        ;; row >= height
    dec hl
    dec hl
    dec hl
    ld a,b
    add a,(hl)
#ifdef GFX_JSP_SCREEN_MOVED
    add a,GFX_JSP_ROW0
#endif
    ld b,a                  ;; b = clip row + row
    inc hl
    ld a,e
    add a,(hl)
#ifdef GFX_JSP_SCREEN_MOVED
    add a,GFX_JSP_COL0
#endif
    ld e,a                  ;; e = clip col + col
    ld l,d
    ld h,0
    push hl                 ;; tile = ch
    ld d,(ix+2)
    push de                 ;; col, attr
    ld a,b
    push af
    inc sp                  ;; row
    call _jsp_tile_put
    pop af
    pop af
    inc sp
gjps_noput:
    pop hl                  ;; restore str
    jp gjps_loop
gjps_done:
    pop ix
    ret
    __endasm;
}
#pragma restore

#endif // BUILD_FEATURE_GFX_BACKEND_JSP

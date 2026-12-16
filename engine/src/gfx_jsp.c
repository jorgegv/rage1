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

// CPC (JSP v0.3.0, #339).  Only CPC_MODE 1_MONO exists so far.
#ifndef CPC_MODE1_MONO
#error "gfx_jsp: the CPC backend supports CPC_MODE 1_MONO only"
#endif

// JSP_CELL_BYTES zeros: as wide as a cell of any mode (MONO reads 8 of them)
static const uint8_t _blank_tile[ JSP_CELL_BYTES ] = { 0 };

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

// Mode 1, and the two pens of CPC_MODE1_MONO from the game's default
// attribute: pen 0 (clear pixels) its paper, pen 1 (set pixels) its ink,
// BRIGHT for both.  All set before the first redraw, which paints every cell
// of the 40x25 grid (the whole visible screen).
void gfx_init( gfx_attr_t bg_attr, uint8_t bg_char ) {
    uint8_t bright = ( bg_attr & BRIGHT ) ? 8 : 0;
    (void) bg_char;
    cpct_setVideoMode( 1 );
    cpct_setPALColour( 0, _cpc_ink[ bright + ( ( bg_attr >> 3 ) & 0x07 ) ] );
    cpct_setPALColour( 1, _cpc_ink[ bright + ( bg_attr & 0x07 ) ] );
    gfx_set_border( GFX_BLACK );
    jsp_init( (uint8_t *)_blank_tile, bg_attr );
    jsp_sprite_pool_init( _sprite_pool, GFX_JSP_MAX_SPRITES );
    gfx_invalidate( &full_screen );
    gfx_update();
}

#else // ZX

static const uint8_t _blank_tile[8] = {0,0,0,0,0,0,0,0};

void gfx_init( gfx_attr_t bg_attr, uint8_t bg_char ) {
    (void) bg_char;
    gfx_set_border( GFX_BLACK );
    jsp_init( (uint8_t *)_blank_tile, bg_attr );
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

void gfx_sprite_set_color( gfx_sprite_t *s, gfx_attr_t color ) {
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
    jsp_sprite_set_clip( s, clip );
    jsp_move_sprite_mask2_frame( s, frame, x, y );
}

// Prints like sp1_PrintString with the flags of GFX_PRINT_CTX_INIT: ctx->row
// and ctx->col are relative to ctx->clip (never NULL), characters outside the
// rect are not drawn (no wrap), and the SP1 control codes used by RAGE1 and
// its games are handled: 13 (carriage return), 16 n (ink), 19 n (bright),
// 22 r c (AT, relative to the rect).  Other codes < 32 are ignored.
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
    ld b,a                  ;; b = clip row + row
    inc hl
    ld a,e
    add a,(hl)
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

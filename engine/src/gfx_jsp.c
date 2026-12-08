////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#include <arch/spectrum.h>

#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/debug.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_SPRITE_ENGINE_JSP

// Pool storage.  The recompositing JSP model needs no per-sprite drawing
// buffers — the pool is simply an array of sprite descriptors.
static struct jsp_sprite_s _sprite_pool[ GFX_JSP_MAX_SPRITES ];
static const uint8_t _blank_tile[8] = {0,0,0,0,0,0,0,0};

void gfx_init( uint8_t bg_attr, uint8_t bg_char ) {
    (void) bg_char;
    zx_border( INK_BLACK );
    jsp_init( (uint8_t *)_blank_tile, bg_attr );
    jsp_sprite_pool_init( _sprite_pool, GFX_JSP_MAX_SPRITES );
    gfx_invalidate( &full_screen );
    gfx_update();
}

gfx_sprite_t *gfx_sprite_create( uint8_t rows, uint8_t cols ) {
    gfx_sprite_t *s = jsp_sprite_alloc( rows, cols );
    DEBUG_ASSERT( s, PANIC_SPRITE_IS_NULL );
    return s;
}

void gfx_sprite_set_color( gfx_sprite_t *s, uint8_t color ) {
    // 0xF8 mask: preserve PAPER and BRIGHT bits, replace INK only
    // (matches SP1's attr_mask = 0xF8 used in sprite.c)
    jsp_sprite_set_color( s, color, 0xF8 );
}

void gfx_jsp_move_sprite_clipped( gfx_sprite_t *s, gfx_rect_t *clip,
                                   uint8_t *frame, uint8_t x, uint8_t y )
{
    if ( frame == NULL ) {
        jsp_sprite_park( s );
        return;
    }
    if ( clip && !jsp_sprite_in_rect( s, clip, x, y ) ) {
        jsp_sprite_park( s );
        return;
    }
    jsp_move_sprite_mask2_frame( s, frame, x, y );
}

// Prints like sp1_PrintString with the flags of GFX_PRINT_CTX_INIT: ctx->row
// and ctx->col are relative to ctx->clip (never NULL), characters outside the
// rect are not drawn (no wrap), and the SP1 control codes used by RAGE1 and
// its games are handled: 13 (carriage return), 16 n (ink), 19 n (bright),
// 22 r c (AT, relative to the rect).  Other codes < 32 are ignored.
void gfx_jsp_print_string( gfx_print_ctx_t *ctx, char *str ) {
    uint8_t ch;

    while ( ( ch = *str++ ) ) {
        switch ( ch ) {
            case 13:
                ctx->col = 0;
                ctx->row++;
                break;
            case 16:
                ctx->attr = ( ctx->attr & 0xF8 ) | ( *str++ & 0x07 );
                break;
            case 19:
                if ( *str++ & 0x01 )
                    ctx->attr |= BRIGHT;
                else
                    ctx->attr &= ~BRIGHT;
                break;
            case 22:
                ctx->row = *str++;
                ctx->col = *str++;
                break;
            default:
                if ( ch < 32 )
                    break;
                if ( ( ctx->row < ctx->clip->height ) && ( ctx->col < ctx->clip->width ) )
                    jsp_tile_put( ctx->clip->row + ctx->row, ctx->clip->col + ctx->col, ctx->attr, ch );
                ctx->col++;
                break;
        }
    }
}

#endif // BUILD_FEATURE_SPRITE_ENGINE_JSP

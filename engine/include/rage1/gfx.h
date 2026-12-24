////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#ifndef _GFX_H
#define _GFX_H

#include <stdint.h>

#include "features.h"

/////////////////////////////////////////////////////////////////////
// Generic GFX API
//
// All engine code uses these names.  Each backend-specific header
// (gfx_sp1.h, gfx_alt.h, ...) must provide:
//
//   Types (as typedefs):
//     gfx_sprite_t       - opaque handle to a hardware sprite
//     gfx_rect_t         - rectangle (row, col, width, height)
//     gfx_print_ctx_t    - print-string context
//     gfx_attr_t         - attribute byte (inert on CPC, see §2.1)
//     gfx_xpos_t         - integer screen X pixel coord (uint8_t on ZX, uint16_t on CPC/Layer-2)
//     gfx_ypos_t         - integer screen Y pixel coord (uint8_t on ZX, uint16_t on CPC/Layer-2)
//     gfx_tile_id_t      - tile/glyph identifier passed to gfx_tile_put/gfx_tile_register
//                          (uint16_t on ZX: UDG code <256 or tile address; cache index on CPC)
//
//   Constants (as #defines):
//     GFX_CLEAR_TILE     - flag: clear tiles in a rect
//     GFX_CLEAR_COLOUR   - flag: clear colour in a rect
//     GFX_PSS_INVALIDATE - flag: invalidate on print
//     GFX_PRINT_CTX_INIT(area, attr) - static initializer for print ctx
//     GFX_SCREEN_COLS    - screen width  in character cells (ZX: 32)
//     GFX_SCREEN_ROWS    - screen height in character cells (ZX: 24)
//     GFX_BLACK .. GFX_WHITE - colour indices 0-7 (ZX INK_* numeric values)
//     GFX_ATTR(ink, paper, bright, flash) - attribute byte from its fields
//     GFX_DEFAULT_BG_ATTR - the game's background attribute (DEFAULT_BG_ATTR)
//     GFX_PARK_ROW, GFX_PARK_COL - backend-internal cell where
//                          gfx_sprite_park() moves a sprite
//
//   Macros (mapping to library functions):
//     gfx_invalidate(rect)
//     gfx_update()
//     gfx_set_border(color)
//     gfx_sprite_destroy(s)
//     gfx_sprite_set_threshold(s, xt, yt)
//     gfx_sprite_move_pixel(s, clip, frame, x, y)
//     gfx_sprite_move_cell(s, clip, frame, row, col)
//     gfx_sprite_get_row(s)
//     gfx_sprite_get_col(s)
//     gfx_sprite_get_width(s)
//     gfx_sprite_get_height(s)
//     gfx_tile_put(row, col, attr, tile)      - tile is a gfx_tile_id_t
//     gfx_tile_register(index, graphic)       - index is a gfx_tile_id_t
//     gfx_clear_rect(rect, attr, ch, flags)
//     gfx_print_set_pos(ctx, row, col)
//     gfx_print_set_clip(ctx, rect)
//     gfx_print_string(ctx, str)
//
/////////////////////////////////////////////////////////////////////

/////////////////////////////////////////////////////////////////////
// Contract (#304): what every backend must do behind these names.
// Engine and game code may rely on what is written here and on nothing
// else.  Where SP1 and JSP may differ by design, the clause says so
// ("Backend difference") and code must not depend on either behaviour.
// Each clause names its parity test in tier U 'gfx'
// (doc/testing/TEST-PLAN.md 6.17), run on SP1 and JSP.
//
// Coordinates.  The screen is 32x24 character cells, 256x192 pixels.
// Cell coordinates (row, col) and pixel coordinates (x, y) are absolute
// screen coordinates, never relative to a clip rect; the only relative
// coordinates are a print context's position (Printing).  A gfx_rect_t
// gives row, col, width and height in cells.
//
// gfx_init( bg_attr, bg_char ): clears the screen to bg_attr and redraws
//   it.  Backend difference: SP1 fills the cells with tile bg_char, JSP
//   with a blank tile and ignores bg_char (RAGE1 passes ' ').
//
// gfx_sprite_create( rows, cols ): a sprite for a graphic of rows x cols
//   cells (2-byte mask+graphic format, as datagen generates it), not
//   displayed until it is moved with a frame.  When no sprite can be
//   created it returns NULL (SP1: when sp1_CreateSpr finds no room; a
//   column that cannot be added is not detected): a debug build (RAGE1_DEBUG) stops with
//   PANIC_SPRITE_IS_NULL, a release build does not check and the NULL
//   sprite gives undefined results.  Backend difference in the limit: SP1
//   allocates from the heap; JSP takes sprites from a fixed pool of
//   GFX_JSP_MAX_SPRITES, sized by datagen as the most enemies on one
//   screen + the hero + MAX_BULLETS, and draws as many: the build sets
//   JSP's registry, JSP_SPRITE_REGISTRY_SIZE, to GFX_JSP_MAX_SPRITES
//   (#313; at most 255, checked by datagen, D-133).  The sprites the
//   engine creates always fit; extra sprites created by game code do not.
//   Not tested in tier U: a debug build stops the run at the panic
//   (T-datagen-18 tests the 255 limit, U-enemy-06 18 sprites drawn).
//
// gfx_sprite_destroy( s ): frees the sprite.  It must not be displayed:
//   move it with a NULL frame first (sprite_move_offscreen()).
//
// gfx_sprite_set_color( s, color ): the ink of color replaces the ink
//   of the cells the sprite is drawn in (attribute mask 0xF8: paper,
//   bright and flash stay): its rows x cols cells, plus the column to
//   the right when x is not a multiple of 8 and the row below when y is
//   not.  SP1 draws its extra column and row (see the size queries) only
//   then (threshold 1), JSP the same since JSP v0.2.0 (D-134, #307).
//   Backend difference: with a larger threshold (gfx_sprite_set_threshold,
//   RAGE1's bullets) SP1 neither draws nor colours a shifted extra column
//   or row the threshold excludes; JSP draws and colours it.  Tested by
//   U-gfx-02.
//   On a CPC it does something only in CPC_MODE 1_MONO with a CPC_PALETTE
//   (#514): the whole sprite is drawn in the pen, 1 to 3, of the ink and
//   BRIGHT of color, and the cells stay as they are.  Tested by UC-gfx-05.
//
// gfx_sprite_set_threshold( s, xt, yt ): SP1's threshold for drawing the
//   sprite's last column and row; JSP has no such mechanism and ignores
//   it.  RAGE1 sets it only for bullets, from REAL_PIXEL_WIDTH/HEIGHT, so
//   that SP1 skips only columns and rows with no pixels: it does not
//   change what shows.
//
// gfx_sprite_move_pixel( s, clip, frame, x, y ): from the next
//   gfx_update(), the sprite shows graphic frame with its top-left pixel
//   at (x, y), clipped per cell to clip: the cells of the sprite inside
//   clip are drawn, those outside are not (the background stays).  clip
//   must point to a rect (RAGE1 passes the game area, or full_screen);
//   NULL is not part of the contract.  The rect must stay valid and
//   unchanged while the sprite is shown: JSP keeps the pointer and reads
//   it at every redraw, SP1 reads it only during the call.  Tested by U-gfx-02 (clipping, and
//   absolute pixel coordinates) and U-gfx-08 (position).
//
// gfx_sprite_move_cell( s, clip, frame, row, col ): the same as
//   gfx_sprite_move_pixel( s, clip, frame, col * 8, row * 8 ).  Tested by
//   U-gfx-09.
//
// A NULL frame hides the sprite: RAGE1 moves a sprite with a NULL frame
//   only to take it off the screen (gfx_sprite_park(), and its alias
//   sprite_move_offscreen(), to GFX_PARK_ROW / GFX_PARK_COL: row 24,
//   column 0 on ZX), and on both backends it is then not visible.
//   Backend difference: SP1 moves the sprite to the given position,
//   keeping its last frame (so a NULL frame at a visible
//   position would show it there), JSP hides it wherever the position
//   is and keeps its old position.  Tested by U-gfx-09 (hidden after
//   sprite_move_offscreen()).
//
// gfx_sprite_get_row( s ), gfx_sprite_get_col( s ): after a move with a
//   frame, the cell of the sprite's top-left pixel: y / 8 and x / 8 (also
//   for a sprite partly or wholly outside its clip rect).  Backend
//   difference: after a move with a NULL frame, SP1 gives the new
//   position, JSP the old one.  Tested by U-gfx-08 and U-gfx-09.
//
// gfx_sprite_get_width( s ), gfx_sprite_get_height( s ): backend
//   difference: SP1 gives the size it allocated, one column and one row
//   more than the graphic (cols + 1, rows + 1); JSP gives the graphic's
//   size (cols, rows).  Code that needs the graphic size must not use
//   them, or must compute it per backend (#ifdef
//   BUILD_FEATURE_GFX_BACKEND_SP1 / _JSP, or their aliases
//   BUILD_FEATURE_SPRITE_ENGINE_SP1 / _JSP); the engine does not use them
//   (D-19, #234).  Tested by U-gfx-07 (each backend's value).
//
// gfx_tile_register( index, graphic ): tile index (0-255) draws the 8
//   bytes at graphic.  Indexes 32-127 start as the ROM font.  Tested by
//   U-gfx-03 and U-gfx-06 (custom charsets).
//
// gfx_tile_put( row, col, attr, tile ): the cell shows tile (an index
//   below 256, or else a pointer to 8 bytes of graphic) with attribute
//   attr from the next gfx_update().  Tested by U-gfx-05.
//
// gfx_clear_rect( rect, attr, ch, flags ): every cell of rect gets tile
//   ch from the tile table (GFX_CLEAR_TILE) and/or attribute attr
//   (GFX_CLEAR_COLOUR); gfx_tile_register and CUSTOM_CHARSET apply, so
//   ' ' is blank unless a custom charset redefines it.  ch is ignored
//   without GFX_CLEAR_TILE.  Backend difference in the starting table:
//   for an index never registered SP1 has the ROM bytes at 0x3C00 +
//   ch * 8 (the ROM font for 32-127), JSP a blank cell for 0 and ' ',
//   the ROM font for 33-127 and no tile for the others (since JSP
//   v0.2.0, #307; before, JSP ignored the tile table).  So code must pass
//   ' ' or a registered index with GFX_CLEAR_TILE (RAGE1 passes ' ').
//   Exercised by every screen draw (U-gfx-05, ' ' only).
//
// gfx_invalidate( rect ): the cells of rect are redrawn by the next
//   gfx_update().  gfx_update(): draws every pending change (tiles,
//   attributes, sprite moves) on the screen.
//
// gfx_sprite_park( s ): the same as gfx_sprite_move_cell( s,
//   &full_screen, NULL, GFX_PARK_ROW, GFX_PARK_COL ): hides the sprite (see
//   a NULL frame above).  One out-of-line function for all backends (body
//   in sprite.c).  Tested by U-gfx-09 (through sprite_move_offscreen()).
//
// gfx_set_border( color ): sets the border to colour color (0-7; ZX:
//   zx_border()).  Not tested in tier U.
//
// Colours.  GFX_ATTR( ink, paper, bright, flash ) and GFX_BLACK ..
//   GFX_WHITE build the ZX attribute byte that gfx_attr_t holds and the
//   attr / color arguments above take.
//
// Printing.  GFX_PRINT_CTX_INIT( area, attr ) makes a print context over
//   rect area with attribute attr.  The position (gfx_print_set_pos) is
//   relative to the context's rect (gfx_print_set_clip changes it), and
//   must be set with gfx_print_set_pos (or code 22) before the first
//   printable character, and again after gfx_print_set_clip (strings of
//   control codes alone may come before it).  Backend difference: JSP
//   starts at (0, 0) and keeps the position across gfx_print_set_clip;
//   SP1 keeps a pointer to the position's cell, which GFX_PRINT_CTX_INIT
//   leaves unset and gfx_print_set_clip does not update, so a character
//   printed without setting the position lands at a wrong place.  gfx_print_string prints each
//   character >= 32 as the tile of that index at the position, if the
//   position is inside the rect (else it is not drawn: no wrap, no
//   scroll), and advances the column.  The only control codes are 13
//   (column 0 of the next row), 16 n (ink n), 19 n (bright n: 0 or 1) and
//   22 r c (position r, c in the rect); the attribute they set stays in
//   the context for later strings.  Backend difference: SP1 handles every
//   sp1_PrintString code, JSP ignores any other code below 32 (and then
//   reads its argument bytes as characters), so code must use no others.
//   GFX_PSS_INVALIDATE is SP1's "invalidate on print" flag, 0 on JSP,
//   which always redraws printed cells.  Tested by U-gfx-10 (control codes, rect origin, clipping) and
//   U-gfx-05 (text).
//
/////////////////////////////////////////////////////////////////////

// Include the backend-specific header
#ifdef BUILD_FEATURE_GFX_BACKEND_SP1
    #include "rage1/gfx_sp1.h"
#endif

#ifdef BUILD_FEATURE_GFX_BACKEND_ALT
    #include "rage1/gfx_alt.h"
#endif

#ifdef BUILD_FEATURE_GFX_BACKEND_JSP
    #include "rage1/gfx_jsp.h"
#endif

// Real functions (multi-step, backend-specific body in .c files)
void gfx_init( gfx_attr_t bg_attr, uint8_t bg_char );
gfx_sprite_t *gfx_sprite_create( uint8_t rows, uint8_t cols );
void gfx_sprite_set_color( gfx_sprite_t *s, gfx_attr_t color );
// Park a sprite off-screen (Phase G5 — gfx.md §G5-4).  Single out-of-line
// __z88dk_fastcall function (body in sprite.c) so every callsite emits one call;
// each backend parks at its own GFX_PARK_ROW / GFX_PARK_COL.
void gfx_sprite_park( gfx_sprite_t *s ) __z88dk_fastcall;

// global initialization
void init_gfx( void );

#endif // _GFX_H

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _BTILE_H
#define _BTILE_H

#include <stdint.h>

#include "rage1/gfx.h"
#include "rage1/animation.h"

// Big tiles functions and definitions
// A big tile is an array of regular 8x8 char tiles, arranged in
// rectangular form. Array is in row form. Tiles can be either
// <256, for regular UDGs, or >=256 for address-specified ones

// struct for defining a big tile frame
struct btile_frame_s {
    uint8_t **tiles;
#ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
    uint8_t *attrs;
#endif
};

// struct for defining a big tile
struct btile_s {
    uint8_t num_rows,num_cols;
#ifdef BUILD_FEATURE_ANIMATED_BTILES
    uint8_t num_frames;
    struct btile_frame_s *frames;
    uint8_t num_sequences;
    struct animation_sequence_s *sequences;
#else
    uint8_t **tiles;
    #ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
    uint8_t *attrs;
    #endif
#endif
};

// struct for defining a tile's position on a given screen
struct btile_pos_s {
    uint8_t type;
    uint8_t row, col;
    uint16_t btile_id;			// index into the dataset btile table
    uint8_t state_index;		// index into screen asset state table
};

// data structure for an animated btile
struct animated_btile_s {
    uint16_t btile_id;			// for efficiency
    uint8_t btile_pos_id;
    struct animation_data_s anim;
};

#ifdef BUILD_FEATURE_ANIMATED_BTILES
void btile_draw_frame( uint8_t row, uint8_t col, struct btile_s *b, uint8_t type, gfx_rect_t *box, uint8_t num_frame );
void btile_animate_all( uint8_t redraw ) __z88dk_fastcall;
#endif

void btile_draw( uint8_t row, uint8_t col, struct btile_s *b, uint8_t type, gfx_rect_t *box );
void btile_remove( uint8_t row, uint8_t col, struct btile_s *b );

// tile types

// decoration: sprites pass through it
#define TT_DECORATION	0x00
// obstacle: sprites do not pass through
#define TT_OBSTACLE	0x01
// item: it can be grabbed by the hero, only one instance
#define TT_ITEM		0x02
// harmful: a decoration that kills you if you move over it
#define TT_HARMFUL	0x03
// crumb: it can be grabbed by the hero, multiple instances
// crumb type in lower 4 bits, so tile types 0x10 to 0x1F belong to crumbs
#define TT_CRUMB	0x10

// array which contains the btile type on each position of the screen
// also, macro for getting the btile type at a given screen position
extern uint8_t screen_pos_tile_type_data[];

// its row stride: the screen's columns rounded up to a multiple of 4, so
// that the packed map keeps whole rows in whole bytes (32 on ZX; on CPC the
// columns depend on CPC_SCREEN_POSITION, #347)
#define TILE_TYPE_MAP_COLS	( ( GFX_SCREEN_COLS + 3 ) & ~3 )

// the type of a byte index in the packed map (4 positions a byte): 8 bits
// while the map fits in 256 bytes (ZX: 192; CPC mode 1: up to 250), 16 when
// it does not (CPC mode 2, 80 columns: up to 500 bytes, #430)
#if ( GFX_SCREEN_ROWS * TILE_TYPE_MAP_COLS / 4 ) > 256
typedef uint16_t tile_type_map_pos_t;
#else
typedef uint8_t tile_type_map_pos_t;
#endif

#ifdef BUILD_FEATURE_BTILE_2BIT_TYPE_MAP
    #define GET_TILE_TYPE_AT(srow,scol)		( btile_get_tile_type( (srow), (scol) ) )
    #define SET_TILE_TYPE_AT(srow,scol,sval)	( btile_set_tile_type( (srow), (scol), (sval) ) )
#else
    #define GET_TILE_TYPE_AT(srow,scol)		( screen_pos_tile_type_data[ (srow) * TILE_TYPE_MAP_COLS + (scol) ] )
    #define SET_TILE_TYPE_AT(srow,scol,sval)	( screen_pos_tile_type_data[ (srow) * TILE_TYPE_MAP_COLS + (scol) ] = (sval) )
#endif

// the same lookup in two steps, for loops over the cells of a row: the row's
// start in the map once, then the column (#449)
// TILE_TYPE_ROW_BYTES: from a row's start to the next one's, for loops over
// the cells of a column (#89)
#ifdef BUILD_FEATURE_BTILE_2BIT_TYPE_MAP
    #define TILE_TYPE_ROW_BYTES			( TILE_TYPE_MAP_COLS / 4 )
    #define TILE_TYPE_ROW_PTR(srow)		( &screen_pos_tile_type_data[ (srow) * ( TILE_TYPE_MAP_COLS / 4 ) ] )
    #define GET_TILE_TYPE_IN_ROW(rowp,scol)	( ( (rowp)[ (scol) >> 2 ] >> ( ( (scol) & 0x03 ) << 1 ) ) & 0x03 )
    #define SET_TILE_TYPE_IN_ROW(rowp,scol,sval)	( (rowp)[ (scol) >> 2 ] = ( (rowp)[ (scol) >> 2 ] & ~( 0x03 << ( ( (scol) & 0x03 ) << 1 ) ) ) | ( (sval) << ( ( (scol) & 0x03 ) << 1 ) ) )
#else
    #define TILE_TYPE_ROW_BYTES			TILE_TYPE_MAP_COLS
    #define TILE_TYPE_ROW_PTR(srow)		( &screen_pos_tile_type_data[ (srow) * TILE_TYPE_MAP_COLS ] )
    #define GET_TILE_TYPE_IN_ROW(rowp,scol)	( (rowp)[ (scol) ] )
    #define SET_TILE_TYPE_IN_ROW(rowp,scol,sval)	( (rowp)[ (scol) ] = (sval) )
#endif

// Accelerated functions for getting/setting tile types
uint8_t btile_get_tile_type( uint8_t row, uint8_t col );
void btile_set_tile_type( uint8_t row, uint8_t col, uint8_t type );

void btile_clear_type_all_screen(void);

// btile flags macros and definitions
#define GET_BTILE_FLAG(s,f)	( (s) & (f) )
#define SET_BTILE_FLAG(s,f)	( (s) |= (f) )
#define RESET_BTILE_FLAG(s,f)	( (s) &= ~(f) )

#define F_BTILE_ACTIVE	0x0001

#define IS_BTILE_ACTIVE(s)	(GET_BTILE_FLAG((s),F_BTILE_ACTIVE))

#endif

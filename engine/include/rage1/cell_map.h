////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _CELL_MAP_H
#define _CELL_MAP_H

#include <stdint.h>

#include "features.h"

// The cell maps (#530, doc/design/CELL-MAPS.md): the plain obstacles
// of a screen are a packed grid of cell numbers, and the cells of the whole
// game are stored once, in the banks

#ifdef BUILD_FEATURE_CELL_MAPS

#if defined( BUILD_FEATURE_PLATFORM_ZX48 ) || defined( BUILD_FEATURE_PLATFORM_CPC_FLAT )
// no banks: all is in the program
#define CELL_MAP_RESIDENT
// made by datagen (generated/cell_maps.asm): the cells, one after another, and
// the packed grid of each screen
extern uint8_t cell_map_cells[];
extern uint8_t *cell_map_grids[];
#else
// where the packed table of cells is, and the pieces of the string of cells, or
// of the segments of the Chain (BUILD_FEATURE_CELL_MAPS_CHAIN), in their order:
// made by tools/banktool.pl (dataset_info.asm)
struct cell_map_table_s {
    uint8_t	bank_num;
    uint8_t	*address;	// in the window
};
struct cell_map_piece_s {
    uint8_t	bank_num;
#ifdef BUILD_FEATURE_CELL_MAPS_CHAIN
    uint8_t	*address;	// of its first segment, in the window; after the last one there is a length of 0
#else
    uint16_t	base;		// address in the window, less the offset of its first byte in the string
    uint16_t	next;		// offset of the first cell of the next piece
#endif
};
extern struct cell_map_table_s cell_map_table;
extern struct cell_map_piece_s cell_map_pieces[];
#endif

// draws the grid of a screen, whose dataset is the active one
void cell_map_draw( uint8_t screen_num ) __z88dk_fastcall;

#ifdef BUILD_FEATURE_USER_CELLS_LOADED
// Only for the GAME_FUNCTION TYPE=USER_CELLS_LOADED (doc/design/COLOUR-THEMES.md): the
// cells of the screen that is going to be drawn, already copied to low memory,
// where the function can change them.  Cells that are the same are there once.

// the cells, one after another, CELL_MAP_CELL_SIZE bytes each (game_data.h),
// and how many there are: 0 to 256
uint8_t *cell_map_loaded_cells( void );
uint16_t cell_map_num_loaded_cells( void );

// the cell at a row and a column of the game area, both from 0, or 0 if there
// is none there: the background, or a BTILE that is not in the cell map
uint8_t *cell_map_loaded_cell_at( uint8_t row, uint8_t col );
#endif

#endif // BUILD_FEATURE_CELL_MAPS

#endif // _CELL_MAP_H

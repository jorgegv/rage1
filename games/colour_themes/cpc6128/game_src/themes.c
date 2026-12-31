////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// The colour themes on the CPC 6128, instead of game_src/themes.c: a theme is the
// inks of the 4 pens, and the last one has no red but in the picture

#include "features.h"

#include "rage1/cell_map.h"
#include "rage1/dataset.h"
#include "rage1/game_state.h"

#include "game_data.h"

#include "themes.h"

#define THEME_DARK	2

uint8_t theme;
const uint8_t num_themes = 3;
char * const theme_names[] = { "Colourful", "Film     ", "Dark     " };

// the inks of pens 0 to 3, by their gate array numbers (doc/design/COLOUR-THEMES.md)
static const uint8_t theme_inks[][ 4 ] = {
    { 0x14, 0x0B, 0x13, 0x0C },	// black, bright white, bright cyan, bright red
    { 0x14, 0x0B, 0x1B, 0x06 },	// black, bright white, pastel cyan, cyan
    { 0x14, 0x1B, 0x17, 0x0C },	// black, pastel cyan, sky blue, bright red
};

// of the engine (engine/src/cpc/cpct_video.asm), in no header
extern void cpct_setPALColour( uint8_t pen, uint8_t hw_ink ) __z88dk_callee;

void set_theme( void ) {
    uint8_t pen;
    for ( pen = 0; pen < 4; pen++ )
        cpct_setPALColour( pen, theme_inks[ theme ][ pen ] );
}

// The pixels of a cell in pen 3 go to pen 2.  A byte has 4 pixels: the low bit of
// their pens in its high half, and the high bit in the low half
static void red_to_pen2( uint8_t *cell ) {
    uint8_t i;
    for ( i = 0; i < CELL_MAP_CELL_SIZE; i++ )
        cell[ i ] &= ~( cell[ i ] << 4 );
}

// where the picture is, in rows and columns of the game area from 0
#define PICTURE_ROW	( 8 - GAME_AREA_TOP )
#define PICTURE_COL	( 14 - GAME_AREA_LEFT )

// The engine calls it each time that a screen is drawn, with its cells in memory
void my_cells_loaded( void ) {
    static uint8_t keep[ 256 ];	// the cells that do not change
    uint8_t *cell = cell_map_loaded_cells();
    uint16_t i, n, num = cell_map_num_loaded_cells();
    uint8_t r, c;
    struct btile_pos_s *pos;
    struct btile_s *b;

    if ( theme != THEME_DARK )
        return;

    for ( i = 0; i < num; i++ )
        keep[ i ] = 0;
    for ( r = 0; r < 2; r++ )
        for ( c = 0; c < 2; c++ )
            keep[ ( cell_map_loaded_cell_at( PICTURE_ROW + r, PICTURE_COL + c ) - cell ) / CELL_MAP_CELL_SIZE ] = 1;
    for ( i = 0; i < num; i++, cell += CELL_MAP_CELL_SIZE )
        if ( ! keep[ i ] )
            red_to_pen2( cell );

    // the BTILEs that are not in the cell map: here, the door
    pos = game_state.current_screen_ptr->btile_data.btiles_pos;
    for ( n = game_state.current_screen_ptr->btile_data.num_btiles; n; n--, pos++ ) {
        b = dataset_get_banked_btile_ptr( pos->btile_id );
        for ( r = 0; r < (uint8_t) ( b->num_rows * b->num_cols ); r++ )
            red_to_pen2( b->tiles[ r ] );
    }
}

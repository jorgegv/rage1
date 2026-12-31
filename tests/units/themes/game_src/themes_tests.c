////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "themes" (doc/testing/TEST-PLAN.md 6.18): what a game needs for
// colour themes chosen while it runs (doc/design/COLOUR-THEMES.md).
//
// The guest drives every phase from its USER_GAME_LOOP hook, which ends with a
// HALT, and reads the screen one iteration after it was drawn.  Expected
// values come from the game data.
//
// Variants btile and cellmap, COLOR RUNTIME_MONO=1: all that a screen draws
// (obstacles, a decoration, an item, a crumb, the lives and the inventory)
// has its own attributes at the start (U-themes-01), one for all after
// game_state.default_mono_attr is set (U-themes-02), its own again after it
// is 0 (U-themes-03), and a second game keeps the one set in the first
// (U-themes-04).  In cellmap an animated btile keeps the one attribute in its
// two frames (U-themes-05).
//
// Variant cells, GAME_FUNCTION TYPE=USER_CELLS_LOADED: the function inverts the
// pixels of all the cells but one, that is in two places.  The first draw of
// the first screen has them inverted, but those of the btiles, and the function
// runs with nothing drawn yet and with bank 0 paged in (U-themes-06); a
// redraw without changes has the cells as they are in the game (U-themes-07);
// a screen of 256 cells, the most, has the last one inverted too (U-themes-08).

#include <stdint.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/inventory.h"
#include "rage1/map.h"
#include "rage1/btile.h"
#include "rage1/memory.h"
#include "rage1/cell_map.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

// INK_CYAN | PAPER_BLUE | BRIGHT: no cell of the game has it
#define ONE_ATTR	0x4D
// DEFAULT_BG_ATTR
#define BG_ATTR		0x05

// first pixel row of cell n of Pat
#define PX( n )		( 0x81 | ( ( n ) << 5 ) )

// a cell of the screen: its first pixel row, its attribute, and what it is
#define C_GRID		1	// in the cell map, with CELLMAP
#define C_INV		2	// in the inventory
#define C_BLANK		4	// nothing there
static const struct cell_s {
    uint8_t r, c, px, attr, what;
} cells[] = {
    { 3, 20, PX( 0 ), 0x0E, C_GRID },	// PatA
    { 3, 21, PX( 1 ), 0x17, C_GRID },
    { 4, 20, PX( 2 ), 0x28, C_GRID },
    { 4, 21, PX( 3 ), 0x5C, C_GRID },
    { 3, 24, PX( 0 ), 0x0E, C_GRID },	// PatB
    { 4, 25, PX( 3 ), 0x5C, C_GRID },
    { 9, 20, PX( 0 ), 0x0E, 0 },	// PatD, a decoration
    { 10, 21, PX( 3 ), 0x5C, 0 },
    { 6, 20, 0x10, 0x46, 0 },		// GemA and GemB: in the cell map, never inverted
    { 6, 28, 0x10, 0x46, 0 },
    { 10, 10, 0x10, 0x43, 0 },		// the item
    { 10, 14, 0x3C, 0x44, 0 },		// the crumb
    { 23, 1, 0x6C, 0x42, 0 },		// a live
    { 23, 21, 0x10, 0x43, C_INV },
    { 15, 15, 0, BG_ATTR, C_BLANK },
};
#define NCELLS	( sizeof( cells ) / sizeof( cells[ 0 ] ) )

static uint8_t state, games, it, inventory;

static uint8_t attr_at( uint8_t r, uint8_t c ) __z88dk_callee {
    return *(uint8_t *) ( 0x5800 + (uint16_t) r * 32 + c );
}

static uint8_t px_at( uint8_t r, uint8_t c ) __z88dk_callee {
    return *(uint8_t *) ( 0x4000 + ( (uint16_t) ( r & 0x18 ) << 8 ) + ( ( r & 7 ) << 5 ) + c );
}

// the screen is as in the table: with the attribute one, or with those of the
// table if it is 0; the cells of the cell map, exclusive or'ed with flip.
// Checks 1 to 2 * NCELLS
static void check_scene( uint8_t one, uint8_t flip ) __z88dk_callee {
    const struct cell_s *p = cells;
    uint8_t i;
    for ( i = 0; i < NCELLS; i++, p++ ) {
        if ( ( p->what & C_INV ) && ! inventory )
            continue;
        rt_check_eq16( attr_at( p->r, p->c ), one && ! ( p->what & C_BLANK ) ? one : p->attr, 2 * i + 1 );
        rt_check_eq16( px_at( p->r, p->c ), p->what & C_GRID ? p->px ^ flip : p->px, 2 * i + 2 );
    }
}

// all again, as a game does after changing its theme in the middle of a game
static void redraw( void ) {
    map_draw_screen( game_state.current_screen_ptr );
    hero_update_lives_display();
    inventory_show();
}

#ifdef TEST_VARIANT_cells

static uint8_t flip, calls, screen, loaded_ok, type, bank;
static uint16_t num;

void themes_cells_loaded( void ) {
    uint8_t *p = cell_map_loaded_cells();
    uint8_t *keep = 0;
    uint16_t n;
    uint8_t i;

    calls++;
    screen = game_state.current_screen;
    num = cell_map_num_loaded_cells();
    type = GET_TILE_TYPE_AT( 3, 20 );	// PatA, in the two draws of the first screen
    bank = memory_current_memory_bank;
    if ( screen == MAP_INITIAL_SCREEN ) {
        keep = cell_map_loaded_cell_at( 6 - GAME_AREA_TOP, 20 - GAME_AREA_LEFT );
        loaded_ok = ( *cell_map_loaded_cell_at( 3 - GAME_AREA_TOP, 21 - GAME_AREA_LEFT ) == PX( 1 ) )	// as in the game
            && ( cell_map_loaded_cell_at( 3 - GAME_AREA_TOP, 24 - GAME_AREA_LEFT ) == cell_map_loaded_cell_at( 3 - GAME_AREA_TOP, 20 - GAME_AREA_LEFT ) )
            && ( keep == cell_map_loaded_cell_at( 6 - GAME_AREA_TOP, 28 - GAME_AREA_LEFT ) )
            && ! cell_map_loaded_cell_at( 0, 0 )
            && ! cell_map_loaded_cell_at( 9 - GAME_AREA_TOP, 20 - GAME_AREA_LEFT );	// a btile
    }
    if ( flip )
        for ( n = num; n; n--, p += CELL_MAP_CELL_SIZE )
            if ( p != keep )
                for ( i = 0; i < CELL_MAP_CELL_SIZE; i++ )
                    p[ i ] ^= 0xFF;
}

void themes_user_game_init( void ) {
    // the first screen is drawn after this
    flip = 1;
}

static void phases( void ) {
    uint16_t n;
    switch ( state++ ) {
        case 0:
            rt_case_begin( "U-themes-06" );
            rt_check_eq16( calls, 1, 100 );
            rt_check_eq16( screen, MAP_INITIAL_SCREEN, 101 );
            rt_check_eq16( num, 5, 102 );
            rt_check( loaded_ok, 103 );
            // called before the cells are drawn, and now they are
            rt_check_eq16( type, TT_DECORATION, 104 );
            rt_check_eq16( GET_TILE_TYPE_AT( 3, 20 ), TT_OBSTACLE, 105 );
            rt_check_eq16( bank, 0, 106 );
            check_scene( 0, 0xFF );
            rt_case_end();
            flip = 0;
            redraw();
            break;
        case 1:
            rt_case_begin( "U-themes-07" );
            rt_check_eq16( calls, 2, 100 );
            rt_check_eq16( num, 5, 102 );
            rt_check( loaded_ok, 103 );
            // called before the cells are drawn, and now they are
            rt_check_eq16( type, TT_DECORATION, 104 );
            rt_check_eq16( GET_TILE_TYPE_AT( 3, 20 ), TT_OBSTACLE, 105 );
            rt_check_eq16( bank, 0, 106 );
            check_scene( 0, 0 );
            rt_case_end();
            flip = 1;
            game_state.warp_next_screen.num_screen = 1;
            game_state.warp_next_screen.hero_x = 8;
            game_state.warp_next_screen.hero_y = 8;
            game_state_switch_to_next_screen();
            break;
        case 2:
            rt_case_begin( "U-themes-08" );
            rt_check_eq16( calls, 3, 100 );
            rt_check_eq16( screen, 1, 101 );
            rt_check_eq16( num, 256, 102 );
            // Many, at (5,10): the first pixel row of cell n is n
            for ( n = 0; n < 256; n++ )
                rt_check_eq16( px_at( 5 + ( n >> 4 ), 10 + ( n & 15 ) ), n ^ 0xFF, 1 );
            rt_case_end();
            rt_done();
            break;
    }
}

#else // btile, cellmap

static uint8_t attr_at_init;

void themes_user_game_init( void ) {
    attr_at_init = game_state.default_mono_attr;
    games++;
    it = 0;
}

static void phases( void ) {
#ifdef TEST_VARIANT_cellmap
    static uint8_t frames[ 2 ], other, i;
#endif
    switch ( state ) {
        case 0:
            rt_case_begin( "U-themes-01" );
            rt_check_eq16( attr_at_init, 0, 100 );
            check_scene( 0, 0 );
            rt_case_end();
            game_state.default_mono_attr = ONE_ATTR;
            inventory_add_item( &game_state.inventory, INVENTORY_ITEM_PRIZE );
            inventory = 1;
            redraw();
            state++;
            break;
        case 1:
            rt_case_begin( "U-themes-02" );
            check_scene( ONE_ATTR, 0 );
            rt_case_end();
            state++;
            break;
        case 2:
#ifdef TEST_VARIANT_cellmap
            // Blink, for 60 iterations: the first pixel row of its frames is
            // 0xFF and 0x81
            if ( px_at( 12, 20 ) == 0xFF )
                frames[ 0 ]++;
            else if ( px_at( 12, 20 ) == 0x81 )
                frames[ 1 ]++;
            if ( attr_at( 12, 20 ) != ONE_ATTR )
                other++;
            if ( ++i < 60 )
                break;
            rt_case_begin( "U-themes-05" );
            rt_check( frames[ 0 ] > 5, 1 );
            rt_check( frames[ 1 ] > 5, 2 );
            rt_check_eq16( frames[ 0 ] + frames[ 1 ], 60, 3 );
            rt_check_eq16( other, 0, 4 );
            rt_case_end();
#endif
            game_state.default_mono_attr = 0;
            redraw();
            state++;
            break;
        case 3:
            rt_case_begin( "U-themes-03" );
            check_scene( 0, 0 );
            rt_case_end();
            // the second game
            game_state.default_mono_attr = ONE_ATTR;
            inventory = 0;
            SET_GAME_FLAG( F_GAME_OVER );
            state++;
            break;
        case 4:
            rt_case_begin( "U-themes-04" );
            rt_check_eq16( games, 2, 100 );
            rt_check_eq16( attr_at_init, ONE_ATTR, 101 );
            check_scene( ONE_ATTR, 0 );
            rt_case_end();
            rt_done();
            break;
    }
}

#endif

void themes_user_game_loop( void ) {
    // the first iteration of a game draws the screen after this hook
    if ( it < 2 )
        it++;
    else
        phases();

    // lockstep: the next iteration starts in a new frame
    intrinsic_halt();
}

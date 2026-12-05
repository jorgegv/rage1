///////////////////////////////////////////////////////////////////////////
//
// Game data for the High banks - automatically generated with datagen.pl
//
////////////////////////////////&//////////////////////////////////////////

#include <arch/spectrum.h>
#include <sound/bit.h>

#include "rage1/map.h"
#include "rage1/sprite.h"
#include "rage1/debug.h"
#include "rage1/hero.h"
#include "rage1/game_state.h"
#include "rage1/bullet.h"
#include "rage1/enemy.h"
#include "rage1/flow.h"
#include "rage1/dataset.h"

// This _must_ be included - Datasets may reference assets from the home dataset!
#include "game_data.h"


////////////////////////////
// Big Tile definitions
////////////////////////////

// Dataset BTILE byte arena
uint8_t all_dataset_btile_data[ 8 ] = {
	0xff,0x81,0xbd,0xa5,0xa5,0xbd,0x81,0xff,
};

// Start of Big tile 'Block'

uint8_t *btile_Block_frame_0_tiles[ 1 ] = {
	&all_dataset_btile_data[ 0 ]
};
uint8_t btile_Block_frame_0_attrs[ 1 ] = {
	INK_YELLOW | PAPER_BLACK
};
#define BTILE_BLOCK	( &home_assets->all_btiles[ 0 ] )
#define BTILE_ID_BLOCK	0

// End of Big tile 'Block'

// Dataset BTile table
struct btile_s all_btiles[ 1 ] = {
	{ 1, 1, &btile_Block_frame_0_tiles[0], &btile_Block_frame_0_attrs[0] },
};
// End of Dataset BTile table


////////////////////////////
// Screen definitions
////////////////////////////

// Screen 'Main' btile data
struct btile_pos_s screen_Main_btile_pos[ 1 ] = {
	{ .type = TT_DECORATION, .row = 4, .col = 4, .btile_id = 0, .state_index = ASSET_NO_STATE }
};

// Screen 'Main' flow rules

////////////////////////////
// Map definition
////////////////////////////

// dataset map

struct map_screen_s all_screens[ 1 ] = {
	// Screen 'Main'
	{
		.global_screen_num = 0,
		.title = NULL,
		.btile_data = { 1, screen_Main_btile_pos },	// btile_data
		.enemy_data = { 0, NULL },	// enemy_data
		.hero_data = { 16, 16 },	// hero_data
		.hotzone_data = { 0, NULL },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 0, NULL },
		.flow_data.rule_tables.exit_screen = { 0, NULL },
		.flow_data.rule_tables.game_loop = { 0, NULL },
		.background_data = { 0, 0, { 0,0,0,0 } }	// background_data
	}
};


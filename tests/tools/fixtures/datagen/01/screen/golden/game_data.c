
//////////////////////////////////////////////////////////////////////////
//
// Game data for the Home bank - automatically generated with datagen.pl
//
//////////////////////////////////////////////////////////////////////////

// G7: route the ZX <arch/spectrum.h> through the platform shim (byte-identical
// on ZX; provides inert INK_/PAPER_ on CPC).  <sound/bit.h> (ZX beeper BEEPFX_*
// constants) is ZX-only — guard it for CPC (CPC audio is Phase AU4).
#include "rage1/platform.h"
#if defined( BUILD_FEATURE_PLATFORM_ZX48 ) || defined( BUILD_FEATURE_PLATFORM_ZX128 )
#include <sound/bit.h>
#endif
#include "rage1/gfx.h"

#include "rage1/inventory.h"
#include "rage1/game_state.h"
#include "rage1/codeset.h"

#include "game_data.h"


///////////////////////
// Global items table
///////////////////////

struct item_info_s all_items[ INVENTORY_MAX_ITEMS ] = {
	{ BTILE_ID_BLOCK, 0x0001, F_ITEM_ACTIVE }
};


/////////////////////////////////
// Global Crumb Types table
/////////////////////////////////

struct crumb_info_s all_crumb_types[ CRUMB_NUM_TYPES ] = {
	{ .btile_num = BTILE_ID_ROCK, .counter = 0, .do_action = NULL, .required_items = 0 }
};

// screen areas

gfx_rect_t game_area = { GAME_AREA_TOP, GAME_AREA_LEFT, GAME_AREA_WIDTH, GAME_AREA_HEIGHT };

gfx_rect_t inventory_area = { INVENTORY_AREA_TOP, INVENTORY_AREA_LEFT, INVENTORY_AREA_WIDTH, INVENTORY_AREA_HEIGHT };

gfx_rect_t title_area = { TITLE_AREA_TOP, TITLE_AREA_LEFT, TITLE_AREA_WIDTH, TITLE_AREA_HEIGHT };

//////////////////////////////////////////
// CODESET DEFINITIONS
//////////////////////////////////////////

// No codesets defined

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////


////////////////////////////
// Big Tile definitions
////////////////////////////

// Dataset BTILE byte arena
uint8_t all_dataset_btile_data[ 16 ] = {
	0xff,0x81,0xbd,0xa5,0xa5,0xbd,0x81,0xff,0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,
};

// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are
uint8_t *btile_tiles[ 2 ] = {
	&all_dataset_btile_data[ 0 ],	// 0
	&all_dataset_btile_data[ 8 ],	// 1
};

// Start of Big tile 'Block'

// Frame 0: pointers 0 to 0 of btile_tiles
uint8_t btile_Block_frame_0_attrs[ 1 ] = {
	INK_YELLOW | PAPER_BLACK
};

// End of Big tile 'Block'


// Start of Big tile 'Rock'

// Frame 0: pointers 1 to 1 of btile_tiles
uint8_t btile_Rock_frame_0_attrs[ 1 ] = {
	INK_WHITE | PAPER_RED
};

// End of Big tile 'Rock'

// Dataset BTile table
struct btile_s all_btiles[ 2 ] = {
	{ 1, 1, &btile_tiles[ 0 ], &btile_Block_frame_0_attrs[0] },
	{ 1, 1, &btile_tiles[ 1 ], &btile_Rock_frame_0_attrs[0] },
};
// End of Dataset BTile table


////////////////////////////
// Sprite definitions
////////////////////////////

// Sprite 'Hero'
// Pixel and mask data ordered by column (SP1 format)

uint8_t sprite_Hero_data[] = {
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00,
0xe7, 0x18, 0xc3, 0x3c, 0x81, 0x7e, 0x00, 0xff, 0x00, 0xff, 0x81, 0x7e, 0xc3, 0x3c, 0xe7, 0x18,
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00
};
uint8_t *sprite_Hero_frames[] = {
	&sprite_Hero_data[16]
};
uint8_t sprite_Hero_sequence_Main[1] = { 0 };
struct animation_sequence_s sprite_Hero_sequences[1] = {
	{ 1, &sprite_Hero_sequence_Main[0] }
};

// End of Sprite 'Hero'

// Dataset sprite graphics table
struct sprite_graphic_data_s all_sprite_graphics[ 1 ] = {
	{ .width = 8, .height = 8,
	.frame_data.num_frames = 1,
	.frame_data.frames = &sprite_Hero_frames[0],
	.sequence_data.num_sequences = 1,
	.sequence_data.sequences = &sprite_Hero_sequences[0] }
};


////////////////////////////
// Screen definitions
////////////////////////////

// Screen 'Main' btile data
struct btile_pos_s screen_Main_btile_pos[ 8 ] = {
	{ .type = TT_OBSTACLE, .row = 3, .col = 4, .btile_id = 1, .state_index = 1 },
	{ .type = TT_DECORATION, .row = 4, .col = 3, .btile_id = 0, .state_index = ASSET_NO_STATE },
	{ .type = TT_HARMFUL, .row = 5, .col = 4, .btile_id = 1, .state_index = 2 },
	{ .type = TT_OBSTACLE, .row = 2, .col = 3, .btile_id = 1, .state_index = ASSET_NO_STATE },
	{ .type = TT_DECORATION, .row = 2, .col = 6, .btile_id = 0, .state_index = ASSET_NO_STATE },
	{ .type = TT_OBSTACLE, .row = 4, .col = 5, .btile_id = 1, .state_index = ASSET_NO_STATE },
	{ .type = TT_DECORATION, .row = 5, .col = 3, .btile_id = 0, .state_index = ASSET_NO_STATE },
	{ .type = TT_OBSTACLE, .row = 5, .col = 6, .btile_id = 1, .state_index = ASSET_NO_STATE }
};

// Screen 'Main' enemy data
struct enemy_info_s screen_Main_enemies[ 1 ] = {
	{ .sprite = NULL, .num_graphic = 0, .color = INK_RED,
		.animation = {
			.delay_data = { .frame_delay = 6, .sequence_delay = 8 },
			.sequence_data = { .initial_sequence = 0 },
			.current =  { .sequence = 0, .sequence_counter = 0, .frame_delay_counter = 0, .sequence_delay_counter = 0 } },
		.position = { .x.value = 0 , .y.value = 0, .xmax = 0, .ymax = 0 },
		.movement = { .type = ENEMY_MOVE_LINEAR, .delay = 3, .delay_counter = 0,
			.data = { .linear = { 24, 48, 16, 40, 1, 2, 30, 20, 1, 2, 0, 0 } },
			.flags = 0 | F_ENEMY_MOVE_BOUNCE | F_ENEMY_MOVE_CHANGE_SEQUENCE_HORIZ },
		.state_index = 3 }
};

// Screen 'Main' item data
struct item_location_s screen_Main_items[ 1 ] = {
	{ 0, 2, 6 }
};

// Screen 'Main' crumb data
struct crumb_location_s screen_Main_crumbs[ 1 ] = {
	{ CRUMB_TYPE_PILL, 3, 3, 4 }
};

// Screen 'Main' hot zone data
struct hotzone_info_s screen_Main_hotzones[ 2 ] = {
	{ .position = { .x.part.integer = 48, .y.part.integer = 32, .xmax = 55, .ymax = 47 }, .state_index = 5 },
	{ .position = { .x.part.integer = 26, .y.part.integer = 21, .xmax = 30, .ymax = 23 }, .state_index = ASSET_NO_STATE }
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
		.title = "Main Hall",
		.btile_data = { 8, screen_Main_btile_pos },	// btile_data
		.enemy_data = { 1, screen_Main_enemies },	// enemy_data
		.hero_data = { 32, 24 },	// hero_data
		.item_data = { 1, screen_Main_items },	// item_data
		.crumb_data = { 1, screen_Main_crumbs },	// item_data
		.hotzone_data = { 2, screen_Main_hotzones },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 0, NULL },
		.flow_data.rule_tables.exit_screen = { 0, NULL },
		.flow_data.rule_tables.game_loop = { 0, NULL },
		.background_data = { BTILE_ID_ROCK, 128, { 2, 3, 4, 4 } }	// background_data
	}
};


// Global screen->dataset mapping table
struct screen_dataset_map_s screen_dataset_map[ 1 ] = {
	{ .dataset_num = 0, .dataset_local_screen_num = 0 },	// Screen 'Main'
};

// Screen 'Main' asset state table
struct asset_state_s screen_Main_asset_state[ 6 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
	{ .asset_state = 1, .asset_initial_state = 1 },	// Obstacle 'Door'
	{ .asset_state = 0, .asset_initial_state = 0 },	// Harmful 'Spikes'
	{ .asset_state = 0, .asset_initial_state = 0 },	// Enemy 'Bat'
	{ .asset_state = F_CRUMB_ACTIVE, .asset_initial_state = F_CRUMB_ACTIVE },	// Crumb 'Crumb1'
	{ .asset_state = 1, .asset_initial_state = 1 },	// Hotzone 'Exit'
};

// Global table of asset state tables for all screens
struct asset_state_table_s all_screen_asset_state_tables[ 1 ] = {
	{ .num_states = 6, .states = &screen_Main_asset_state[0] }
};

// Game Events rule table
// Game Events rule table has no rules defined
struct flow_rule_table_s game_events_rule_table = { 0, NULL };


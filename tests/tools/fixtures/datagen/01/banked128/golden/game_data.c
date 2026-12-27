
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

// screen areas

gfx_rect_t game_area = { GAME_AREA_TOP, GAME_AREA_LEFT, GAME_AREA_WIDTH, GAME_AREA_HEIGHT };

//////////////////////////////////////////
// CODESET DEFINITIONS
//////////////////////////////////////////

// global codeset functions table
struct codeset_function_info_s all_codeset_functions[ 1 ] = { 
	{ .bank_num = 6, .local_function_num = 0 },
};

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////

//////////////////////////////////////////
// BINARY DATA ITEMS
//////////////////////////////////////////

//////////////////////////////////////////
// END OF BINARY DATA ITEMS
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


///////////////////////////////////////////////////////////
//
// Flow data
//
///////////////////////////////////////////////////////////

// check tables for all dataset rules
struct flow_rule_check_s flow_rule_checks_00000[1] = {
	{ .type = RULE_CHECK_ENEMIES_KILLED_EQUAL, .data.enemies.count = 1 },
};

// action tables for all dataset rules
struct flow_rule_action_s flow_rule_actions_00000[1] = {
	{ .type = RULE_ACTION_TRACKER_SELECT_SONG, .data.tracker_song.num_song = 0 },
};

// Dataset home rule table

#define FLOW_NUM_RULES	1
struct flow_rule_s all_flow_rules[ FLOW_NUM_RULES ] = {
	{ .num_checks = 1, .checks = &flow_rule_checks_00000[0], .num_actions = 1, .actions = &flow_rule_actions_00000[0], },

};


// Global screen->dataset mapping table
struct screen_dataset_map_s screen_dataset_map[ 2 ] = {
	{ .dataset_num = 0, .dataset_local_screen_num = 0 },	// Screen 'Main'
	{ .dataset_num = 1, .dataset_local_screen_num = 0 },	// Screen 'Second'
};

// Screen 'Main' asset state table
struct asset_state_s screen_Main_asset_state[ 1 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
};

// Screen 'Second' asset state table
struct asset_state_s screen_Second_asset_state[ 2 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
	{ .asset_state = F_ENEMY_ACTIVE, .asset_initial_state = F_ENEMY_ACTIVE },	// Enemy 'Guard'
};

// Global table of asset state tables for all screens
struct asset_state_table_s all_screen_asset_state_tables[ 2 ] = {
	{ .num_states = 1, .states = &screen_Main_asset_state[0] },
	{ .num_states = 2, .states = &screen_Second_asset_state[0] }
};

// Game Events rule table
struct flow_rule_s *game_events_rule_table_rules[ 1 ] = {
	&all_flow_rules[ 0 ]
};
struct flow_rule_table_s game_events_rule_table = {
	.num_rules = 1,
	.rules = &game_events_rule_table_rules[0]
};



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

// No codesets defined

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////

// Check custom functions table
check_custom_function_t check_custom_functions[ 1 ] = {
	is_ready,
};

// Action custom function table
action_custom_function_t action_custom_functions[ 1 ] = {
	on_exit,
};


////////////////////////////
// Big Tile definitions
////////////////////////////

// Dataset BTILE byte arena
uint8_t all_dataset_btile_data[ 8 ] = {
	0xff,0x81,0xbd,0xa5,0xa5,0xbd,0x81,0xff,
};

// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are
uint8_t *btile_tiles[ 1 ] = {
	&all_dataset_btile_data[ 0 ],	// 0
};

// Start of Big tile 'Block'

// Frame 0: pointers 0 to 0 of btile_tiles
uint8_t btile_Block_frame_0_attrs[ 1 ] = {
	INK_YELLOW | PAPER_BLACK
};

// End of Big tile 'Block'

// Dataset BTile table
struct btile_s all_btiles[ 1 ] = {
	{ 1, 1, &btile_tiles[ 0 ], &btile_Block_frame_0_attrs[0] },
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
	{ .type = RULE_CHECK_USER_FLAG_IS_SET, .data.flag_state.flag = 0x01 },
};

struct flow_rule_check_s flow_rule_checks_00001[1] = {
	{ .type = RULE_CHECK_HERO_OVER_HOTZONE, .data.hotzone.num_hotzone = 1 },
};

struct flow_rule_check_s flow_rule_checks_00003[2] = {
	{ .type = RULE_CHECK_FLOW_VAR_EQUAL, .data.flow_var = { .var_id = 2, .value = 5 } },
	{ .type = RULE_CHECK_CALL_CUSTOM_FUNCTION, .data.custom = { .function_id = 0, .param = 0 } },
};

struct flow_rule_check_s flow_rule_checks_00004[1] = {
	{ .type = RULE_CHECK_LIVES_LESS_THAN, .data.lives.count = 2 },
};

// action tables for all dataset rules
struct flow_rule_action_s flow_rule_actions_00000[1] = {
	{ .type = RULE_ACTION_SET_USER_FLAG, .data.user_flag.flag = 0x02 },
};

struct flow_rule_action_s flow_rule_actions_00001[1] = {
	{ .type = RULE_ACTION_WARP_TO_SCREEN, .data.warp_to_screen = { .num_screen = 1, .hero_x = 100, .hero_y = 0, .flags = ACTION_WARP_TO_SCREEN_KEEP_HERO_Y } },
};

struct flow_rule_action_s flow_rule_actions_00002[1] = {
	{ .type = RULE_ACTION_CALL_CUSTOM_FUNCTION, .data.custom = { .function_id = 0, .param = 3 } },
};

struct flow_rule_action_s flow_rule_actions_00003[2] = {
	{ .type = RULE_ACTION_FLOW_VAR_INC, .data.flow_var = { .var_id = 3, .value = 0 } },
	{ .type = RULE_ACTION_DISABLE_BTILE, .data.btile.num_btile = 1 },
};

struct flow_rule_action_s flow_rule_actions_00004[1] = {
	{ .type = RULE_ACTION_PLAY_SOUND, .data.play_sound.sound_id = 3 },
};

// Dataset home rule table

#define FLOW_NUM_RULES	5
struct flow_rule_s all_flow_rules[ FLOW_NUM_RULES ] = {
	{ .num_checks = 1, .checks = &flow_rule_checks_00000[0], .num_actions = 1, .actions = &flow_rule_actions_00000[0], },
	{ .num_checks = 1, .checks = &flow_rule_checks_00001[0], .num_actions = 1, .actions = &flow_rule_actions_00001[0], },
	{ .num_checks = 0, .checks = NULL, .num_actions = 1, .actions = &flow_rule_actions_00002[0], },
	{ .num_checks = 2, .checks = &flow_rule_checks_00003[0], .num_actions = 2, .actions = &flow_rule_actions_00003[0], },
	{ .num_checks = 1, .checks = &flow_rule_checks_00004[0], .num_actions = 1, .actions = &flow_rule_actions_00004[0], },

};


////////////////////////////
// Screen definitions
////////////////////////////

// Screen 'Main' btile data
struct btile_pos_s screen_Main_btile_pos[ 1 ] = {
	{ .type = TT_DECORATION, .row = 4, .col = 4, .btile_id = 0, .state_index = ASSET_NO_STATE }
};

// Screen 'Main' hot zone data
struct hotzone_info_s screen_Main_hotzones[ 2 ] = {
	{ .position = { .x.part.integer = 80, .y.part.integer = 80, .xmax = 87, .ymax = 87 }, .state_index = ASSET_NO_STATE },
	{ .position = { .x.part.integer = 240, .y.part.integer = 96, .xmax = 247, .ymax = 111 }, .state_index = ASSET_NO_STATE }
};

// Screen 'Main' flow rules
struct flow_rule_s *screen_Main_enter_screen_rules[ 1 ] = {
	&all_flow_rules[ 0 ]
};
struct flow_rule_s *screen_Main_exit_screen_rules[ 1 ] = {
	&all_flow_rules[ 2 ]
};
struct flow_rule_s *screen_Main_game_loop_rules[ 1 ] = {
	&all_flow_rules[ 1 ]
};
// Screen 'Second' btile data
struct btile_pos_s screen_Second_btile_pos[ 2 ] = {
	{ .type = TT_DECORATION, .row = 4, .col = 4, .btile_id = 0, .state_index = ASSET_NO_STATE },
	{ .type = TT_OBSTACLE, .row = 12, .col = 1, .btile_id = 0, .state_index = 1 }
};

// Screen 'Second' flow rules
struct flow_rule_s *screen_Second_enter_screen_rules[ 1 ] = {
	&all_flow_rules[ 0 ]
};
struct flow_rule_s *screen_Second_game_loop_rules[ 1 ] = {
	&all_flow_rules[ 3 ]
};

////////////////////////////
// Map definition
////////////////////////////

// dataset map

struct map_screen_s all_screens[ 2 ] = {
	// Screen 'Main'
	{
		.global_screen_num = 0,
		.title = NULL,
		.btile_data = { 1, screen_Main_btile_pos },	// btile_data
		.enemy_data = { 0, NULL },	// enemy_data
		.hero_data = { 16, 16 },	// hero_data
		.hotzone_data = { 2, screen_Main_hotzones },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 1, &screen_Main_enter_screen_rules[0] },
		.flow_data.rule_tables.exit_screen = { 1, &screen_Main_exit_screen_rules[0] },
		.flow_data.rule_tables.game_loop = { 1, &screen_Main_game_loop_rules[0] },
		.background_data = { 0, 0, { 0,0,0,0 } }	// background_data
	},
	// Screen 'Second'
	{
		.global_screen_num = 1,
		.title = NULL,
		.btile_data = { 2, screen_Second_btile_pos },	// btile_data
		.enemy_data = { 0, NULL },	// enemy_data
		.hero_data = { 16, 16 },	// hero_data
		.hotzone_data = { 0, NULL },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 1, &screen_Second_enter_screen_rules[0] },
		.flow_data.rule_tables.exit_screen = { 0, NULL },
		.flow_data.rule_tables.game_loop = { 1, &screen_Second_game_loop_rules[0] },
		.background_data = { 0, 0, { 0,0,0,0 } }	// background_data
	}
};


// Global screen->dataset mapping table
struct screen_dataset_map_s screen_dataset_map[ 2 ] = {
	{ .dataset_num = 0, .dataset_local_screen_num = 0 },	// Screen 'Main'
	{ .dataset_num = 0, .dataset_local_screen_num = 1 },	// Screen 'Second'
};

// Screen 'Main' asset state table
struct asset_state_s screen_Main_asset_state[ 1 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
};

// Screen 'Second' asset state table
struct asset_state_s screen_Second_asset_state[ 2 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
	{ .asset_state = 1, .asset_initial_state = 1 },	// Obstacle 'Gate'
};

// Global table of asset state tables for all screens
struct asset_state_table_s all_screen_asset_state_tables[ 2 ] = {
	{ .num_states = 1, .states = &screen_Main_asset_state[0] },
	{ .num_states = 2, .states = &screen_Second_asset_state[0] }
};

// Game Events rule table
struct flow_rule_s *game_events_rule_table_rules[ 1 ] = {
	&all_flow_rules[ 4 ]
};
struct flow_rule_table_s game_events_rule_table = {
	.num_rules = 1,
	.rules = &game_events_rule_table_rules[0]
};


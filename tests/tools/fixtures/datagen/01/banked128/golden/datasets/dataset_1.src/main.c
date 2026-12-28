///////////////////////////////////////////////////////////////////////////
//
// Game data for the High banks - automatically generated with datagen.pl
//
////////////////////////////////&//////////////////////////////////////////

// G7: route the ZX <arch/spectrum.h> through the platform shim (byte-identical
// on ZX; provides inert INK_/PAPER_ on CPC).  <sound/bit.h> (ZX beeper BEEPFX_*
// constants) is ZX-only — guard it for CPC (CPC audio is Phase AU4).
#include "rage1/platform.h"
#if defined( BUILD_FEATURE_PLATFORM_ZX48 ) || defined( BUILD_FEATURE_PLATFORM_ZX128 )
#include <sound/bit.h>
#endif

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
	0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,0x3c,
};

// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are
uint8_t *btile_tiles[ 1 ] = {
	&all_dataset_btile_data[ 0 ],	// 0
};

// Start of Big tile 'Rock'

// Frame 0: pointers 0 to 0 of btile_tiles
uint8_t btile_Rock_frame_0_attrs[ 1 ] = {
	INK_WHITE | PAPER_RED
};

// End of Big tile 'Rock'

// Dataset BTile table
struct btile_s all_btiles[ 1 ] = {
	{ 1, 1, &btile_tiles[ 0 ], &btile_Rock_frame_0_attrs[0] },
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
	{ .type = RULE_CHECK_HERO_OVER_HOTZONE, .data.hotzone.num_hotzone = 0 },
};

// action tables for all dataset rules
struct flow_rule_action_s flow_rule_actions_00000[1] = {
	{ .type = RULE_ACTION_WARP_TO_SCREEN, .data.warp_to_screen = { .num_screen = 0, .hero_x = 40, .hero_y = 48, .flags = 0 } },
};

// Dataset 1 rule table

#define FLOW_NUM_RULES	1
struct flow_rule_s all_flow_rules[ FLOW_NUM_RULES ] = {
	{ .num_checks = 1, .checks = &flow_rule_checks_00000[0], .num_actions = 1, .actions = &flow_rule_actions_00000[0], },

};


////////////////////////////
// Screen definitions
////////////////////////////

// Screen 'Second' btile data
struct btile_pos_s screen_Second_btile_pos[ 1 ] = {
	{ .type = TT_DECORATION, .row = 6, .col = 6, .btile_id = 0, .state_index = ASSET_NO_STATE }
};

// Screen 'Second' enemy data
struct enemy_info_s screen_Second_enemies[ 1 ] = {
	{ .sprite = NULL, .num_graphic = 0, .color = INK_GREEN,
		.animation = {
			.delay_data = { .frame_delay = 2, .sequence_delay = 1 },
			.sequence_data = { .initial_sequence = 0 },
			.current =  { .sequence = 0, .sequence_counter = 0, .frame_delay_counter = 0, .sequence_delay_counter = 0 } },
		.position = { .x.value = 0 , .y.value = 0, .xmax = 0, .ymax = 0 },
		.movement = { .type = ENEMY_MOVE_LINEAR, .delay = 1, .delay_counter = 0,
			.data = { .linear = { 8, 96, 64, 64, 1, 0, 8, 64, 1, 0, 0, 0 } },
			.flags = 0 },
		.state_index = 1 }
};

// Screen 'Second' hot zone data
struct hotzone_info_s screen_Second_hotzones[ 1 ] = {
	{ .position = { .x.part.integer = 8, .y.part.integer = 8, .xmax = 15, .ymax = 15 }, .state_index = ASSET_NO_STATE }
};

// Screen 'Second' flow rules
struct flow_rule_s *screen_Second_game_loop_rules[ 1 ] = {
	&all_flow_rules[ 0 ]
};

////////////////////////////
// Map definition
////////////////////////////

// dataset map

struct map_screen_s all_screens[ 1 ] = {
	// Screen 'Second'
	{
		.global_screen_num = 1,
		.title = NULL,
		.btile_data = { 1, screen_Second_btile_pos },	// btile_data
		.enemy_data = { 1, screen_Second_enemies },	// enemy_data
		.hero_data = { 24, 24 },	// hero_data
		.hotzone_data = { 1, screen_Second_hotzones },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 0, NULL },
		.flow_data.rule_tables.exit_screen = { 0, NULL },
		.flow_data.rule_tables.game_loop = { 1, &screen_Second_game_loop_rules[0] },
		.background_data = { 0, 0, { 0,0,0,0 } }	// background_data
	}
};


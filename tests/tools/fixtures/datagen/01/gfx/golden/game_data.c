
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


////////////////////////////
// Big Tile definitions
////////////////////////////

// Dataset BTILE byte arena
uint8_t all_dataset_btile_data[ 47 ] = {
	0xff,0x81,0xbd,0xa5,0xa5,0xbd,0x81,0xff,0xf0,0xf0,0xf0,0xf0,0xf0,0xf0,0xf0,0xaa,
	0xaa,0xaa,0xaa,0xaa,0xaa,0xaa,0xaa,0x55,0x55,0x55,0x55,0x55,0x55,0x55,0x55,0x80,
	0x40,0x20,0x10,0x08,0x04,0x02,0x01,0x00,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,
};

// Pointers to the cells of the BTILEs.  Each BTILE says below where its own are
uint8_t *btile_tiles[ 6 ] = {
	&all_dataset_btile_data[ 15 ],	// 0
	&all_dataset_btile_data[ 23 ],	// 1
	&all_dataset_btile_data[ 0 ],	// 2
	&all_dataset_btile_data[ 31 ],	// 3
	&all_dataset_btile_data[ 7 ],	// 4
	&all_dataset_btile_data[ 39 ],	// 5
};

// Start of Big tile 'Anim'

// Frame 0: pointers 0 to 0 of btile_tiles
// Frame 1: pointers 1 to 1 of btile_tiles
uint8_t btile_Anim_frame_0_attrs[ 1 ] = {
	INK_GREEN | PAPER_BLACK
};
uint8_t btile_Anim_frame_1_attrs[ 1 ] = {
	INK_GREEN | PAPER_BLACK | BRIGHT
};
struct btile_frame_s btile_Anim_frames[ 2 ] = {
	{ .tiles = &btile_tiles[ 0 ], .attrs = &btile_Anim_frame_0_attrs[0] },
	{ .tiles = &btile_tiles[ 1 ], .attrs = &btile_Anim_frame_1_attrs[0] }
};

uint8_t btile_Anim_sequence_Blink_frame_numbers[ 2 ] = { 0,1 };
struct animation_sequence_s btile_Anim_sequences[ 1 ] = {
	{ .num_frames = 2, .frame_numbers = &btile_Anim_sequence_Blink_frame_numbers[0] }
};


// End of Big tile 'Anim'


// Start of Big tile 'Block'

// Frame 0: pointers 2 to 2 of btile_tiles
uint8_t btile_Block_frame_0_attrs[ 1 ] = {
	INK_YELLOW | PAPER_BLACK
};
struct btile_frame_s btile_Block_frames[ 1 ] = {
	{ .tiles = &btile_tiles[ 2 ], .attrs = &btile_Block_frame_0_attrs[0] }
};


// End of Big tile 'Block'


// Start of Big tile 'Png'

// Frame 0: pointers 3 to 3 of btile_tiles
uint8_t btile_Png_frame_0_attrs[ 1 ] = {
	INK_RED | PAPER_BLACK | BRIGHT
};
struct btile_frame_s btile_Png_frames[ 1 ] = {
	{ .tiles = &btile_tiles[ 3 ], .attrs = &btile_Png_frame_0_attrs[0] }
};


// End of Big tile 'Png'


// Start of Big tile 'Wide'

// Frame 0: pointers 4 to 5 of btile_tiles
uint8_t btile_Wide_frame_0_attrs[ 2 ] = {
	INK_CYAN | PAPER_BLUE,
	INK_MAGENTA | PAPER_BLUE
};
struct btile_frame_s btile_Wide_frames[ 1 ] = {
	{ .tiles = &btile_tiles[ 4 ], .attrs = &btile_Wide_frame_0_attrs[0] }
};


// End of Big tile 'Wide'

// Dataset BTile table
struct btile_s all_btiles[ 4 ] = {
	{ .num_rows = 1, .num_cols = 1, .num_frames = 2, .frames = &btile_Anim_frames[0], .num_sequences = 1, .sequences = &btile_Anim_sequences[0] },
	{ .num_rows = 1, .num_cols = 1, .num_frames = 1, .frames = &btile_Block_frames[0], .num_sequences = 0, .sequences = NULL },
	{ .num_rows = 1, .num_cols = 1, .num_frames = 1, .frames = &btile_Png_frames[0], .num_sequences = 0, .sequences = NULL },
	{ .num_rows = 1, .num_cols = 2, .num_frames = 1, .frames = &btile_Wide_frames[0], .num_sequences = 0, .sequences = NULL },
};
// End of Dataset BTile table


////////////////////////////
// Sprite definitions
////////////////////////////

// Sprite 'Ghost'
// Pixel and mask data ordered by column (SP1 format)

uint8_t sprite_Ghost_data[] = {
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00,
0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81, 0x7e, 0x81,
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00,
0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42, 0xbd, 0x42,
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00
};
uint8_t *sprite_Ghost_frames[] = {
	&sprite_Ghost_data[16],
	&sprite_Ghost_data[48]
};
uint8_t sprite_Ghost_sequence_Walk[2] = { 1,0 };
uint8_t sprite_Ghost_sequence_Main[2] = { 0,1 };
struct animation_sequence_s sprite_Ghost_sequences[2] = {
	{ 2, &sprite_Ghost_sequence_Walk[0] },
	{ 2, &sprite_Ghost_sequence_Main[0] }
};

// End of Sprite 'Ghost'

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

// Sprite 'PngSprite'
// Pixel and mask data ordered by column (SP1 format)

uint8_t sprite_PngSprite_data[] = {
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00,
0xff, 0x00, 0x81, 0x00, 0x81, 0x3c, 0x81, 0x3c, 0x81, 0x3c, 0x81, 0x3c, 0x81, 0x00, 0xff, 0x00,
0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00, 0xff, 0x00
};
uint8_t *sprite_PngSprite_frames[] = {
	&sprite_PngSprite_data[16]
};
uint8_t sprite_PngSprite_sequence_Main[1] = { 0 };
struct animation_sequence_s sprite_PngSprite_sequences[1] = {
	{ 1, &sprite_PngSprite_sequence_Main[0] }
};

// End of Sprite 'PngSprite'

// Dataset sprite graphics table
struct sprite_graphic_data_s all_sprite_graphics[ 3 ] = {
	{ .width = 8, .height = 8,
	.frame_data.num_frames = 2,
	.frame_data.frames = &sprite_Ghost_frames[0],
	.sequence_data.num_sequences = 2,
	.sequence_data.sequences = &sprite_Ghost_sequences[0] },

	{ .width = 8, .height = 8,
	.frame_data.num_frames = 1,
	.frame_data.frames = &sprite_Hero_frames[0],
	.sequence_data.num_sequences = 1,
	.sequence_data.sequences = &sprite_Hero_sequences[0] },

	{ .width = 8, .height = 8,
	.frame_data.num_frames = 1,
	.frame_data.frames = &sprite_PngSprite_frames[0],
	.sequence_data.num_sequences = 1,
	.sequence_data.sequences = &sprite_PngSprite_sequences[0] }
};


////////////////////////////
// Screen definitions
////////////////////////////

// Screen 'Main' btile data
struct btile_pos_s screen_Main_btile_pos[ 4 ] = {
	{ .type = TT_DECORATION, .row = 4, .col = 4, .btile_id = 1, .state_index = ASSET_NO_STATE },
	{ .type = TT_DECORATION, .row = 6, .col = 6, .btile_id = 0, .state_index = ASSET_NO_STATE },
	{ .type = TT_OBSTACLE, .row = 8, .col = 8, .btile_id = 3, .state_index = ASSET_NO_STATE },
	{ .type = TT_DECORATION, .row = 10, .col = 10, .btile_id = 2, .state_index = ASSET_NO_STATE }
};

// Screen 'Main' animated btile records
struct animated_btile_s screen_Main_animated_btiles[ 1 ] = {
	{ .btile_id = 0, .btile_pos_id = 1, .anim.delay_data.frame_delay = 5, .anim.delay_data.sequence_delay = 10, .anim.sequence_data.initial_sequence = 0, .anim.current.sequence = 0 },
};

// Screen 'Main' enemy data
struct enemy_info_s screen_Main_enemies[ 2 ] = {
	{ .sprite = NULL, .num_graphic = 0, .color = INK_WHITE,
		.animation = {
			.delay_data = { .frame_delay = 4, .sequence_delay = 7 },
			.sequence_data = { .initial_sequence = 0 },
			.current =  { .sequence = 0, .sequence_counter = 0, .frame_delay_counter = 0, .sequence_delay_counter = 0 } },
		.position = { .x.value = 0 , .y.value = 0, .xmax = 0, .ymax = 0 },
		.movement = { .type = ENEMY_MOVE_LINEAR, .delay = 1, .delay_counter = 0,
			.data = { .linear = { 8, 200, 96, 96, 2, 0, 40, 96, 2, 0, 0, 1 } },
			.flags = 0 },
		.state_index = 1 },
	{ .sprite = NULL, .num_graphic = 2, .color = INK_YELLOW,
		.animation = {
			.delay_data = { .frame_delay = 3, .sequence_delay = 9 },
			.sequence_data = { .initial_sequence = 0 },
			.current =  { .sequence = 0, .sequence_counter = 0, .frame_delay_counter = 0, .sequence_delay_counter = 0 } },
		.position = { .x.value = 0 , .y.value = 0, .xmax = 0, .ymax = 0 },
		.movement = { .type = ENEMY_MOVE_LINEAR, .delay = 2, .delay_counter = 0,
			.data = { .linear = { 120, 120, 8, 150, 0, 1, 120, 20, 0, 1, 0, 0 } },
			.flags = 0 },
		.state_index = 2 }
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
		.btile_data = { 4, screen_Main_btile_pos },	// btile_data
		.animated_btile_data = { 1, screen_Main_animated_btiles },	// btile_data
		.enemy_data = { 2, screen_Main_enemies },	// enemy_data
		.hero_data = { 16, 16 },	// hero_data
		.hotzone_data = { 0, NULL },	// hotzone_data
		.flow_data.rule_tables.enter_screen = { 0, NULL },
		.flow_data.rule_tables.exit_screen = { 0, NULL },
		.flow_data.rule_tables.game_loop = { 0, NULL },
		.background_data = { 0, 0, { 0,0,0,0 } }	// background_data
	}
};


// Global screen->dataset mapping table
struct screen_dataset_map_s screen_dataset_map[ 1 ] = {
	{ .dataset_num = 0, .dataset_local_screen_num = 0 },	// Screen 'Main'
};

// Screen 'Main' asset state table
struct asset_state_s screen_Main_asset_state[ 3 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
	{ .asset_state = F_ENEMY_ACTIVE, .asset_initial_state = F_ENEMY_ACTIVE },	// Enemy 'Ghost1'
	{ .asset_state = F_ENEMY_ACTIVE, .asset_initial_state = F_ENEMY_ACTIVE },	// Enemy 'Square1'
};

// Global table of asset state tables for all screens
struct asset_state_table_s all_screen_asset_state_tables[ 1 ] = {
	{ .num_states = 3, .states = &screen_Main_asset_state[0] }
};

// Game Events rule table
// Game Events rule table has no rules defined
struct flow_rule_table_s game_events_rule_table = { 0, NULL };


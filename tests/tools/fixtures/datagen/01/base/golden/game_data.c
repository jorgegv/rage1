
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


// Global screen->dataset mapping table
struct screen_dataset_map_s screen_dataset_map[ 1 ] = {
	{ .dataset_num = 0, .dataset_local_screen_num = 0 },	// Screen 'Main'
};

// Screen 'Main' asset state table
struct asset_state_s screen_Main_asset_state[ 1 ] = {
	{ .asset_state = 0, .asset_initial_state = 0 },	// Screen state
};

// Global table of asset state tables for all screens
struct asset_state_table_s all_screen_asset_state_tables[ 1 ] = {
	{ .num_states = 1, .states = &screen_Main_asset_state[0] }
};

// Game Events rule table
// Game Events rule table has no rules defined
struct flow_rule_table_s game_events_rule_table = { 0, NULL };


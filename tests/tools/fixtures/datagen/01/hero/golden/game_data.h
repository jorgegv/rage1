#ifndef _GAME_DATA_H
#define _GAME_DATA_H

#include <stdint.h>

#include "rage1/gfx.h"
#include "rage1/dataset.h"

extern struct dataset_assets_s all_assets_dataset_home;


////////////////////////////
// Big Tile definitions
////////////////////////////

#define BTILE_BLOCK	( &home_assets->all_btiles[ 0 ] )
#define BTILE_ID_BLOCK	0

/////////////////////////////
// Hero definition
/////////////////////////////

#define	HERO_SPRITE_ID			0
#define	HERO_SPRITE_SEQUENCE_UP		3
#define	HERO_SPRITE_SEQUENCE_DOWN	2
#define	HERO_SPRITE_SEQUENCE_LEFT	1
#define	HERO_SPRITE_SEQUENCE_RIGHT	0
#define	HERO_SPRITE_STEADY_FRAME_UP	0
#define	HERO_SPRITE_STEADY_FRAME_DOWN	1
#define	HERO_SPRITE_STEADY_FRAME_LEFT	2
#define	HERO_SPRITE_STEADY_FRAME_RIGHT	3
#define	HERO_SPRITE_ANIMATION_DELAY	3
#define HERO_SPRITE_WIDTH		8
#define HERO_SPRITE_HEIGHT		8
// FFP value: 256 * 1.5
#define	HERO_MOVE_HSTEP			384
// FFP value: 256 * 0.75
#define	HERO_MOVE_VSTEP			192
// FFP value: 256 * 1.34164078649987
#define	HERO_MOVE_HSTEP_DIAG		343
// FFP value: 256 * 0.335410196624968
#define	HERO_MOVE_VSTEP_DIAG		85
// HERO_MOVE_X{MIN,MAX} / Y{MIN,MAX} are screen pixel coordinates with HAL
// type gfx_xpos_t / gfx_ypos_t (uint8_t on ZX, uint16_t on CPC/Layer-2).
// Emitted as bare #defines so they remain usable in compile-time arithmetic
// (e.g. `HERO_MOVE_YMIN * 256` in banked hero.c).  See gfx.md Phase G4-4.
#define	HERO_MOVE_XMIN			8
#define	HERO_MOVE_XMAX			240
#define	HERO_MOVE_YMIN			8
#define	HERO_MOVE_YMAX			168
#define	HERO_NUM_LIVES			5
#define	HERO_LIVES_BTILE_NUM		BTILE_ID_BLOCK
#define HERO_HEALTH_MAX			10
#define HERO_ENEMY_DAMAGE		2
#define HERO_IMMUNITY_PERIOD		50
#define HERO_HEALTH_DISPLAY_FUNCTION	show_health

// external declaration for custom health display function
void show_health( void );


//////////////////////////////
// Bullets definition
//////////////////////////////

#define	BULLET_MAX_BULLETS		3
#define	BULLET_SPRITE_WIDTH		8
#define	BULLET_SPRITE_HEIGHT		8
#define BULLET_SPRITE_ID		1
#define	BULLET_SPRITE_XTHRESH		6
#define	BULLET_SPRITE_YTHRESH		4
#define	BULLET_MOVEMENT_DX		4
#define	BULLET_MOVEMENT_DY		2
#define	BULLET_MOVEMENT_DELAY		1
#define	BULLET_RELOAD_DELAY		6
#define BULLET_SPRITE_FRAME_UP		1
#define BULLET_SPRITE_FRAME_DOWN	1
#define BULLET_SPRITE_FRAME_LEFT	0
#define BULLET_SPRITE_FRAME_RIGHT	0

#define BULLET_INITIAL_ENABLE		0


// Global Items table
#define INVENTORY_MAX_ITEMS 1
#define INVENTORY_ALL_ITEMS_MASK 1
extern struct item_info_s all_items[];

// Item constants
#define	INVENTORY_ITEM_GUN	1
#define	INVENTORY_ITEM_GUN_NUM	0

#define WEAPON_ITEM INVENTORY_ITEM_GUN
#define WEAPON_ITEM_NUM INVENTORY_ITEM_GUN_NUM

// GAME_AREA definitions
#define GAME_AREA_TOP	1
#define GAME_AREA_LEFT	1
#define GAME_AREA_BOTTOM	21
#define GAME_AREA_RIGHT	30
#define GAME_AREA_WIDTH	( GAME_AREA_RIGHT - GAME_AREA_LEFT + 1 )
#define GAME_AREA_HEIGHT	( GAME_AREA_BOTTOM - GAME_AREA_TOP + 1 )
extern gfx_rect_t game_area;



// LIVES_AREA definitions
#define LIVES_AREA_TOP	23
#define LIVES_AREA_LEFT	1
#define LIVES_AREA_BOTTOM	23
#define LIVES_AREA_RIGHT	10
#define LIVES_AREA_WIDTH	( LIVES_AREA_RIGHT - LIVES_AREA_LEFT + 1 )
#define LIVES_AREA_HEIGHT	( LIVES_AREA_BOTTOM - LIVES_AREA_TOP + 1 )
extern gfx_rect_t lives_area;



// INVENTORY_AREA definitions
#define INVENTORY_AREA_TOP	23
#define INVENTORY_AREA_LEFT	21
#define INVENTORY_AREA_BOTTOM	23
#define INVENTORY_AREA_RIGHT	30
#define INVENTORY_AREA_WIDTH	( INVENTORY_AREA_RIGHT - INVENTORY_AREA_LEFT + 1 )
#define INVENTORY_AREA_HEIGHT	( INVENTORY_AREA_BOTTOM - INVENTORY_AREA_TOP + 1 )
extern gfx_rect_t inventory_area;



// game configuration data
#define MAP_NUM_SCREENS	1
#define MAP_INITIAL_SCREEN	0
#define DEFAULT_BG_ATTR ( INK_WHITE | PAPER_BLACK )

// sound effect constants

// maximum sprite and heap usage
#define BUILD_MAX_NUM_SPRITES_PER_SCREEN	4
#define BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN	16

// 20 bytes for a safety margin, plus 6 bytes per allocation, plus 20
// bytes per sprite, plus 24 bytes per sprite char
#define BUILD_MAX_HEAP_SPRITE_USAGE		604

// max dataset size when uncompressed to $5B00
#define	BUILD_MAX_DATASET_SIZE			8868


// Number of enemies alive at game start (the active ones)
#define	GAME_NUM_TOTAL_ENEMIES	0


//////////////////////////////////////////
// CODESET DEFINITIONS
//////////////////////////////////////////

#define	NUM_CODESETS	0

// No codesets defined
// codeset function call macros for each function

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////

// game config


#define run_game_function_crumb_action()                 
#define run_game_function_game_end()                     
#define run_game_function_game_over()                    
#define run_game_function_intro()                        
#define run_game_function_menu()                         
#define run_game_function_user_cells_loaded()            
#define run_game_function_user_game_init()               
#define run_game_function_user_game_loop()               
#define run_game_function_user_init()                    

// Crumb actions functions table
// Interrupt configuration
#define RAGE1_CONFIG_INT128_IV_TABLE_ADDR                 0x8000
#define RAGE1_CONFIG_INT128_ISR_VECTOR_BYTE               0x81
#define RAGE1_CONFIG_INT128_ISR_ADDRESS                   0x8181
#define RAGE1_CONFIG_INT128_BASE_CODE_ADDRESS             0x8184

#endif // _GAME_DATA_H

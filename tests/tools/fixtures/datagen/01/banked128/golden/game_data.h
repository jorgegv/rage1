#ifndef _GAME_DATA_H
#define _GAME_DATA_H

#include <stdint.h>

#include "rage1/gfx.h"
#include "rage1/dataset.h"

extern struct dataset_assets_s all_assets_dataset_home;


////////////////////////////
// Big Tile definitions
////////////////////////////


////////////////////////////
// Big Tile definitions
////////////////////////////


////////////////////////////
// Big Tile definitions
////////////////////////////

#define BTILE_BLOCK	( &home_assets->all_btiles[ 0 ] )
#define BTILE_ID_BLOCK	0
#define BTILE_ROCK	( &home_assets->all_btiles[ 1 ] )
#define BTILE_ID_ROCK	1

/////////////////////////////
// Hero definition
/////////////////////////////

#define	HERO_SPRITE_ID			0
#define	HERO_SPRITE_SEQUENCE_UP		0
#define	HERO_SPRITE_SEQUENCE_DOWN	0
#define	HERO_SPRITE_SEQUENCE_LEFT	0
#define	HERO_SPRITE_SEQUENCE_RIGHT	0
#define	HERO_SPRITE_STEADY_FRAME_UP	0
#define	HERO_SPRITE_STEADY_FRAME_DOWN	0
#define	HERO_SPRITE_STEADY_FRAME_LEFT	0
#define	HERO_SPRITE_STEADY_FRAME_RIGHT	0
#define	HERO_SPRITE_ANIMATION_DELAY	2
#define HERO_SPRITE_WIDTH		8
#define HERO_SPRITE_HEIGHT		8
// FFP value: 256 * 1
#define	HERO_MOVE_HSTEP			256
// FFP value: 256 * 1
#define	HERO_MOVE_VSTEP			256
// FFP value: 256 * 0.707106781186548
#define	HERO_MOVE_HSTEP_DIAG		181
// FFP value: 256 * 0.707106781186547
#define	HERO_MOVE_VSTEP_DIAG		181
// HERO_MOVE_X{MIN,MAX} / Y{MIN,MAX} are screen pixel coordinates with HAL
// type gfx_xpos_t / gfx_ypos_t (uint8_t on ZX, uint16_t on CPC/Layer-2).
// Emitted as bare #defines so they remain usable in compile-time arithmetic
// (e.g. `HERO_MOVE_YMIN * 256` in banked hero.c).  See gfx.md Phase G4-4.
#define	HERO_MOVE_XMIN			8
#define	HERO_MOVE_XMAX			240
#define	HERO_MOVE_YMIN			8
#define	HERO_MOVE_YMAX			168
#define	HERO_NUM_LIVES			3
#define	HERO_LIVES_BTILE_NUM		BTILE_ID_BLOCK
#define HERO_HEALTH_MAX			1
#define HERO_ENEMY_DAMAGE		1
#define HERO_IMMUNITY_PERIOD		0
#define HERO_HEALTH_DISPLAY_FUNCTION	


// GAME_AREA definitions
#define GAME_AREA_TOP	1
#define GAME_AREA_LEFT	1
#define GAME_AREA_BOTTOM	21
#define GAME_AREA_RIGHT	30
#define GAME_AREA_WIDTH	( GAME_AREA_RIGHT - GAME_AREA_LEFT + 1 )
#define GAME_AREA_HEIGHT	( GAME_AREA_BOTTOM - GAME_AREA_TOP + 1 )
extern gfx_rect_t game_area;



// game configuration data
#define MAP_NUM_SCREENS	2
#define MAP_INITIAL_SCREEN	0
#define DEFAULT_BG_ATTR ( INK_WHITE | PAPER_BLACK )

// sound effect constants

// maximum sprite and heap usage
#define BUILD_MAX_NUM_SPRITES_PER_SCREEN	2
#define BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN	8

// 20 bytes for a safety margin, plus 6 bytes per allocation, plus 20
// bytes per sprite, plus 24 bytes per sprite char
#define BUILD_MAX_HEAP_SPRITE_USAGE		312

// max dataset size when uncompressed to $5B00
#define	BUILD_MAX_DATASET_SIZE			9160


// Number of enemies alive at game start (the active ones)
#define	GAME_NUM_TOTAL_ENEMIES	1

/////////////////////
// Tracker songs
/////////////////////

#define TRACKER_SONG_TITLE	0
#define TRACKER_SONG_TUNE	1
#define TRACKER_IN_GAME_SONG	TRACKER_SONG_TUNE
#define TRACKER_SOUNDFX_NUM_EFFECTS 2
#define TRACKER_SOUNDFX_CHANNEL 1
#define TRACKER_SOUNDFX_VOLUME 12

//////////////////////////////////////////
// CODESET DEFINITIONS
//////////////////////////////////////////

#define	NUM_CODESETS	1

// bank of each codeset (codeset_valid_banks in etc/rage1-config.yml)
#define CODESET_VALID_BANKS	{ 6 }

// global indexes of codeset functions
#define CODESET_FUNCTION_MENU_FN	(0)

// codeset function call macros for each function
#define CALL_CODESET_FUNCTION_MENU_FN()                       (codeset_call_function( CODESET_FUNCTION_MENU_FN ))
#define CALL_CODESET_FUNCTION_INTRO_FN()                      (intro_fn())

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////

// extern declarations for binary data items
extern uint8_t banked_blob[];

// game config
void intro_fn( void );

#define run_game_function_crumb_action()                 
#define run_game_function_game_end()                     
#define run_game_function_game_over()                    
#define run_game_function_intro()                        CALL_CODESET_FUNCTION_INTRO_FN()
#define run_game_function_menu()                         CALL_CODESET_FUNCTION_MENU_FN()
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

// codeset_call_function(), for the CALL_CODESET_FUNCTION_*() macros
#include "rage1/codeset.h"

#endif // _GAME_DATA_H

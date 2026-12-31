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


// Global Crumb Types table
#define CRUMB_NUM_TYPES 1

// Crumb constants
#define	CRUMB_TYPE_PILL	0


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



// DEBUG_AREA definitions
#define DEBUG_AREA_TOP	0
#define DEBUG_AREA_LEFT	1
#define DEBUG_AREA_BOTTOM	0
#define DEBUG_AREA_RIGHT	15
#define DEBUG_AREA_WIDTH	( DEBUG_AREA_RIGHT - DEBUG_AREA_LEFT + 1 )
#define DEBUG_AREA_HEIGHT	( DEBUG_AREA_BOTTOM - DEBUG_AREA_TOP + 1 )
extern gfx_rect_t debug_area;



// game configuration data
#define MAP_NUM_SCREENS	1
#define MAP_INITIAL_SCREEN	0
#define DEFAULT_BG_ATTR ( INK_WHITE | PAPER_BLACK )

// sound effect constants
#define SOUND_ENEMY_KILLED BEEPFX_HIT_3
// JSP sprite pool sizing constants
#define GFX_JSP_MAX_SPRITES		1
#define GFX_JSP_MAX_SPRITE_ROWS		1
#define GFX_JSP_MAX_SPRITE_COLS		1


// maximum sprite and heap usage
#define BUILD_MAX_NUM_SPRITES_PER_SCREEN	1
#define BUILD_MAX_NUM_SPRITECHARS_PER_SCREEN	4

// 20 bytes for a safety margin, plus 6 bytes per allocation, plus 20
// bytes per sprite, plus 24 bytes per sprite char
#define BUILD_MAX_HEAP_SPRITE_USAGE		0

// max dataset size when uncompressed to $5B00
#define	BUILD_MAX_DATASET_SIZE			9472


// custom charset minimum and maximum characters
#define CUSTOM_CHARSET_MIN_CHAR 32
#define CUSTOM_CHARSET_MAX_CHAR 34

// gamearea default attr for monochrome mode
#define GAMEAREA_COLOR_MONO_ATTR (INK_GREEN | PAPER_BLACK)


// custom state data size
#define CUSTOM_STATE_DATA_SIZE 8


// Number of enemies alive at game start (the active ones)
#define	GAME_NUM_TOTAL_ENEMIES	0


//////////////////////////////////////////
// CODESET DEFINITIONS
//////////////////////////////////////////

#define	NUM_CODESETS	0

// No codesets defined
// codeset function call macros for each function
#define CALL_CODESET_FUNCTION_MY_MENU()                       (my_menu())
#define CALL_CODESET_FUNCTION_MY_INTRO()                      (my_intro())
#define CALL_CODESET_FUNCTION_MY_GAME_END()                   (my_game_end())
#define CALL_CODESET_FUNCTION_MY_GAME_OVER()                  (my_game_over())
#define CALL_CODESET_FUNCTION_MY_USER_INIT()                  (my_user_init())
#define CALL_CODESET_FUNCTION_MY_USER_GAME_INIT()             (my_user_game_init())
#define CALL_CODESET_FUNCTION_MY_USER_GAME_LOOP()             (my_user_game_loop())
#define CALL_CODESET_FUNCTION_MY_CUSTOM()                     (my_custom())

//////////////////////////////////////////
// END OF CODESET DEFINITIONS
//////////////////////////////////////////

// extern declarations for binary data items
extern uint8_t my_blob[];
extern uint8_t my_packed[];

// game config
void my_game_end( void );
void my_game_over( void );
void my_intro( void );
void my_menu( void );
void my_user_game_init( void );
void my_user_game_loop( void );
void my_user_init( void );

// custom functions
void my_custom( void );

#define run_game_function_crumb_action()                 
#define run_game_function_game_end()                     CALL_CODESET_FUNCTION_MY_GAME_END()
#define run_game_function_game_over()                    CALL_CODESET_FUNCTION_MY_GAME_OVER()
#define run_game_function_intro()                        CALL_CODESET_FUNCTION_MY_INTRO()
#define run_game_function_menu()                         CALL_CODESET_FUNCTION_MY_MENU()
#define run_game_function_user_cells_loaded()            
#define run_game_function_user_game_init()               CALL_CODESET_FUNCTION_MY_USER_GAME_INIT()
#define run_game_function_user_game_loop()               CALL_CODESET_FUNCTION_MY_USER_GAME_LOOP()
#define run_game_function_user_init()                    CALL_CODESET_FUNCTION_MY_USER_INIT()

// Crumb actions functions table
extern void pill_eaten(  struct crumb_info_s *c );
// Interrupt configuration
#define RAGE1_CONFIG_INT128_IV_TABLE_ADDR                 0x8000
#define RAGE1_CONFIG_INT128_ISR_VECTOR_BYTE               0x81
#define RAGE1_CONFIG_INT128_ISR_ADDRESS                   0x8181
#define RAGE1_CONFIG_INT128_BASE_CODE_ADDRESS             0x8184

#endif // _GAME_DATA_H

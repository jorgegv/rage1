////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include "rage1/platform.h"

#include "rage1/screen.h"
#include "rage1/map.h"
#include "rage1/gfx.h"
#include "rage1/game_state.h"
#include "rage1/controller.h"
#include "rage1/input.h"
#include "rage1/audio.h"
#include "rage1/btile.h"
#include "rage1/flow.h"
#include "rage1/debug.h"
#include "rage1/memory.h"

#include "game_data.h"
#include "menu_controllers.h"

// External frame coordinates and dimensions
#define BORDER_TOP		0
#define BORDER_LEFT		0
#define BORDER_BOTTOM		22
#define BORDER_RIGHT		31
#define BORDER_WIDTH		( BORDER_RIGHT - BORDER_LEFT + 1 )
#define BORDER_HEIGHT		( BORDER_BOTTOM - BORDER_TOP + 1 )

gfx_rect_t border_area = { BORDER_TOP, BORDER_LEFT, BORDER_WIDTH, BORDER_HEIGHT };

// global text printing context
gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( border_area, DEFAULT_BG_ATTR );

void my_menu_screen(void) {

   uint8_t i;

   // clear screen
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_update();

   // draw external border
   for ( i=1; i<31; i++ ) {
      btile_draw( BORDER_TOP, i, 	BTILE_BORDERH, TT_DECORATION, &full_screen);
      btile_draw( BORDER_BOTTOM, i,	BTILE_BORDERH, TT_DECORATION, &full_screen );
   }
   for ( i=1; i<23; i++ ) {
      btile_draw( i, BORDER_LEFT,	BTILE_BORDERV, TT_DECORATION, &full_screen );
      btile_draw( i, BORDER_RIGHT,	BTILE_BORDERV, TT_DECORATION, &full_screen );
   }
   btile_draw( BORDER_TOP, BORDER_LEFT,		BTILE_BORDERTL, TT_DECORATION, &full_screen );
   btile_draw( BORDER_TOP, BORDER_RIGHT,	BTILE_BORDERTR, TT_DECORATION, &full_screen );
   btile_draw( BORDER_BOTTOM, BORDER_LEFT,	BTILE_BORDERBL, TT_DECORATION, &full_screen );
   btile_draw( BORDER_BOTTOM, BORDER_RIGHT,	BTILE_BORDERBR, TT_DECORATION, &full_screen );

   // draw menu
   gfx_print_string( &print_ctx, "\x13\x01" );		// bright 1
   gfx_print_string( &print_ctx, "\x10\x04" );		// green color
   gfx_print_string( &print_ctx, "\x16\x09\x07 Test Adventure" );
   gfx_print_string( &print_ctx, "\x10\x05" );		// cyan color
   gfx_print_string( &print_ctx, "\x16\x0e\x09 1: KEYBOARD" );
   gfx_print_string( &print_ctx, "\x16\x0f\x09 " MENU_OPTION_2_TEXT );
   gfx_print_string( &print_ctx, "\x16\x10\x09 " MENU_OPTION_3_TEXT );
   gfx_print_string( &print_ctx, "\x16\x11\x09 4: REDEFINE" );

   // draw full screen
   gfx_update();

   controller_reset_all();

   audio_music_select_song( TRACKER_SONG_GAME_SONG );
   audio_music_rewind();
   audio_music_start();

   // wait for selection
   gfx_print_string( &print_ctx, "\x16\x13\x06 Selection: " );
   while ( ! game_state.controller.type ) {
      // the menu's keys, as scancodes (rage1/input.h key names)
      switch ( input_capture_scancode() ) {
         case INPUT_KEY_1:
            game_state.controller.type = CTRL_TYPE_KEYBOARD;
            gfx_print_string( &print_ctx, "Keyboard" );
            break;
         case INPUT_KEY_2:
            game_state.controller.type = MENU_OPTION_2_TYPE;
            gfx_print_string( &print_ctx, MENU_OPTION_2_NAME );
            break;
         case INPUT_KEY_3:
            game_state.controller.type = MENU_OPTION_3_TYPE;
            gfx_print_string( &print_ctx, MENU_OPTION_3_NAME );
            break;
         case INPUT_KEY_4:
            // wait until no key pressed
            input_wait_nokey();

            gfx_print_string( &print_ctx,"\x16\x13\x06 Key UP:   " );
            gfx_update();
            game_state.controller.keys.up = input_capture_scancode();
            audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
            input_wait_nokey();
            input_pause( 500 );

            gfx_print_string( &print_ctx,"\x16\x13\x06 Key DOWN: " );
            gfx_update();
            game_state.controller.keys.down = input_capture_scancode();
            audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
            input_wait_nokey();
            input_pause( 500 );

            gfx_print_string( &print_ctx,"\x16\x13\x06 Key LEFT: " );
            gfx_update();
            game_state.controller.keys.left = input_capture_scancode();
            audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
            input_wait_nokey();
            input_pause( 500 );

            gfx_print_string( &print_ctx,"\x16\x13\x06 Key RIGHT:" );
            gfx_update();
            game_state.controller.keys.right = input_capture_scancode();
            audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
            input_wait_nokey();
            input_pause( 500 );

            gfx_print_string( &print_ctx,"\x16\x13\x06 Key FIRE: " );
            gfx_update();
            game_state.controller.keys.fire = input_capture_scancode();
            audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
            input_wait_nokey();
            input_pause( 500 );

            gfx_print_string( &print_ctx, "\x16\x13\x06 Selection: " );
            gfx_update();
            break;
      }
   }
   gfx_update();
   input_pause(100);
   audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
   input_pause(500);

   // stop playing and reset the song
   audio_music_stop();
   audio_music_select_song( TRACKER_SONG_GAME_SONG );
   audio_music_rewind();

   // clear screen and exit to main game loop
   gfx_clear_rect( &game_area, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// info box text printing context
gfx_print_ctx_t textbox_ctx = GFX_PRINT_CTX_INIT( border_area, DEFAULT_BG_ATTR | BRIGHT );

void draw_text_box( gfx_rect_t *box, char *msg ) {
   static uint8_t i;
   static gfx_rect_t interior;

   interior.row = box->row + 1;
   interior.col = box->col + 1;
   interior.width = box->width - 2;
   interior.height = box->height - 2;

   // draw external border
   i = box->col + box->width - 2;
   while ( i > box->col ) {
      btile_draw( box->row, i, BTILE_BORDERH, TT_DECORATION, &full_screen );
      btile_draw( box->row + box->height - 1, i, BTILE_BORDERH, TT_DECORATION, &full_screen );
      i--;
   }

   i = box->row + box->height - 2;
   while ( i > box->row ) {
      btile_draw( i, box->col, BTILE_BORDERV, TT_DECORATION, &full_screen );
      btile_draw( i, box->col + box->width - 1, BTILE_BORDERV, TT_DECORATION, &full_screen );
      i--;
   }

   btile_draw( box->row, box->col, BTILE_BORDERTL, TT_DECORATION, &full_screen );
   btile_draw( box->row, box->col + box->width - 1, BTILE_BORDERTR, TT_DECORATION, &full_screen );
   btile_draw( box->row + box->height - 1, box->col, BTILE_BORDERBL, TT_DECORATION, &full_screen );
   btile_draw( box->row + box->height - 1, box->col + box->width - 1, BTILE_BORDERBR, TT_DECORATION, &full_screen );

   // clear interior rectangle
   if ( ( interior.width > 0 ) && ( interior.height > 0 ) ) {
      gfx_clear_rect( &interior, DEFAULT_BG_ATTR | BRIGHT, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );

      // output text
      gfx_print_set_clip( &textbox_ctx, &interior );
      gfx_print_set_pos( &textbox_ctx, 0, 0 );
      gfx_print_string( &textbox_ctx, msg );
   }

   // update screen
   gfx_update();
}

gfx_rect_t b1 = { 12, 12,  6, 2 };
gfx_rect_t b2 = { 11,  9, 12, 3 };
gfx_rect_t b3 = {  9,  8, 16, 5 };

void my_intro_screen(void) {

   draw_text_box( &b1, "" );
   gfx_update();
   input_pause( 100 );

   draw_text_box( &b2, "" );
   gfx_update();
   input_pause( 100 );

   draw_text_box( &b3, "Get all items\r and kill all\r   enemies!" );
   gfx_update();

   input_wait_key();

   // clear screen and exit
   gfx_clear_rect( &game_area, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_update();
}

void my_game_end_screen(void) {
   draw_text_box( &b2, " You won!" );
   gfx_update();
   audio_sfx_beeper_play( SOUND_GAME_WON );

   input_wait_nokey();
   input_wait_key();

   // clear screen and exit
   gfx_clear_rect( &game_area, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_update();
}

void my_game_over_screen(void) {
   draw_text_box( &b2, "GAME OVER!" );
   gfx_update();
   audio_sfx_beeper_play( SOUND_GAME_OVER );

   input_wait_nokey();
   input_wait_key();

   // clear screen and exit
   gfx_clear_rect( &game_area, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   gfx_update();
}


// The menu, intro, game end and game over screens of Tidy Up!
//
// Text is printed with gfx_print_string() and these control codes:
// "\x16" row col: move to row, col (inside the context's rectangle)
// "\x10" n: ink colour n (0 black ... 7 white)

#include "features.h"

#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/game_state.h"
#include "rage1/controller.h"
#include "rage1/input.h"
#include "rage1/audio.h"

#include "game_data.h"

// prints on the whole screen
gfx_print_ctx_t print_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void clear_screen( void ) {
   gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// waits until no key is pressed, and then for a key
void wait_for_key( void ) {
   gfx_update();
   input_wait_nokey();
   input_wait_key();
}

// prints "GAMES PLAYED: n" (n from 1 to 255, counted by count_game)
void print_games_played( void ) {
   static char number[ 4 ];
   uint8_t n = game_state.custom_data[ 0 ];
   number[ 0 ] = '0' + n / 100;
   number[ 1 ] = '0' + ( n / 10 ) % 10;
   number[ 2 ] = '0' + n % 10;
   number[ 3 ] = 0;
   gfx_print_string( &print_ctx, "\x16\x0f\x08GAMES PLAYED: " );
   gfx_print_string( &print_ctx, number );
}

void my_menu_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x06\x16\x05\x0b" "TIDY UP!" );
   gfx_print_string( &print_ctx, "\x10\x07\x16\x09\x05" "A RAGE1 TUTORIAL GAME" );
   gfx_print_string( &print_ctx, "\x16\x0d\x07" "Q A O P: MOVE" );
   gfx_print_string( &print_ctx, "\x16\x0e\x07" "SPACE:   SHOOT" );
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO START" );
   wait_for_key();
   audio_sfx_play( SOUND_CONTROLLER_SELECTED );
   // play with the keyboard
   game_state.controller.type = CTRL_TYPE_KEYBOARD;
}

void my_intro_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x07\x16\x04\x02" "IT IS BEDTIME, BUT MARCOS'S" );
   gfx_print_string( &print_ctx, "\x16\x05\x02" "TOYS ARE ALL OVER THE HOUSE." );
   gfx_print_string( &print_ctx, "\x16\x07\x02" "FIND THE BALL, THE TRUCK AND" );
   gfx_print_string( &print_ctx, "\x16\x08\x02" "THE SHOVEL, AND LEAVE THEM" );
   gfx_print_string( &print_ctx, "\x16\x09\x02" "IN THEIR PLACES IN HIS ROOM." );
   gfx_print_string( &print_ctx, "\x16\x0b\x02" "BEWARE OF THE GHOSTS AND" );
   gfx_print_string( &print_ctx, "\x16\x0c\x02" "THE BEES!" );
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO PLAY" );
   wait_for_key();
   clear_screen();
}

void my_game_end_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x04\x16\x09\x06" "ALL THE TOYS ARE HOME!" );
   gfx_print_string( &print_ctx, "\x10\x07\x16\x0b\x08" "GOOD NIGHT, MARCOS" );
   print_games_played();
   gfx_update();
   audio_sfx_play( SOUND_GAME_WON );
   wait_for_key();
}

void my_game_over_screen( void ) {
   clear_screen();
   gfx_print_string( &print_ctx, "\x10\x02\x16\x09\x0b" "GAME OVER" );
   gfx_print_string( &print_ctx, "\x10\x07" );
   print_games_played();
   gfx_update();
   audio_sfx_play( SOUND_GAME_OVER );
   wait_for_key();
}

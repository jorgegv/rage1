// Custom functions called from the flow rules with CALL_CUSTOM_FUNCTION.
// Datagen declares them in game_data.h from the rules that call them: a
// check returns 1 (true) or 0 (false), an action returns nothing; both get
// the rule's PARAM.  They are in home memory (game_src/), as every function
// a rule calls must be.

#include "features.h"

#include "rage1/gfx.h"
#include "rage1/game_state.h"

#include "game_data.h"

// check: does Marcos carry at least <param> toys?
uint8_t toys_carried( uint8_t param ) {
   uint16_t items = game_state.inventory.owned_items;
   uint8_t n = 0;
   while ( items ) {
      n += items & 1;
      items >>= 1;
   }
   return ( n >= param );
}

// the message box: rows 22-23, columns 10-21, between the lives and the
// inventory
gfx_rect_t message_box = { 22, 10, 12, 2 };
gfx_print_ctx_t message_ctx = GFX_PRINT_CTX_INIT( message_box, DEFAULT_BG_ATTR );

// the two lines of each message, 12 characters at most (13 with the 0
// that ends a string)
char messages[][ 2 ][ 13 ] = {
   { "MUM: IT'S", "LATE! HURRY!" },
   { "ALL AT ONCE!", "EXTRA LIFE" },
};

// action: show message <param> (1 or 2) in the message box
void show_message( uint8_t param ) {
   gfx_clear_rect( &message_box, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
   // rows and columns count from the top left corner of the box
   gfx_print_set_pos( &message_ctx, 0, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 0 ] );
   gfx_print_set_pos( &message_ctx, 1, 0 );
   gfx_print_string( &message_ctx, messages[ param - 1 ][ 1 ] );
   gfx_update();
}

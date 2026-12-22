// count_game: counts the games played, in game_state.custom_data[ 0 ]
// (CUSTOM_STATE_DATA SIZE=1).  It runs at the start of each game
// (USER_GAME_INIT).  It is in CODESET 0: on 128K it runs from a memory
// bank, where it cannot call home functions nor draw; it reaches the
// game state through all_codeset_assets.  The game end and game over
// screens, in home memory, print the count.

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}

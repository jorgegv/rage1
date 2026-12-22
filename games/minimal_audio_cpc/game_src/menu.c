#include <rage1/controller.h>
#include <rage1/game_state.h>
#include <rage1/input.h>

// the game starts when a key is pressed and released (#502): tier C's SYNC
// sets the clock to zero while this waits, so where the enemy is at a given
// frame after the key does not depend on how long the load took
void my_menu_screen(void) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    input_wait_key();
    input_wait_nokey();
}

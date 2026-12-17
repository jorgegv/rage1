#include <rage1/controller.h>
#include <rage1/game_state.h>
#include <rage1/audio.h>

#include "game_data.h"

// when the menu screen exits, the controller must have been selected
// see controller.h for options
void my_menu_screen(void) {
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    // a SOUND event from game code: an AY effect on the CPC (#358)
    audio_sfx_beeper_play( SOUND_CONTROLLER_SELECTED );
}

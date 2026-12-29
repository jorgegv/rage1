////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// The menu: C goes to the next colour theme, 1 starts the game

#include "rage1/platform.h"
#include "rage1/controller.h"
#include "rage1/game_state.h"
#include "rage1/gfx.h"
#include "rage1/input.h"
#include "rage1/input_capture_scancode.h"
#include "rage1/screen.h"

#include "game_data.h"

#include "themes.h"

static gfx_print_ctx_t menu_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void my_menu_screen( void ) {
    uint16_t key;

    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
    // print control codes: 0x16, row, column
    gfx_print_string( &menu_ctx, "\x16\x08\x09" "COLOUR THEMES" );
    gfx_print_string( &menu_ctx, "\x16\x0b\x07" "1: Play" );
    do {
        // at each start of the menu too: the colours may have changed in the game
        set_theme();
        gfx_print_string( &menu_ctx, "\x16\x0c\x07" "C: Theme - " );
        gfx_print_string( &menu_ctx, theme_names[ theme ] );
        gfx_update();
        input_wait_nokey();
        key = input_capture_scancode();
        if ( key == INPUT_KEY_C && ++theme == num_themes )
            theme = 0;
    } while ( key != INPUT_KEY_1 );
    game_state.controller.type = CTRL_TYPE_KEYBOARD;
    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// cpc-banked-test: the banked test game of the CPC 6128 build, memory map S
// (#408, #378, #412; doc/MULTIPLATFORM-PLAN.md section 5.2).  The engine's
// main loop runs it; these are its game functions:
//   - my_menu_screen(), the MENU function: the title, and waits for 1;
//   - smoke_checks(), run once per game by a flow rule on Screen01
//     (game_data/flow/Screen01.gdata), which prints on the top row:
//       BANKS OK: banks 4-7 are four separate RAMs at the window, the base
//         RAM under it (the screen) keeps its own, and interrupts run while
//         a bank is paged in;
//       CODESET OK: the codeset function smoke_codeset_fn
//         (codeset_0/smoke_codeset.c) runs from its bank and calls a home
//         function, smoke_home_function(), which changes home data;
//     or KO for a failed one.
// The datasets 0 (Screen01) and 1 (Screen02) are covered by the game
// itself: both are in a bank, and the engine decompresses each one when
// the hero enters its screen.

#include <stdint.h>

#include "features.h"

#include "rage1/memory.h"
#include "rage1/codeset.h"
#include "rage1/game_state.h"
#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/input.h"
#include "rage1/interrupts.h"

#include "game_data.h"

// in the screen's unused tail (the last 48 bytes of its last 2K block)
#define WINDOW_PROBE	( ( volatile uint8_t * ) 0x7FFF )

// the top row, above the game area
gfx_rect_t smoke_area = { 0, 1, 30, 1 };
gfx_print_ctx_t smoke_ctx = GFX_PRINT_CTX_INIT( smoke_area, DEFAULT_BG_ATTR );

gfx_print_ctx_t menu_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

void my_menu_screen( void ) {
    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
    gfx_print_string( &menu_ctx, "\x16\x08\x02" "CPC6128 BANKED TEST (MAP S)" );
    gfx_print_string( &menu_ctx, "\x16\x0c\x0c" "1: START" );
    gfx_update();

    while ( input_capture_scancode() != INPUT_KEY_1 )
        ;
    input_wait_nokey();

    gfx_clear_rect( &full_screen, DEFAULT_BG_ATTR, ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
}

// the home function the codeset calls, and the home data it changes
static uint8_t smoke_home_value;
static void smoke_home_function( void ) {
    smoke_home_value = 0x42;
}

static uint8_t smoke_banks_ok( void ) {
    static const uint8_t banks[ 4 ] = { 4, 5, 6, 7 };
    uint8_t saved[ 4 ];
    uint8_t saved_base, i, ok;
    uint16_t t0;

    // a marker in each bank at the window; the base RAM under it keeps its
    // own; the interrupt handler runs while bank 7 is paged in
    saved_base = *WINDOW_PROBE;
    *WINDOW_PROBE = 0x5A;
    for ( i = 0; i < 4; i++ ) {
        memory_switch_bank( banks[ i ] );
        saved[ i ] = *WINDOW_PROBE;
        *WINDOW_PROBE = 0x40 + banks[ i ];
    }
    t0 = ( uint16_t ) current_time.ticks;
    while ( ( uint16_t ) ( ( uint16_t ) current_time.ticks - t0 ) < 3 )
        ;
    memory_switch_bank( 0 );
    ok = ( *WINDOW_PROBE == 0x5A );
    for ( i = 0; i < 4; i++ ) {
        memory_switch_bank( banks[ i ] );
        ok = ok && ( *WINDOW_PROBE == 0x40 + banks[ i ] );
        *WINDOW_PROBE = saved[ i ];
    }
    memory_switch_bank( 0 );
    *WINDOW_PROBE = saved_base;
    return ok && ( memory_current_memory_bank == 0 );
}

static uint8_t smoke_codeset_ok( void ) {
    // the codeset cannot name a home function (it is linked on its own,
    // doc/CODESET-DESIGN.md): its address goes in game_state.beeper_fx,
    // unused on the CPC
    game_state.beeper_fx = ( void * ) ( uint16_t ) smoke_home_function;
    smoke_home_value = 0;
    CALL_CODESET_FUNCTION_SMOKE_CODESET_FN();
    return ( smoke_home_value == 0x42 ) && ( memory_current_memory_bank == 0 );
}

void smoke_checks( uint8_t param ) {
    ( void ) param;
    gfx_print_set_pos( &smoke_ctx, 0, 0 );
    gfx_print_string( &smoke_ctx, smoke_banks_ok() ? "BANKS OK " : "BANKS KO " );
    gfx_print_string( &smoke_ctx, smoke_codeset_ok() ? "CODESET OK" : "CODESET KO" );
}

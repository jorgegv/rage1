// cpc-banked-test: the banked test game of the CPC 6128 build, memory map S
// (#408, #378, #412; doc/obsolete/MULTIPLATFORM-PLAN.md section 5.2).  The engine's
// main loop runs it; these are its game functions:
//   - my_menu_screen(), the MENU function: the title, and waits for 1;
//   - smoke_checks(), run once per game by a flow rule on Screen01
//     (game_data/flow/Screen01.gdata), which prints on the top row:
//       BANKS OK: banks 4-7 are four separate RAMs at the window, the base
//         RAM under it (the screen) keeps its own, and interrupts run while
//         a bank is paged in;
//       CS OK: the codeset function smoke_codeset_fn
//         (codeset_0/smoke_codeset.c) runs from its bank and calls a home
//         function, smoke_home_function(), which changes home data;
//       NEST OK: smoke_nested_fn (codeset_1/smoke_nested.c) runs from its
//         bank and calls smoke_nested_home(), which calls the bank-4 engine
//         function animation_reset_state() through its trampoline: bank 4
//         is paged in over the codeset's bank, and the codeset's bank back
//         (#418);
//       ISR OK: smoke_isr_fn (codeset_2/smoke_isr.c), the USER_GAME_INIT
//         function, ran from its bank when the game started (called by the
//         engine) and runs again here, called from this flow rule; it waits
//         3 frames with its bank paged in, while the interrupt's music tick
//         pages bank 4 in and out (#418);
//     or KO for a failed one.  Each codeset function records the bank paged
//     in after its calls: its own, codeset_valid_banks[n] (5, 6, 7).
// The datasets 0 (Screen01) and 1 (Screen02) are covered by the game
// itself: both are in a bank, and the engine decompresses each one when
// the hero enters its screen.

#include <stdint.h>

#include "features.h"

// the ISR check needs the interrupt's music tick, which pages bank 4 in:
// without music it would print ISR OK and prove nothing (#427)
#ifndef BUILD_FEATURE_AUDIO_MUSIC
#error "cpc-banked-test: the ISR check needs music (TRACKER in Game.gdata)"
#endif

// before rage1/memory.h: its animation_reset_state() is a trampoline macro
#include "rage1/animation.h"
#include "rage1/memory.h"
#include "rage1/codeset.h"
#include "rage1/game_state.h"
#include "rage1/gfx.h"
#include "rage1/screen.h"
#include "rage1/input.h"
#include "rage1/interrupts.h"

#include "game_data.h"

#include "smoke_hooks.h"

// in the screen's unused tail (the last 48 bytes of its last 2K block)
#define WINDOW_PROBE	( ( volatile uint8_t * ) 0x7FFF )

// the top row, above the game area
gfx_rect_t smoke_area = { 0, 1, 30, 1 };
gfx_print_ctx_t smoke_ctx = GFX_PRINT_CTX_INIT( smoke_area, DEFAULT_BG_ATTR );

gfx_print_ctx_t menu_ctx = GFX_PRINT_CTX_INIT( full_screen, DEFAULT_BG_ATTR );

// the bank of each codeset (codeset_valid_banks of etc/rage1-config.yml)
static const uint8_t smoke_codeset_banks[] = CODESET_VALID_BANKS;

// the home functions and data the codeset functions reach (smoke_hooks.h)
static void smoke_home_function( void );
static void smoke_nested_home( void );
struct smoke_hooks_s smoke_hooks;

void my_menu_screen( void ) {
    // before the game starts: the engine calls smoke_isr_fn (codeset 2),
    // the USER_GAME_INIT function, at the start of the game.  A codeset
    // cannot name home data: it finds smoke_hooks through
    // game_state.beeper_fx, unused on the CPC
    smoke_hooks.home_fn = smoke_home_function;
    smoke_hooks.nested_fn = smoke_nested_home;
    smoke_hooks.ticks = &current_time.ticks_bytes.b0;
    smoke_hooks.bank = &memory_current_memory_bank;
    smoke_hooks.bank_seen[ 0 ] = smoke_hooks.bank_seen[ 1 ] = smoke_hooks.bank_seen[ 2 ] = 0;
    smoke_hooks.isr_calls = 0;
    game_state.beeper_fx = &smoke_hooks;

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
    smoke_home_value = 0;
    CALL_CODESET_FUNCTION_SMOKE_CODESET_FN();
    return ( smoke_home_value == 0x42 ) &&
        ( smoke_hooks.bank_seen[ 0 ] == smoke_codeset_banks[ 0 ] ) &&
        ( memory_current_memory_bank == 0 );
}

// called by smoke_nested_fn (codeset 1) with its bank paged in: the
// trampoline of animation_reset_state() (rage1/memory.h) pages bank 4 in,
// and the codeset's bank back
static struct animation_data_s smoke_anim;
static uint8_t smoke_nested_bank;
static void smoke_nested_home( void ) {
    smoke_anim.delay_data.frame_delay = 7;
    smoke_anim.sequence_data.initial_sequence = 2;
    smoke_anim.current.sequence = 0x55;
    smoke_anim.current.sequence_counter = 0x55;
    smoke_anim.current.frame_delay_counter = 0x55;
    smoke_anim.current.sequence_delay_counter = 0x55;
    animation_reset_state( &smoke_anim );
    smoke_nested_bank = memory_current_memory_bank;
}

static uint8_t smoke_nested_ok( void ) {
    smoke_nested_bank = 0;
    CALL_CODESET_FUNCTION_SMOKE_NESTED_FN();
    return ( smoke_anim.current.sequence == 2 ) &&
        ( smoke_anim.current.sequence_counter == 0 ) &&
        ( smoke_anim.current.frame_delay_counter == 7 ) &&
        ( smoke_anim.current.sequence_delay_counter == 0 ) &&
        ( smoke_nested_bank == smoke_codeset_banks[ 1 ] ) &&
        ( smoke_hooks.bank_seen[ 1 ] == smoke_codeset_banks[ 1 ] ) &&
        ( memory_current_memory_bank == 0 );
}

static uint8_t smoke_isr_ok( void ) {
    // the first call was the engine's, when the game started
    uint8_t first_ok = ( smoke_hooks.isr_calls == 1 ) &&
        ( smoke_hooks.bank_seen[ 2 ] == smoke_codeset_banks[ 2 ] );
    smoke_hooks.bank_seen[ 2 ] = 0;
    CALL_CODESET_FUNCTION_SMOKE_ISR_FN();
    return first_ok && periodic_tasks_enabled &&
        ( smoke_hooks.isr_calls == 2 ) &&
        ( smoke_hooks.bank_seen[ 2 ] == smoke_codeset_banks[ 2 ] ) &&
        ( memory_current_memory_bank == 0 );
}

void smoke_checks( uint8_t param ) {
    ( void ) param;
    gfx_print_set_pos( &smoke_ctx, 0, 0 );
    gfx_print_string( &smoke_ctx, smoke_banks_ok() ? "BANKS OK " : "BANKS KO " );
    gfx_print_string( &smoke_ctx, smoke_codeset_ok() ? "CS OK " : "CS KO " );
    gfx_print_string( &smoke_ctx, smoke_nested_ok() ? "NEST OK " : "NEST KO " );
    gfx_print_string( &smoke_ctx, smoke_isr_ok() ? "ISR OK" : "ISR KO" );
}

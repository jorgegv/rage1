// cpc-banked-test: the banked smoke test of the CPC 6128 build, memory map S
// (#408, #378; doc/MULTIPLATFORM-PLAN.md section 5.2).
//
// Its own main(), run by crt0-cpc-banked.asm after the boot stage
// (engine/loader-cpc-banked/boot.asm) has loaded the bank files, switched
// the firmware off, moved the program to 0x8000 and put the screen at
// 0x4000.  It checks, with the engine's own banking code, and prints one
// line per check with PASS or FAIL, then FAILS=<count>:
//   1 the boot stage ran: `ei; ret` at the IM 1 vector 0x0038
//   2 RAGE1's IM 1 handler (init_interrupts()) ticks at 50 Hz: 50 ticks
//     in 50 frames
//   3 banks 4-7 are four separate RAMs at the window, the base RAM under
//     the window is untouched, and interrupts run while a bank is paged in
//   4 dataset 0, then dataset 1, decompressed from their bank into the
//     dataset buffer (each one's screen)
//   5 the codeset function, run from its bank, calls a home function and
//     changes home data (game_state.user_flags = 0x40 + 2)
// The text is drawn with the firmware's font, copied from the lower ROM:
// no JSP (it cannot draw on the 0x4000 screen until jorgegv/jsp#31).

#include <stdint.h>

#include "features.h"

#include "rage1/memory.h"
#include "rage1/dataset.h"
#include "rage1/codeset.h"
#include "rage1/interrupts.h"
#include "rage1/game_state.h"
#include "rage1/map.h"

#include "game_data.h"

// the engine's game_state.c is not linked: dataset.c and codeset.c use this
struct game_state_s game_state;

#define SCREEN		( ( uint8_t * ) 0x4000 )
#define WINDOW_PROBE	( ( volatile uint8_t * ) 0x7FFF )	// in the screen's unused tail

static uint8_t font[ 96 * 8 ];		// chars 32-127
static uint8_t row, col, fails;

// the home function the codeset calls, and the home data it reads
static uint8_t home_value = 0x40;
static uint8_t home_function( void ) {
    return home_value;
}

// palette (pens 0-3: black, bright red, bright green, bright white; pens
// 4-15 and border black: the firmware's flashing pens 14-15 would otherwise
// keep whatever ink they had when the boot stage turned the firmware off,
// and the tier C screen state compares all 16) and the firmware font, copied from the lower ROM (0x3800) with the
// ROM paged in for the copy only; called with interrupts off
static void hw_setup( void ) __naked {
    __asm
    ld      hl, hw_palette
    ld      e, 0
hw_pal:
    ld      bc, 0x7F00
    out     (c), e
    ld      a, (hl)
    out     (c), a
    inc     hl
    inc     e
    ld      a, e
    cp      16
    jr      nz, hw_pal
    ld      bc, 0x7F10              ; border
    out     (c), c
    ld      a, 0x54
    out     (c), a
    ld      bc, 0x7F89              ; mode 1, lower ROM on, upper ROM off
    out     (c), c
    ld      hl, 0x3800 + 32 * 8
    ld      de, _font
    ld      bc, 96 * 8
    ldir
    ld      bc, 0x7F8D              ; mode 1, both ROMs off
    out     (c), c
    ret
hw_palette:
    defb    0x54, 0x4C, 0x52, 0x4B, 0x54, 0x54, 0x54, 0x54
    defb    0x54, 0x54, 0x54, 0x54, 0x54, 0x54, 0x54, 0x54
    __endasm;
}

// wait for the start of the next VSYNC (PPI port B bit 0)
static void wait_vsync( void ) __naked {
    __asm
    ld      b, 0xF5
wv_high:
    in      a, (c)
    rra
    jr      c, wv_high
wv_low:
    in      a, (c)
    rra
    jr      nc, wv_low
    ret
    __endasm;
}

// mode 1: 2 bytes per 8-pixel glyph row, lines 0x800 apart
static void put_char( char ch, uint8_t pen ) {
    uint8_t *s = SCREEN + row * 80 + col * 2;
    uint8_t *f = &font[ ( ch - 32 ) * 8 ];
    uint8_t i, hi, lo;
    for ( i = 0; i < 8; i++ ) {
        hi = *f >> 4;
        lo = *f++ & 0x0F;
        s[ 0 ] = ( pen & 1 ? hi << 4 : 0 ) | ( pen & 2 ? hi : 0 );
        s[ 1 ] = ( pen & 1 ? lo << 4 : 0 ) | ( pen & 2 ? lo : 0 );
        s += 0x800;
    }
    col++;
}

static void put_string( const char *t, uint8_t pen ) {
    while ( *t )
        put_char( *t++, pen );
}

static void check( const char *what, uint8_t ok ) {
    col = 0;
    put_string( what, 3 );
    col = 34;
    if ( ok ) {
        put_string( "PASS", 2 );
    } else {
        put_string( "FAIL", 1 );
        fails++;
    }
    row++;
}

static uint16_t ticks_now( void ) {
    return ( uint16_t ) current_time.ticks;
}

void main( void ) {
    static const uint8_t banks[ 4 ] = { 4, 5, 6, 7 };
    uint8_t saved[ 4 ];
    uint8_t i, ok, vector_ok;
    uint16_t t0, d;

    // 1: the boot stage put `ei; ret` at 0x0038; read it before
    // init_interrupts() replaces it
    vector_ok = ( *( uint8_t * ) 0x0038 == 0xFB ) && ( *( uint8_t * ) 0x0039 == 0xC9 );

    hw_setup();
    row = 0;
    col = 0;
    put_string( "RAGE1 CPC6128 BANKED SMOKE TEST (MAP S)", 3 );
    row = 2;
    check( "1 BOOT STAGE: EI/RET AT 0038", vector_ok );

    // 2: 50 ticks in 50 frames
    init_interrupts();
    wait_vsync();
    t0 = ticks_now();
    for ( i = 0; i < 50; i++ )
        wait_vsync();
    d = ticks_now() - t0;
    check( "2 RAGE1 IM1 HANDLER: 50 HZ", d >= 49 && d <= 51 );

    // 3: a marker in each bank at the window; the base RAM under it keeps
    // its own; the handler runs while bank 7 is paged in
    *WINDOW_PROBE = 0x5A;
    for ( i = 0; i < 4; i++ ) {
        memory_switch_bank( banks[ i ] );
        saved[ i ] = *WINDOW_PROBE;
        *WINDOW_PROBE = 0x40 + banks[ i ];
    }
    t0 = ticks_now();
    while ( ( uint16_t ) ( ticks_now() - t0 ) < 3 )
        ;
    memory_switch_bank( 0 );
    ok = ( *WINDOW_PROBE == 0x5A );
    for ( i = 0; i < 4; i++ ) {
        memory_switch_bank( banks[ i ] );
        ok = ok && ( *WINDOW_PROBE == 0x40 + banks[ i ] );
        *WINDOW_PROBE = saved[ i ];
    }
    memory_switch_bank( 0 );
    *WINDOW_PROBE = 0;
    ok = ok && ( memory_current_memory_bank == 0 );
    check( "3 BANKS 4-7, INTS WHILE PAGED", ok );

    // 4: dataset 0 (Screen01) by init_datasets(), then dataset 1 (Screen02)
    init_datasets();
    ok = ( banked_assets->num_screens == 1 ) && ( banked_assets->all_screens[ 0 ].global_screen_num == 0 );
    dataset_activate( 1 );
    ok = ok && ( banked_assets->num_screens == 1 ) && ( banked_assets->all_screens[ 0 ].global_screen_num == 1 )
        && ( banked_assets->all_screens[ 0 ].hero_data.startup_x == 40 );
    check( "4 DATASETS 0, 1 FROM THEIR BANK", ok );

    // 5: the codeset calls home_function() and sets game_state.user_flags
    init_codesets();
    game_state.beeper_fx = ( void * ) ( uint16_t ) home_function;
    game_state.user_flags = 0;
    codeset_call_function( CODESET_FUNCTION_SMOKE_CODESET_FN );
    check( "5 CODESET CALLS HOME CODE", game_state.user_flags == 0x42 && memory_current_memory_bank == 0 );

    row++;
    col = 0;
    put_string( "FAILS=", 3 );
    put_char( '0' + fails / 10, 3 );
    put_char( '0' + fails % 10, 3 );

    for ( ;; )
        __asm__( "halt" );
}

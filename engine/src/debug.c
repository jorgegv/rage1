////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

// G7: ZX arch include routed through the platform shim (byte-identical on ZX,
// compiles under +cpc — see rage1/platform.h).
#include "rage1/platform.h"

#include "rage1/input.h"
#include "rage1/debug.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_SCREEN_AREA_DEBUG_AREA

uint8_t initialized = 0;

uint16_t debug_flags = 0;

gfx_print_ctx_t debug_ctx = GFX_PRINT_CTX_INIT(debug_area, GFX_ATTR(GFX_WHITE, GFX_BLACK, 0, 0));

void debug_out( char *txt ) {
    if ( ! initialized ) {
        gfx_print_set_pos( &debug_ctx, 0, 0 );
        initialized++;
    }
    if ( *txt == '\n' ) {
        gfx_clear_rect( &debug_area, GFX_ATTR(GFX_WHITE, GFX_BLACK, 0, 0), ' ', GFX_CLEAR_TILE | GFX_CLEAR_COLOUR );
        gfx_print_set_pos( &debug_ctx, 0, 0 );
        txt++;
    }
    gfx_print_string( &debug_ctx, txt );
}

const uint8_t *digits="0123456789abcdef";

uint8_t ito_buffer[7];
char *itohex( uint16_t i ) {
    uint8_t c = 4;
    while ( c-- > 0 ) {
        ito_buffer[c] = digits[ i & 0x0f ];
        i >>= 4;
    }
//    ito_buffer[4]='h';
//    ito_buffer[5]='\0';
    ito_buffer[4]='\0';
    return &ito_buffer[0];
}

char *i8toa( uint8_t i ) {
    ito_buffer[0] = '0' + i / 100;
    ito_buffer[1] = '0' + ( i % 100 ) / 10;
    ito_buffer[2] = '0' + i % 10;
    ito_buffer[3] = '\0';
    return &ito_buffer[0];
}

void debug_waitkey(void) {
    input_wait_key();
    input_wait_nokey();
}

void debug_pause( uint16_t delay ) __z88dk_fastcall {
    while ( delay-- );
}

// the panic code: at $FFFF on ZX; on CPC $FFFF is screen RAM, so in
// debug_panic_code (#345), whose address is in the link map
#if defined( BUILD_FEATURE_PLATFORM_CPC464 ) || defined( BUILD_FEATURE_PLATFORM_CPC_FLAT ) || \
    defined( BUILD_FEATURE_PLATFORM_CPC6128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
uint8_t debug_panic_code;
#define DEBUG_PANIC_CODE_ADDRESS	(&debug_panic_code)
#else
#define DEBUG_PANIC_CODE_ADDRESS	((uint8_t *)0xffff)
#endif
void debug_panic( uint8_t code ) {
    *DEBUG_PANIC_CODE_ADDRESS = code;
    while (1) {
        gfx_set_border( GFX_BLACK );
        debug_pause( 81 );
        gfx_set_border( GFX_YELLOW );
        debug_pause( 70 );
        gfx_set_border( GFX_BLACK );
        debug_pause( 69 );
    }
}

#endif // BUILD_FEATURE_SCREEN_AREA_DEBUG_AREA

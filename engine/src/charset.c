////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// charset.c

// G7: ZX arch include routed through the platform shim (byte-identical on ZX,
// compiles under +cpc — see rage1/platform.h).
#include "rage1/platform.h"

#include "rage1/gfx.h"
#include "rage1/charset.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_CUSTOM_CHARSET

// pointer to custom character set: generated in game_data.c
// extern uint8_t custom_charset[];

// custom character set initialization function
void init_custom_charset( void ) {
    uint16_t offset = 0;
    uint16_t i = CUSTOM_CHARSET_MIN_CHAR;	// 16-bit: with uint8_t, i <= 255 never ends
    while( i <= CUSTOM_CHARSET_MAX_CHAR ) {
        gfx_tile_register( i, &custom_charset[ offset ] );
#if defined( CPC_MODE1 ) || defined( CPC_MODE1_IMASK )
        offset += 16;	// CPC mode 1: 16-byte glyphs, 2 bpp (#353)
#elif defined( CPC_MODE0 ) || defined( CPC_MODE0_IMASK )
        offset += 32;	// CPC mode 0: 32-byte glyphs, 4 bpp (#431)
#else
        offset += 8;
#endif
        i++;
    }
}

#endif	// BUILD_FEATURE_CUSTOM_CHARSET


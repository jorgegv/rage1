////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "loading" (doc/testing/TEST-PLAN.md 6.16): the guest part.
// The SUB and loading screen cases are checked by the scripts and
// postcheck.pl; the guest only ends the program (rt_done) in its
// USER_GAME_INIT hook, after U-loading-04 in variant bindata.
//
// U-loading-04: the BINARY_DATA items of variants/bindata/game_config.extra
// are slices of bindata.dat, whose byte i is BD_BYTE(i) (the formula
// mkdata.pl writes the file with). For each item the expected bytes are the
// slice the directive names (doc/DATAGEN.md: the whole file without
// OFFSET/SIZE); a COMPRESS=1 item is ZX0 data, so it is decompressed with
// z88dk's dzx0_standard() and the result must be the slice and nothing
// more (four guard bytes after it untouched). An uncompressed item must
// hold exactly its slice: items of one directive list are defined one
// after the other (datagen writes them in order into one source file), so
// an item ends where the next one starts. On 128K the CODESET=0 items are
// in codeset 0's bank at 0xC000: codeset code (ld_cs_addrs) writes their
// addresses into game_state.custom_data, and this code reads them with the
// codeset's bank paged in (it is home code below 0xC000, B-22). On 48K
// CODESET is ignored (DATAGEN.md) and they are ordinary home data.

#include <stdint.h>
#include <string.h>
#include <compress/zx0.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/memory.h"
#include "rage1/codeset.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

#ifdef TEST_VARIANT_bindata

// byte i of bindata.dat
#define BD_BYTE(i)	( ( uint8_t ) ( ( ( ( i ) >> 2 ) * 13 + 7 ) & 0xFF ) )

#define GUARD_BYTE	0xEE
static uint8_t buf[ 256 + 4 ];

// p[0..n-1] is the slice of n bytes at offset off of bindata.dat
static uint8_t slice_eq( const uint8_t *p, uint16_t off, uint16_t n ) {
    uint16_t i;
    for ( i = 0; i < n; i++ )
        if ( p[ i ] != BD_BYTE( off + i ) )
            return 0;
    return 1;
}

// ZX0 data at src decompresses to exactly that slice
static uint8_t zx0_eq( const uint8_t *src, uint16_t off, uint16_t n ) {
    memset( buf, GUARD_BYTE, sizeof( buf ) );
    dzx0_standard( ( void * ) src, buf );
    return slice_eq( buf, off, n ) &&
        ( buf[ n ] == GUARD_BYTE ) && ( buf[ n + 1 ] == GUARD_BYTE ) &&
        ( buf[ n + 2 ] == GUARD_BYTE ) && ( buf[ n + 3 ] == GUARD_BYTE );
}

#ifdef BUILD_FEATURE_ZX_TARGET_48
// 48K: CODESET is ignored, and game_src/codeset_0/ is not compiled (D-32)
void ld_cs_addrs( void ) {
    uint16_t *p = ( uint16_t * ) game_state.custom_data;
    p[ 0 ] = ( uint16_t ) bd_cs;
    p[ 1 ] = ( uint16_t ) bd_cs_zx0;
}
#else
// not declared by game_data.h: TYPE=CUSTOM, in codeset 0
void ld_cs_addrs( void );
#endif

static void ld_bindata_case( void ) {
    uint16_t cs, cs_zx0;
#ifdef BUILD_FEATURE_ZX_TARGET_128
    uint8_t prev_bank;
#endif

    rt_case_begin( "U-loading-04" );

    // home items
    rt_check( slice_eq( bd_whole, 0, 256 ), 1 );
    rt_check_eq16( ( uint16_t ) bd_slice - ( uint16_t ) bd_whole, 256, 2 );
    rt_check( slice_eq( bd_slice, 37, 50 ), 3 );
    rt_check_eq16( ( uint16_t ) bd_zx0 - ( uint16_t ) bd_slice, 50, 4 );
    rt_check( zx0_eq( bd_zx0, 100, 64 ), 5 );
    rt_check( zx0_eq( bd_zx0_whole, 0, 256 ), 6 );

    // CODESET=0 items
    CALL_CODESET_FUNCTION_LD_CS_ADDRS();
    cs = ( ( uint16_t * ) game_state.custom_data )[ 0 ];
    cs_zx0 = ( ( uint16_t * ) game_state.custom_data )[ 1 ];
    rt_check_eq16( cs_zx0 - cs, 40, 7 );
#ifdef BUILD_FEATURE_ZX_TARGET_128
    rt_check( cs >= 0xC000, 8 );
    prev_bank = memory_switch_bank( all_codeset_functions[ CODESET_FUNCTION_LD_CS_ADDRS ].bank_num );
#endif
    rt_check( slice_eq( ( uint8_t * ) cs, 11, 40 ), 9 );
    rt_check( zx0_eq( ( uint8_t * ) cs_zx0, 150, 48 ), 10 );
#ifdef BUILD_FEATURE_ZX_TARGET_128
    memory_switch_bank( prev_bank );
#endif

    rt_case_end();
}

#endif // TEST_VARIANT_bindata

void ld_user_game_init( void ) {
#ifdef TEST_VARIANT_bindata
    ld_bindata_case();
#endif
    rt_done();
}

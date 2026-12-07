////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// In-guest test library: case accounting and magic port output (see rt.h)

#include <stdint.h>
#include <z80.h>

#include "rt.h"

static const char *rt_case_id;
static uint8_t rt_fails;
static uint8_t rt_fail_check;
static uint16_t rt_fail_got;
static uint16_t rt_fail_want;

// one character to the magic port
static void rt_putc( char c ) {
    z80_outp( RT_MAGIC_PORT, c );
}

static void rt_puts( const char *s ) {
    while ( *s )
        rt_putc( *s++ );
}

static void rt_putu16( uint16_t n ) {
    char buf[ 6 ];
    uint8_t i = sizeof( buf ) - 1;
    buf[ i ] = '\0';
    do {
        buf[ --i ] = '0' + ( n % 10 );
        n /= 10;
    } while ( n );
    rt_puts( &buf[ i ] );
}

void rt_case_begin( const char *case_id ) {
    rt_case_id = case_id;
    rt_fails = 0;
}

void rt_check_eq16( uint16_t got, uint16_t want, uint8_t check_no ) {
    if ( got == want )
        return;
    if ( ! rt_fails ) {
        rt_fail_check = check_no;
        rt_fail_got = got;
        rt_fail_want = want;
    }
    if ( rt_fails < 255 )
        rt_fails++;
}

void rt_check( uint8_t cond, uint8_t check_no ) {
    rt_check_eq16( cond ? 1 : 0, 1, check_no );
}

// " check=<n> got=<x> want=<y> fails=<k>" of the first failed check
static void rt_put_fail( void ) {
    rt_puts( " check=" );
    rt_putu16( rt_fail_check );
    rt_puts( " got=" );
    rt_putu16( rt_fail_got );
    rt_puts( " want=" );
    rt_putu16( rt_fail_want );
    rt_puts( " fails=" );
    rt_putu16( rt_fails );
}

void rt_case_end( void ) {
    rt_puts( "CASE " );
    if ( ! rt_case_id ) {
        // no rt_case_begin(): an ID no test.conf lists, so the runner fails
        rt_puts( "NO_CASE_BEGIN FAIL\n" );
        return;
    }
    rt_puts( rt_case_id );
    rt_case_id = 0;
    if ( ! rt_fails ) {
        rt_puts( " PASS\n" );
        return;
    }
    rt_puts( " FAIL" );
    rt_put_fail();
    rt_putc( '\n' );
}

void rt_case_skip( const char *reason ) {
    rt_puts( "CASE " );
    if ( ! rt_case_id ) {
        rt_puts( "NO_CASE_BEGIN FAIL\n" );
        return;
    }
    rt_puts( rt_case_id );
    rt_case_id = 0;
    rt_puts( " SKIP " );
    rt_puts( reason );
    if ( rt_fails )
        rt_put_fail();
    rt_putc( '\n' );
}

void rt_event( uint8_t code, uint8_t arg ) {
    rt_puts( "EV " );
    rt_putu16( code );
    rt_putc( ' ' );
    rt_putu16( arg );
    rt_putc( '\n' );
}

void rt_mark( uint8_t n ) __z88dk_fastcall {
    (void) n;
}

void rt_done( void ) {
}

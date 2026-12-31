////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _DEBUG_H
#define _DEBUG_H

#include <stdint.h>

#include "rage1/gfx.h"
#include "rage1/input.h"

#ifdef BUILD_FEATURE_SCREEN_AREA_DEBUG_AREA
void debug_out( char * );
#else
  #define debug_out(a) __DEBUG_AREA_should_be_defined_when_using_debug_out__()
#endif
void debug_waitkey( void );
#define debug_flush() gfx_update()

// debug panic will store the given panic code at fixed address $FFFF
// (on CPC, in the variable debug_panic_code: debug.c) and then will halt
// the machine flashing the border. You will
// then be able to launch the debugger and examine memory to get the
// panic cause. Panic codes must be defined below.
void debug_panic( uint8_t code );

char *itohex( uint16_t );
char *i8toa( uint8_t i );

extern uint16_t debug_flags;
#define GET_DEBUG_FLAG(f)	( debug_flags & (f) )
#define SET_DEBUG_FLAG(f)	( debug_flags |= (f) )
#define RESET_DEBUG_FLAG(f)	( debug_flags &= ~(f) )

#ifdef RAGE1_DEBUG
    #define DEBUG_ASSERT(a,b)	do { if ( !(a) ) debug_panic((b)); } while (0)
#else
    #define DEBUG_ASSERT(a,b)
#endif

// DEBUG_PANIC codes
#define PANIC_GENERIC		0x40
#define PANIC_SPRITE_IS_NULL	0x41

#endif // _DEBUG_H

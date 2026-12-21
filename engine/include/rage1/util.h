////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _UTIL_H
#define _UTIL_H

#include <stdint.h>

#include "features.h"

#include "rage1/types.h"

// ZX: a shift, not a call (#449), with the same conversions as
// pixel_to_cell_coord(): to pos_int_t first (so x - 1 at x = 0 wraps as
// before), then to uint8_t.  CPC (16-bit coordinates): still the call, an
// inline 16-bit shift is ~10 bytes more a use
#ifdef RAGE1_FEATURE_WIDE_POSITION_COORDS
#define PIXEL_TO_CELL_COORD(a)		( pixel_to_cell_coord( (a) ) )
#else
#define PIXEL_TO_CELL_COORD(a)		( (uint8_t) ( (pos_int_t) (a) >> 3 ) )
#endif
#define CELL_TO_PIXEL_COORD(a)		( cell_to_pixel_coord( (a) ) )

// On CPC the horizontal pixel range is 0..319 (0..639 in mode 2, #430), so
// the pixel<->cell helpers must accept/return a 16-bit pixel coordinate (the
// cell index stays <= 39, <= 79 in mode 2, so it fits in 8 bits, but
// cell_to_pixel can return up to 312, 632 in mode 2).  ZX keeps the
// uint8_t pixel coordinate; its cell_to_pixel returns int16_t because cell 32
// (right of a GAME_AREA with RIGHT=31) is pixel 256.
#ifdef RAGE1_FEATURE_WIDE_POSITION_COORDS
extern uint8_t   pixel_to_cell_coord( pos_int_t a ) __z88dk_fastcall;
extern pos_int_t cell_to_pixel_coord( uint8_t a ) __z88dk_fastcall;
#else
extern uint8_t pixel_to_cell_coord( uint8_t a ) __z88dk_fastcall;
extern int16_t cell_to_pixel_coord( uint8_t a ) __z88dk_fastcall;
#endif

#endif //_UTIL_H

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#ifndef _RAGE1_INPUT_CAPTURE_SCANCODE_H
#define _RAGE1_INPUT_CAPTURE_SCANCODE_H

// ZX body of input_capture_scancode() (declared in rage1/input.h): blocking
// raw keyboard scan for key-redefine flows. It spins over all 8
// keyboard-matrix rows until exactly one key is pressed, then returns the
// krepress scancode in HL.
//
// It is not in the engine objects (they are all linked into every game), so
// a game that does not use it pays nothing.  A game that calls
// input_capture_scancode() includes this header from exactly ONE of its
// game_src .c files (games/default/game_src/kbd.c).  On CPC the body is in
// engine/src/input.c and this header adds nothing.

#include <stdint.h>

#include "features.h"

#include "rage1/input.h"

#if defined( BUILD_FEATURE_INPUT_BACKEND_ZX )

// ports for all kbd rows
static uint8_t kbd_row_ports[] = { 0xf7,0xfd,0xfb,0xfe,0xef,0xdf,0xbf,0x7f };

input_scancode_t input_capture_scancode( void ) __z88dk_fastcall __naked {
__asm

    ; we scan all rows repeatedly
check_loop:
    ld hl,_kbd_row_ports
    ld b,8
check_row:
    ld a,(hl)
    in a,(0xfe)
    and 0x1f
    cp 0x1f			; key is pressed if bit = 0
    jr nz,got_key
    inc hl
    djnz check_row
    jr check_loop

    ; ...until one key is pressed
got_key:
    ld c,a			; C = key pressed

    ld a,8
    sub b			; A = index in row table ( 8 - counter )

    ld hl,_kbd_row_ports	; search the row port table
    ld b,a			; B = index in row table
search_loop:
    inc hl
    djnz search_loop
    ld l,(hl)			; L = row port value

    ld a,c			; negate the key press value
    cpl				; the library expects it
    and 0x1f
    ld h,a    			; H = key pressed

    ; return HL = krepress scancode
    ret

__endasm;
}

#endif // BUILD_FEATURE_INPUT_BACKEND_ZX

#endif // _RAGE1_INPUT_CAPTURE_SCANCODE_H

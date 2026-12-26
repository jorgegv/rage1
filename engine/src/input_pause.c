////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// CPC backend, as input.c (on ZX, input_zx.h or the game has it).  A file of
// its own: only in the games that call it (ENGINE_LIB_CSRC, Makefile.common)

#include <intrinsic.h>        // intrinsic_halt()

#include "features.h"

#include "rage1/input.h"

// Wait `ms` milliseconds or until a key is pressed; return the ms left (0 when
// the time ran out), as z88dk's in_pause() does on ZX (but ms = 0 returns at
// once here, while in_pause( 0 ) waits for a key).  Timed with the CPC
// interrupt, not with a CPU loop, so the wait does not depend on the compiled
// code (#400): the Gate Array interrupts 300 times a second, 10/3 ms apart
// (engine/src/cpc/rage1_cpc_isr_body.inc), so each halt counts 3 ms and every
// third one 4 ms (3 interrupts = 10 ms).  The keyboard is scanned once per
// interrupt.  The first halt ends at the next interrupt, which may be closer
// than 10/3 ms, so the wait is within 10/3 ms of ms.  The halt needs
// interrupts enabled: cpct_scanKeyboard_f() ends with EI, so they are.
uint16_t input_pause( uint16_t ms ) {
    uint8_t ints = 0;
    uint8_t step;
    while ( ms ) {
        cpct_scanKeyboard_f();
        if ( cpct_isAnyKeyPressed_f() )
            break;                      // early-out: a key was pressed
        intrinsic_halt();               // wait for the next interrupt
        step = 3;
        if ( ++ints == 3 ) {
            ints = 0;
            step = 4;
        }
        ms = ( ms > step ) ? ms - step : 0;
    }
    return ms;
}

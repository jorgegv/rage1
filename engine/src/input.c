////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// engine/src/input.c
//
// Cross-platform input HAL bodies (Phase IN3 of the multiplatform
// plan; see doc/obsolete/multiplatform-plan/input.md §3 and §5 phase IN3).
//
// On ZX the vast majority of the HAL is provided as preprocessor
// macros by rage1/input_zx.h (preprocessor-resolved wrappers over
// z88dk's <input.h> entry points), so they cost zero extra
// instructions vs the pre-HAL engine.  input_state_read() — the
// dispatch over controller type — is a function only on CPC (KEYBOARD
// / JOY0 / JOY1); on ZX controller_read_state() expands it in place
// (INPUT_RETURN_STATE_READ in rage1/input_zx.h).
//
// The IN3-5 grep-guard explicitly allowlists this file alongside
// rage1/input_zx.h as a HAL implementation site where legacy z88dk
// input symbols (in_*, IN_*, udk_s, ...) are permitted to appear.

#include "features.h"

#include "rage1/input.h"
#include "rage1/controller.h"   // CTRL_TYPE_* constants

#if defined( BUILD_FEATURE_INPUT_BACKEND_CPC )

#include <intrinsic.h>        // intrinsic_halt(), for input_pause()

////////////////////////////////////////////////////////////////////////////////
//
// CPC backend (Phase IN6).
//
// Real cpctelera-backed bodies for the parts of the input HAL that are macros
// on ZX but must be functions on CPC (input.md §3.2).  They drive the
// hand-translated cpctelera keyboard primitives in
// engine/src/cpc/cpct_keyboard.asm (declared in rage1/input_cpc.h):
//   cpct_scanKeyboard() / cpct_scanKeyboard_f() — refill the 10-byte
//     cpct_keyboardStatusBuffer (0 = pressed, 1 = not pressed);
//   cpct_isKeyPressed( keyID ) — single-key query against the buffer;
//   cpct_isAnyKeyPressed_f()   — "any key down?".
//
// A cpct_keyID is (bit_mask << 8) | matrix_line: low byte = matrix line (0..9,
// index into the buffer), high byte = bit mask (one bit).  When we walk the
// buffer we rebuild a keyID as ( line | (mask << 8) ).
//
// `struct input_udk_s` (rage1/input_cpc.h) keeps the ZX field order
// (fire, right, left, down, up) so engine code that assigns keys.up / keys.fire
// stays source-compatible across both backends.
//
////////////////////////////////////////////////////////////////////////////////

// ASCII -> cpct_keyID lookup table for input_lookup_key().  Only the
// characters RAGE1's defaults / menus need are mapped; any other character
// resolves to keyID 0.  keyID values come from cpctelera
// keyboard.h (mirrored as CPC_Key_* in rage1/input_cpc.h).
struct cpc_ascii_keyid_s {
    uint8_t          ascii;
    input_scancode_t keyid;
};

static const struct cpc_ascii_keyid_s cpc_ascii_keyid_table[] = {
    { 'Q', CPC_Key_Q     },
    { 'A', CPC_Key_A     },
    { 'O', CPC_Key_O     },
    { 'P', CPC_Key_P     },
    { ' ', CPC_Key_Space },
    { 'H', CPC_Key_H     },
    { 'Y', CPC_Key_Y     },
    { 'N', CPC_Key_N     },
    { '0', CPC_Key_0     },
    { 13,  CPC_Key_Return },
    { 27,  CPC_Key_Esc   },
};

#define CPC_ASCII_KEYID_TABLE_SIZE \
    ( sizeof( cpc_ascii_keyid_table ) / sizeof( cpc_ascii_keyid_table[0] ) )

// Read controller state -> packed INPUT_STATE_* bits.
// CTRL_TYPE_KEYBOARD ORs five cpct_isKeyPressed() calls over `udk`;
// CTRL_TYPE_JOY0 / CTRL_TYPE_JOY1 OR the Joy0_*/Joy1_* keyIDs.  input_scan()
// (cpct_scanKeyboard) is called once per frame by check_controller() before
// this, so the status buffer is already fresh.
input_state_t input_state_read( uint8_t type, input_udk_t *udk ) {
    input_state_t state = INPUT_STATE_NONE;

    switch ( type ) {
        case CTRL_TYPE_KEYBOARD:
            if ( cpct_isKeyPressed( udk->up    ) ) state |= INPUT_STATE_UP;
            if ( cpct_isKeyPressed( udk->down  ) ) state |= INPUT_STATE_DOWN;
            if ( cpct_isKeyPressed( udk->left  ) ) state |= INPUT_STATE_LEFT;
            if ( cpct_isKeyPressed( udk->right ) ) state |= INPUT_STATE_RIGHT;
            if ( cpct_isKeyPressed( udk->fire  ) ) state |= INPUT_STATE_FIRE;
            break;
        case CTRL_TYPE_JOY0:
            if ( cpct_isKeyPressed( CPC_Joy0_Up    ) ) state |= INPUT_STATE_UP;
            if ( cpct_isKeyPressed( CPC_Joy0_Down  ) ) state |= INPUT_STATE_DOWN;
            if ( cpct_isKeyPressed( CPC_Joy0_Left  ) ) state |= INPUT_STATE_LEFT;
            if ( cpct_isKeyPressed( CPC_Joy0_Right ) ) state |= INPUT_STATE_RIGHT;
            if ( cpct_isKeyPressed( CPC_Joy0_Fire1 ) ) state |= INPUT_STATE_FIRE;
            break;
        case CTRL_TYPE_JOY1:
            if ( cpct_isKeyPressed( CPC_Joy1_Up    ) ) state |= INPUT_STATE_UP;
            if ( cpct_isKeyPressed( CPC_Joy1_Down  ) ) state |= INPUT_STATE_DOWN;
            if ( cpct_isKeyPressed( CPC_Joy1_Left  ) ) state |= INPUT_STATE_LEFT;
            if ( cpct_isKeyPressed( CPC_Joy1_Right ) ) state |= INPUT_STATE_RIGHT;
            if ( cpct_isKeyPressed( CPC_Joy1_Fire1 ) ) state |= INPUT_STATE_FIRE;
            break;
    }
    return state;
}

// Walk the freshly-scanned status buffer for the first pressed key and return
// its cpct_keyID ( line | (mask << 8) ), or 0 if none is pressed.  Used by
// input_capture_scancode().
static input_scancode_t cpc_first_pressed_keyid( void ) {
    uint8_t line;
    for ( line = 0; line < 10; line++ ) {
        uint8_t status = cpct_keyboardStatusBuffer[ line ];
        if ( status != 0xFF ) {
            // at least one bit is 0 (pressed); find the lowest pressed bit
            uint8_t mask = 0x01;
            uint8_t b;
            for ( b = 0; b < 8; b++ ) {
                if ( ( status & mask ) == 0 )
                    return (input_scancode_t) ( line | ( (uint16_t) mask << 8 ) );
                mask <<= 1;
            }
        }
    }
    return (input_scancode_t) 0;
}

// Blocking raw keyboard scan for key-redefine flows: spin until exactly one
// key is detected, then return its cpct_keyID.  Mirrors the ZX
// input_capture_scancode() contract (returns the udk-storable scancode).
input_scancode_t input_capture_scancode( void ) __z88dk_fastcall {
    input_scancode_t keyid;
    do {
        cpct_scanKeyboard();
        keyid = cpc_first_pressed_keyid();
    } while ( keyid == 0 );
    return keyid;
}

// Wait `ms` milliseconds or until a key is pressed; return the ms left (0 when
// the time ran out), as z88dk's in_pause() does on ZX (but ms = 0 returns at
// once here, while in_pause( 0 ) waits for a key).  Timed with the CPC
// interrupt, not with a CPU loop, so the wait does not depend on the compiled
// code (#400): the Gate Array interrupts 300 times a second, 10/3 ms apart
// (engine/src/cpc/rage1_cpc_isr_body.inc), so each halt counts 3 ms and every
// third one 4 ms (3 interrupts = 10 ms).  The keyboard is scanned once per
// interrupt.  The first halt ends at the next interrupt, which may be closer
// than 10/3 ms, so the wait is between ms - 10/3 and ms.  The halt needs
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

// Block until at least one key is pressed.
void input_wait_key( void ) {
    do {
        cpct_scanKeyboard_f();
    } while ( ! cpct_isAnyKeyPressed_f() );
}

// Block until no key is pressed.
void input_wait_nokey( void ) {
    do {
        cpct_scanKeyboard_f();
    } while ( cpct_isAnyKeyPressed_f() );
}

// ASCII -> backend scancode (cpct_keyID) for udk population / key-redefine.
// Returns 0 for any unmapped character.
input_scancode_t input_lookup_key( uint8_t ascii ) {
    uint8_t i;
    for ( i = 0; i < CPC_ASCII_KEYID_TABLE_SIZE; i++ )
        if ( cpc_ascii_keyid_table[ i ].ascii == ascii )
            return cpc_ascii_keyid_table[ i ].keyid;
    return (input_scancode_t) 0;
}

#endif // BUILD_FEATURE_INPUT_BACKEND_CPC

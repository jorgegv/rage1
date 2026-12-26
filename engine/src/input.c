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
// / JOY1 / JOY2); on ZX controller_read_state() expands it in place
// (INPUT_RETURN_STATE_READ in rage1/input_zx.h).
//
// input_lookup_key(), input_capture_scancode(), input_pause() and
// input_wait_key() have a file each (input_*.c): only the games that
// call them have them (#527).
//
// The IN3-5 grep-guard explicitly allowlists this file alongside
// rage1/input_zx.h as a HAL implementation site where legacy z88dk
// input symbols (in_*, IN_*, udk_s, ...) are permitted to appear.

#include "features.h"

#include "rage1/input.h"
#include "rage1/controller.h"   // CTRL_TYPE_* constants

#if defined( BUILD_FEATURE_INPUT_BACKEND_CPC )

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

// Read controller state -> packed INPUT_STATE_* bits.
// CTRL_TYPE_KEYBOARD ORs five cpct_isKeyPressed() calls over `udk`;
// CTRL_TYPE_JOY1 / CTRL_TYPE_JOY2 OR the Joy0_*/Joy1_* keyIDs.  input_scan()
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
        case CTRL_TYPE_JOY1:
            if ( cpct_isKeyPressed( CPC_Joy0_Up    ) ) state |= INPUT_STATE_UP;
            if ( cpct_isKeyPressed( CPC_Joy0_Down  ) ) state |= INPUT_STATE_DOWN;
            if ( cpct_isKeyPressed( CPC_Joy0_Left  ) ) state |= INPUT_STATE_LEFT;
            if ( cpct_isKeyPressed( CPC_Joy0_Right ) ) state |= INPUT_STATE_RIGHT;
            if ( cpct_isKeyPressed( CPC_Joy0_Fire1 ) ) state |= INPUT_STATE_FIRE;
            break;
        case CTRL_TYPE_JOY2:
            if ( cpct_isKeyPressed( CPC_Joy1_Up    ) ) state |= INPUT_STATE_UP;
            if ( cpct_isKeyPressed( CPC_Joy1_Down  ) ) state |= INPUT_STATE_DOWN;
            if ( cpct_isKeyPressed( CPC_Joy1_Left  ) ) state |= INPUT_STATE_LEFT;
            if ( cpct_isKeyPressed( CPC_Joy1_Right ) ) state |= INPUT_STATE_RIGHT;
            if ( cpct_isKeyPressed( CPC_Joy1_Fire1 ) ) state |= INPUT_STATE_FIRE;
            break;
    }
    return state;
}

// Block until no key is pressed.
void input_wait_nokey( void ) {
    do {
        cpct_scanKeyboard_f();
    } while ( cpct_isAnyKeyPressed_f() );
}

#endif // BUILD_FEATURE_INPUT_BACKEND_CPC

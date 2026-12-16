////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#ifndef _RAGE1_INPUT_ZX_H
#define _RAGE1_INPUT_ZX_H

// ZX Spectrum backend for the cross-platform input HAL.
//
// This is a thin wrapper around z88dk's <input.h>: every input_*
// HAL macro resolves to the corresponding in_* z88dk entry point at
// preprocessing time, so the generated code is identical to a direct
// z88dk call. See input.md §3.2 for the rationale.

#include <input.h>

////////////////////////////////////////////////////////////////////////////////
//
// Backend `struct input_udk_s` definition.
//
// The user-defined-keys struct used by keyboard-as-joystick mode. On
// ZX the layout matches z88dk's `struct udk_s` exactly (same field
// order, same uint16_t scancode width) so input.c can pass an
// `input_udk_t *` straight to z88dk's `in_stick_keyboard` via a single
// pointer cast. Game and engine code only see the HAL alias name.
// See input.md §3.2 for the cross-platform field-order rationale.
//
////////////////////////////////////////////////////////////////////////////////

struct input_udk_s {
    input_scancode_t fire;
    input_scancode_t right;
    input_scancode_t left;
    input_scancode_t down;
    input_scancode_t up;
};

////////////////////////////////////////////////////////////////////////////////
//
// Backend scancode / default-key constants (see input.md §3.4).
//
// INPUT_SCANCODE_PAUSE        -- the engine's "pause" key on ZX.
// INPUT_SCANCODE_DEFAULT_*    -- the default keys as ZX scancodes
//                                (init_controllers(), via KBD_* in
//                                rage1/controller.h).
// KBD_DEFAULT_*               -- the same keys as ASCII chars, for
//                                input_lookup_key().
//
////////////////////////////////////////////////////////////////////////////////

#define INPUT_SCANCODE_PAUSE          IN_KEY_SCANCODE_y

#define INPUT_SCANCODE_DEFAULT_UP     IN_KEY_SCANCODE_q
#define INPUT_SCANCODE_DEFAULT_DOWN   IN_KEY_SCANCODE_a
#define INPUT_SCANCODE_DEFAULT_LEFT   IN_KEY_SCANCODE_o
#define INPUT_SCANCODE_DEFAULT_RIGHT  IN_KEY_SCANCODE_p
#define INPUT_SCANCODE_DEFAULT_FIRE   IN_KEY_SCANCODE_SPACE

// Lowercase letters: z88dk's in_key_scancode() (input_lookup_key on ZX)
// resolves an UPPERCASE letter through the CAPS-SHIFTed block of its
// key-translation table, yielding a scancode that requires CAPS SHIFT to
// be held — so 'Q'/'A'/'O'/'P' would only register as movement with CAPS
// SHIFT down. The unshifted (plain-keypress) scancodes are produced by the
// lowercase chars, matching the legacy INPUT_SCANCODE_DEFAULT_* (q/a/o/p).
#define KBD_DEFAULT_UP                'q'
#define KBD_DEFAULT_DOWN              'a'
#define KBD_DEFAULT_LEFT              'o'
#define KBD_DEFAULT_RIGHT             'p'
#define KBD_DEFAULT_FIRE              ' '

////////////////////////////////////////////////////////////////////////////////
//
// Key names for game code (#356): INPUT_KEY_* is the backend scancode of a
// key, the same on every platform by name.  Compare it with the value of
// input_capture_scancode() or pass it to input_key_pressed().
//
////////////////////////////////////////////////////////////////////////////////

#define INPUT_KEY_0                   IN_KEY_SCANCODE_0
#define INPUT_KEY_1                   IN_KEY_SCANCODE_1
#define INPUT_KEY_2                   IN_KEY_SCANCODE_2
#define INPUT_KEY_3                   IN_KEY_SCANCODE_3
#define INPUT_KEY_4                   IN_KEY_SCANCODE_4
#define INPUT_KEY_5                   IN_KEY_SCANCODE_5
#define INPUT_KEY_6                   IN_KEY_SCANCODE_6
#define INPUT_KEY_7                   IN_KEY_SCANCODE_7
#define INPUT_KEY_8                   IN_KEY_SCANCODE_8
#define INPUT_KEY_9                   IN_KEY_SCANCODE_9
#define INPUT_KEY_A                   IN_KEY_SCANCODE_a
#define INPUT_KEY_B                   IN_KEY_SCANCODE_b
#define INPUT_KEY_C                   IN_KEY_SCANCODE_c
#define INPUT_KEY_D                   IN_KEY_SCANCODE_d
#define INPUT_KEY_E                   IN_KEY_SCANCODE_e
#define INPUT_KEY_F                   IN_KEY_SCANCODE_f
#define INPUT_KEY_G                   IN_KEY_SCANCODE_g
#define INPUT_KEY_H                   IN_KEY_SCANCODE_h
#define INPUT_KEY_I                   IN_KEY_SCANCODE_i
#define INPUT_KEY_J                   IN_KEY_SCANCODE_j
#define INPUT_KEY_K                   IN_KEY_SCANCODE_k
#define INPUT_KEY_L                   IN_KEY_SCANCODE_l
#define INPUT_KEY_M                   IN_KEY_SCANCODE_m
#define INPUT_KEY_N                   IN_KEY_SCANCODE_n
#define INPUT_KEY_O                   IN_KEY_SCANCODE_o
#define INPUT_KEY_P                   IN_KEY_SCANCODE_p
#define INPUT_KEY_Q                   IN_KEY_SCANCODE_q
#define INPUT_KEY_R                   IN_KEY_SCANCODE_r
#define INPUT_KEY_S                   IN_KEY_SCANCODE_s
#define INPUT_KEY_T                   IN_KEY_SCANCODE_t
#define INPUT_KEY_U                   IN_KEY_SCANCODE_u
#define INPUT_KEY_V                   IN_KEY_SCANCODE_v
#define INPUT_KEY_W                   IN_KEY_SCANCODE_w
#define INPUT_KEY_X                   IN_KEY_SCANCODE_x
#define INPUT_KEY_Y                   IN_KEY_SCANCODE_y
#define INPUT_KEY_Z                   IN_KEY_SCANCODE_z
#define INPUT_KEY_SPACE               IN_KEY_SCANCODE_SPACE
#define INPUT_KEY_ENTER               IN_KEY_SCANCODE_ENTER

////////////////////////////////////////////////////////////////////////////////
//
// HAL macros that resolve to z88dk entry points (preprocessor-only, no
// runtime cost).
//
////////////////////////////////////////////////////////////////////////////////

#define input_scan()                  ( (void) 0 )
#define input_wait_key()              in_wait_key()
#define input_wait_nokey()            in_wait_nokey()
#define input_test_key()              in_test_key()
#define input_pause( ms )             in_pause( (ms) )
#define input_inkey()                 in_inkey()
#define input_key_pressed( sc )       in_key_pressed( (sc) )
#define input_lookup_key( c )         in_key_scancode( (c) )

// ZX joystick controller types (#363; the shared ones are in
// rage1/controller.h)
#define CTRL_TYPE_KEMPSTON            2
#define CTRL_TYPE_SINCLAIR1           3

// input_state_read() on ZX: controller_read_state() expands this switch in
// place and returns from it, so reading the controller costs no extra call
// (the same code as before the input HAL).  It needs the CTRL_TYPE_*
// constants (rage1/controller.h) where it is expanded.
#define INPUT_RETURN_STATE_READ( type, udk ) \
    switch ( type ) { \
        case CTRL_TYPE_KEYBOARD:  return in_stick_keyboard( (struct udk_s *) (udk) ); \
        case CTRL_TYPE_KEMPSTON:  return in_stick_kempston(); \
        case CTRL_TYPE_SINCLAIR1: return in_stick_sinclair1(); \
    } \
    return INPUT_STATE_NONE

#endif // _RAGE1_INPUT_ZX_H

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#ifndef _CONTROLLER_H
#define _CONTROLLER_H

#include <stdint.h>

#include "features.h"
#include "rage1/input.h"

struct controller_info_s {
    // controller type, see below
    uint8_t type;
    // controller keys (HAL-typed; backend-defined layout, see rage1/input_zx.h)
    input_udk_t keys;
    // controller state
    uint8_t state;
};

// Keyboard controller settings: the default keys, as backend scancodes
// (INPUT_SCANCODE_DEFAULT_*, defined by the per-backend HAL header, e.g.
// rage1/input_zx.h).  init_controllers() stores them as they are.
#define KBD_UP			INPUT_SCANCODE_DEFAULT_UP
#define KBD_DOWN		INPUT_SCANCODE_DEFAULT_DOWN
#define KBD_LEFT		INPUT_SCANCODE_DEFAULT_LEFT
#define KBD_RIGHT		INPUT_SCANCODE_DEFAULT_RIGHT
#define KBD_FIRE		INPUT_SCANCODE_DEFAULT_FIRE

// controller types: the ones every platform has.  Joysticks are per platform
// (#363): CTRL_TYPE_KEMPSTON and CTRL_TYPE_SINCLAIR1 on ZX (rage1/input_zx.h),
// CTRL_TYPE_JOY0 and CTRL_TYPE_JOY1 on CPC (rage1/input_cpc.h), so a game
// that names a type its platform does not have fails to compile.
#define CTRL_TYPE_UNDEFINED	0
#define CTRL_TYPE_KEYBOARD	1

void init_controllers(void);
uint8_t controller_read_state(void);
uint8_t controller_pause_key_pressed(void);
void controller_reset_all(void);

#endif // _CONTROLLER_H

////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "controller" (doc/testing/TEST-PLAN.md 6.13): scenario
// cases U-controller-01..05.
//
// The guest drives the scenario from USER_GAME_LOOP through a list of steps.
// A step sets the controller type (and, for U-controller-04, the keys) and
// writes the input it wants held into ctl_kb1, ctl_kb2 (keyboard keys, see
// K1_* / K2_*) and ctl_joy (JNEXT joystick 1 bits: 0 right, 1 left, 2 down,
// 3 up, 4 fire), which test.jds presses. The hook runs after
// check_controller() in the same iteration, so game_state.controller.state
// is what the engine read in this iteration from the controller type set
// in an earlier one.
//
// - A positive step (want != 0) waits until the state is non-zero in two
//   consecutive iterations (a keyboard change lands at an interrupt, which
//   may split one read) and checks it against want; then, unless the step
//   holds its input into the next one, it releases everything and waits
//   for a zero state. A wait that does not end within TMO_TICKS interrupts
//   fails its check.
// - A negative step (want == 0) checks for a zero state in every iteration
//   during NEG_TICKS interrupts, and always holds its input: the next step
//   reads the same input with a working controller, which shows that it was
//   there.
//
// Waits count interrupts (current_time.ticks) and iterations, never frames
// of a once-per-frame engine path, so the verdicts do not depend on the
// compiler (#199). Expected values, in the IN_STICK_* format of z88dk's
// input.h: the default keys QAOP-SP of doc/design/DATAGEN.md and TEST-PLAN.md
// 6.13; Sinclair 1 (Interface 2) keys 6 left, 7 right, 8 down, 9 up,
// 0 fire; Kempston bits 0 right, 1 left, 2 down, 3 up, 4 fire, which is
// also the bit order of JNEXT's `joystick` action (Kempston 1 is the mode
// of connector 1 after reset: NextREG 0x05 reads 0x41, logged by test.jds).

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>
#include <input.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/controller.h"
#include "rage1/interrupts.h"

#include "rt.h"

// keys test.jds presses
#define K1_Q		0x01
#define K1_A		0x02
#define K1_O		0x04
#define K1_P		0x08
#define K1_SPACE	0x10
#define K1_6		0x20
#define K1_7		0x40
#define K1_8		0x80
#define K2_9		0x01
#define K2_0		0x02
#define K2_W		0x04
#define K2_S		0x08
#define K2_K		0x10
#define K2_L		0x20
#define K2_ENTER	0x40

// joystick 1 bits (JNEXT `joystick` action)
#define J_RIGHT		0x01
#define J_LEFT		0x02
#define J_DOWN		0x04
#define J_UP		0x08
#define J_FIRE		0x10

#define S_UP		IN_STICK_UP
#define S_DOWN		IN_STICK_DOWN
#define S_LEFT		IN_STICK_LEFT
#define S_RIGHT		IN_STICK_RIGHT
#define S_FIRE		IN_STICK_FIRE
#define S_ALL		( S_UP | S_DOWN | S_LEFT | S_RIGHT | S_FIRE )

#define K1_DEF		( K1_Q | K1_A | K1_O | K1_P | K1_SPACE )

// step types: the controller type, or UNDEF (controller_reset_all())
#define KBD		CTRL_TYPE_KEYBOARD
#define KEMP		CTRL_TYPE_KEMPSTON
#define SINC		CTRL_TYPE_SINCLAIR1
#define UNDEF		0xff

// step keys
#define KEYS_SAME	0
#define KEYS_REDEF	1	// U-controller-04: W S K L ENTER
#define KEYS_DEFAULT	2	// as init_controllers() left them

#define F_HOLD		0x80	// keep the input held into the next step
#define CASE_MASK	0x0f

#define TMO_TICKS	25
#define NEG_TICKS	10

struct step_s {
    uint8_t cs;		// case index | F_HOLD
    uint8_t type;
    uint8_t keys;
    uint8_t kb1, kb2, joy;
    uint8_t want;
};

static const struct step_s steps[] = {
    // U-controller-01: default keyboard keys and combinations
    { 0, KBD, KEYS_SAME, K1_Q, 0, 0, S_UP },
    { 0, KBD, KEYS_SAME, K1_A, 0, 0, S_DOWN },
    { 0, KBD, KEYS_SAME, K1_O, 0, 0, S_LEFT },
    { 0, KBD, KEYS_SAME, K1_P, 0, 0, S_RIGHT },
    { 0, KBD, KEYS_SAME, K1_SPACE, 0, 0, S_FIRE },
    { 0, KBD, KEYS_SAME, K1_Q | K1_P, 0, 0, S_UP | S_RIGHT },
    { 0, KBD, KEYS_SAME, K1_A | K1_O | K1_SPACE, 0, 0, S_DOWN | S_LEFT | S_FIRE },
    { 0, KBD, KEYS_SAME, K1_DEF, 0, 0, S_ALL },
    // U-controller-02: Kempston
    { 1, KEMP, KEYS_SAME, 0, 0, J_UP, S_UP },
    { 1, KEMP, KEYS_SAME, 0, 0, J_DOWN, S_DOWN },
    { 1, KEMP, KEYS_SAME, 0, 0, J_LEFT, S_LEFT },
    { 1, KEMP, KEYS_SAME, 0, 0, J_RIGHT, S_RIGHT },
    { 1, KEMP, KEYS_SAME, 0, 0, J_FIRE, S_FIRE },
    { 1, KEMP, KEYS_SAME, 0, 0, J_UP | J_RIGHT, S_UP | S_RIGHT },
    { 1, KEMP, KEYS_SAME, 0, 0, J_DOWN | J_LEFT | J_FIRE, S_DOWN | S_LEFT | S_FIRE },
    // U-controller-03: Sinclair 1
    { 2, SINC, KEYS_SAME, 0, K2_9, 0, S_UP },
    { 2, SINC, KEYS_SAME, K1_8, 0, 0, S_DOWN },
    { 2, SINC, KEYS_SAME, K1_6, 0, 0, S_LEFT },
    { 2, SINC, KEYS_SAME, K1_7, 0, 0, S_RIGHT },
    { 2, SINC, KEYS_SAME, 0, K2_0, 0, S_FIRE },
    { 2, SINC, KEYS_SAME, K1_7, K2_9, 0, S_UP | S_RIGHT },
    { 2, SINC, KEYS_SAME, K1_8 | K1_6, K2_0, 0, S_DOWN | S_LEFT | S_FIRE },
    // U-controller-04: redefined keys; the default ones no longer count
    { 3, KBD, KEYS_REDEF, 0, K2_W, 0, S_UP },
    { 3, KBD, KEYS_SAME, 0, K2_S, 0, S_DOWN },
    { 3, KBD, KEYS_SAME, 0, K2_K, 0, S_LEFT },
    { 3, KBD, KEYS_SAME, 0, K2_L, 0, S_RIGHT },
    { 3, KBD, KEYS_SAME, 0, K2_ENTER, 0, S_FIRE },
    { 3, KBD, KEYS_SAME, 0, K2_W | K2_S | K2_K | K2_L | K2_ENTER, 0, S_ALL },
    { 3, KBD, KEYS_SAME, K1_DEF, 0, 0, 0 },
    { 3, KBD, KEYS_DEFAULT, K1_DEF, 0, 0, S_ALL },
    // U-controller-05: every input held, controller type undefined; then
    // each controller type reads it
    { 4, UNDEF, KEYS_SAME, K1_DEF | K1_6 | K1_7 | K1_8, K2_9 | K2_0, 0x1f, 0 },
    { 4 | F_HOLD, KBD, KEYS_SAME, K1_DEF | K1_6 | K1_7 | K1_8, K2_9 | K2_0, 0x1f, S_ALL },
    { 4 | F_HOLD, KEMP, KEYS_SAME, K1_DEF | K1_6 | K1_7 | K1_8, K2_9 | K2_0, 0x1f, S_ALL },
    { 4, SINC, KEYS_SAME, K1_DEF | K1_6 | K1_7 | K1_8, K2_9 | K2_0, 0x1f, S_ALL },
};
#define NUM_STEPS	( sizeof( steps ) / sizeof( steps[ 0 ] ) )

static const char *const case_ids[] = {
    "U-controller-01", "U-controller-02", "U-controller-03",
    "U-controller-04", "U-controller-05",
};

// read by test.jds
uint8_t ctl_kb1, ctl_kb2, ctl_joy;

static input_udk_t default_keys;
static uint8_t step, nstep, phase, t0, nz, ran_once, done;
static const struct step_s *s;

enum { PH_SETUP, PH_WAIT, PH_RELEASE };

static uint8_t elapsed( void ) {
    return current_time.ticks_bytes.b0 - t0;
}

static void setup( void ) {
    s = &steps[ step ];
    if ( step == 0 || ( s->cs & CASE_MASK ) != ( steps[ step - 1 ].cs & CASE_MASK ) ) {
        rt_case_begin( case_ids[ s->cs & CASE_MASK ] );
        nstep = 0;
    }
    ++nstep;
    if ( s->type == UNDEF )
        controller_reset_all();
    else
        game_state.controller.type = s->type;
    if ( s->keys == KEYS_REDEF ) {
        game_state.controller.keys.up    = IN_KEY_SCANCODE_w;
        game_state.controller.keys.down  = IN_KEY_SCANCODE_s;
        game_state.controller.keys.left  = IN_KEY_SCANCODE_k;
        game_state.controller.keys.right = IN_KEY_SCANCODE_l;
        game_state.controller.keys.fire  = IN_KEY_SCANCODE_ENTER;
    } else if ( s->keys == KEYS_DEFAULT )
        game_state.controller.keys = default_keys;
    ctl_kb1 = s->kb1;
    ctl_kb2 = s->kb2;
    ctl_joy = s->joy;
    t0 = current_time.ticks_bytes.b0;
    nz = 0;
    phase = PH_WAIT;
}

static void next_step( void ) {
    if ( ++step == NUM_STEPS || ( steps[ step ].cs & CASE_MASK ) != ( s->cs & CASE_MASK ) )
        rt_case_end();
    if ( step == NUM_STEPS ) {
        done = 1;
        rt_done();
    } else
        phase = PH_SETUP;
}

static void release( void ) {
    ctl_kb1 = ctl_kb2 = ctl_joy = 0;
    t0 = current_time.ticks_bytes.b0;
    phase = PH_RELEASE;
}

void ctl_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    if ( ran_once )
        return;
    ran_once = 1;
    // the keys init_controllers() set: U-controller-01 tests them as they are
    default_keys = game_state.controller.keys;
}

void ctl_user_game_loop( void ) {
    uint8_t st;

    if ( done )
        return;

    st = game_state.controller.state;
    if ( phase == PH_SETUP ) {
        setup();
    } else if ( phase == PH_WAIT ) {
        if ( s->want == 0 ) {
            // negative step: no input in any iteration of the window
            rt_check_eq16( st, 0, nstep );
            if ( elapsed() >= NEG_TICKS )
                next_step();
        } else {
            nz = st ? nz + 1 : 0;
            if ( nz >= 2 || elapsed() >= TMO_TICKS ) {
                rt_check_eq16( st, s->want, nstep );
                if ( s->cs & F_HOLD )
                    next_step();
                else
                    release();
            }
        }
    } else {
        // released: the state must go back to zero
        if ( st == 0 || elapsed() >= TMO_TICKS ) {
            rt_check_eq16( st, 0, 50 + nstep );
            next_step();
        }
    }

    // every iteration takes at least one frame
    if ( ! done )
        intrinsic_halt();
}

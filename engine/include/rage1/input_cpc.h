////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

//
// Amstrad CPC backend for the cross-platform input HAL (Phase IN6).
//
// This is the CPC analogue of rage1/input_zx.h.  It supplies the full input
// HAL contract that the engine needs under +cpc: the backend
// `struct input_udk_s` layout, the INPUT_SCANCODE_* / KBD_DEFAULT_* constants,
// and the input_* macro family.
// Phase IN6 wires this to the real cpctelera keyboard primitives that RAGE1
// hand-translates sdas -> z88dk z80asm in engine/src/cpc/cpct_keyboard.asm
// (cpct_scanKeyboard / cpct_scanKeyboard_f / cpct_isKeyPressed /
// cpct_isAnyKeyPressed_f + the 10-byte cpct_keyboardStatusBuffer).  The macros
// below resolve to those symbols; the heavier HAL entry points (state read,
// scancode capture, pause, inkey, key lookup) are real function bodies in
// engine/src/input.c (BUILD_FEATURE_INPUT_BACKEND_CPC).  See input.md §3.2.
//
// Backend split mirrors the documented CPC design (input.md §3.2):
//   - macros here (preprocessor, no input.c body):
//       input_scan(), input_test_key(), input_key_pressed()
//   - real functions in input.c (no native cpctelera macro equivalent):
//       input_state_read(), input_capture_scancode(), input_pause(),
//       input_wait_key(), input_wait_nokey(), input_inkey(),
//       input_lookup_key()
// This differs from the ZX backend, where wait/pause/inkey/lookup are thin
// macros over z88dk's <input.h> entry points.
//

#ifndef _RAGE1_INPUT_CPC_H
#define _RAGE1_INPUT_CPC_H

////////////////////////////////////////////////////////////////////////////////
// Backend `struct input_udk_s` definition.
//
// Same field order / scancode width as the ZX backend (input.md §3.2
// cross-platform field-order rationale).  On CPC the scancode encoding is a
// cpctelera keyID: a 16-bit value whose LOW byte is the matrix line (0..9)
// and whose HIGH byte is the bit mask within that line (exactly one bit set).
// This is the encoding cpct_isKeyPressed() consumes (fastcall: L = matrix
// line, H = bit mask).  The layout is fixed here so the engine's by-value
// `input_udk_t keys` field (struct controller_info_s) is a complete type.
////////////////////////////////////////////////////////////////////////////////

struct input_udk_s {
    input_scancode_t fire;
    input_scancode_t right;
    input_scancode_t left;
    input_scancode_t down;
    input_scancode_t up;
};

////////////////////////////////////////////////////////////////////////////////
// CPC controller-type constants.
//
// CTRL_TYPE_UNDEFINED / CTRL_TYPE_KEYBOARD live in rage1/controller.h (shared,
// platform-independent).  The joystick types are per platform (#363): JOY0 /
// JOY1 exist on CPC only, as the ZX KEMPSTON (2) / SINCLAIR1 (3) exist on ZX
// only (rage1/input_zx.h), so a game that names a type its platform does not
// have fails to compile.  JOY0 / JOY1 keep their values (4, 5).
// input_state_read() in input.c reads them via the Joy0_*/Joy1_* cpct_keyID
// values below.
////////////////////////////////////////////////////////////////////////////////

#define CTRL_TYPE_JOY0  4
#define CTRL_TYPE_JOY1  5

////////////////////////////////////////////////////////////////////////////////
// cpctelera keyID constants (subset).
//
// A cpct_keyID is (bit_mask << 8) | matrix_line — i.e. high byte = bit mask
// (exactly one bit), low byte = matrix line (0..9).  Values copied verbatim
// from cpctelera src/keyboard/keyboard.h (pinned 662fc885) for the keys RAGE1
// references: the udk default movement keys, the pause key, the Joy0_*/Joy1_*
// directions/fire, plus the small ASCII<->keyID lookup table set in input.c.
// Only the subset RAGE1 needs is reproduced here (full enum stays upstream).
////////////////////////////////////////////////////////////////////////////////

// Movement / common keys
#define CPC_Key_Q      0x0808
#define CPC_Key_A      0x2008
#define CPC_Key_O      0x0404
#define CPC_Key_P      0x0803
#define CPC_Key_Space  0x8005
#define CPC_Key_H      0x1005       // pause key (Open Q3, IN6-7)
#define CPC_Key_Y      0x0805
#define CPC_Key_N      0x4005
#define CPC_Key_0      0x0104
#define CPC_Key_Enter  0x4000       // small (numeric-pad) Enter
#define CPC_Key_Return 0x0402       // big Return
#define CPC_Key_Esc    0x0408
#define CPC_Key_Del    0x8009

// Joystick 0 (matrix line 0x09)
#define CPC_Joy0_Up    0x0109
#define CPC_Joy0_Down  0x0209
#define CPC_Joy0_Left  0x0409
#define CPC_Joy0_Right 0x0809
#define CPC_Joy0_Fire1 0x1009

// Joystick 1 (shared with cursor/number keys on matrix line 0x06)
#define CPC_Joy1_Up    0x0106
#define CPC_Joy1_Down  0x0206
#define CPC_Joy1_Left  0x0406
#define CPC_Joy1_Right 0x0806
#define CPC_Joy1_Fire1 0x1006

////////////////////////////////////////////////////////////////////////////////
// Backend scancode / default-key constants.
//
// INPUT_SCANCODE_PAUSE is the cpct_keyID of the pause key (Open Q3 / IN6-7:
// "H" for "halt", away from the cursor keys to avoid accidental triggers).
//
// INPUT_SCANCODE_DEFAULT_* are the real cpct_keyID movement defaults (same
// physical keys as the ZX backend: Q/A/O/P + Space fire), stored by
// init_controllers() (via KBD_* in rage1/controller.h).
//
// KBD_DEFAULT_* are the same keys as platform-portable ASCII chars, for
// input_lookup_key(), which resolves each ASCII char to its cpct_keyID.
////////////////////////////////////////////////////////////////////////////////

#define INPUT_SCANCODE_PAUSE          CPC_Key_H

#define INPUT_SCANCODE_DEFAULT_UP     CPC_Key_Q
#define INPUT_SCANCODE_DEFAULT_DOWN   CPC_Key_A
#define INPUT_SCANCODE_DEFAULT_LEFT   CPC_Key_O
#define INPUT_SCANCODE_DEFAULT_RIGHT  CPC_Key_P
#define INPUT_SCANCODE_DEFAULT_FIRE   CPC_Key_Space

#define KBD_DEFAULT_UP                'Q'
#define KBD_DEFAULT_DOWN              'A'
#define KBD_DEFAULT_LEFT              'O'
#define KBD_DEFAULT_RIGHT             'P'
#define KBD_DEFAULT_FIRE              ' '

////////////////////////////////////////////////////////////////////////////////
// Key names for game code (#356): INPUT_KEY_* is the cpct_keyID of a key, the
// same on every platform by name (rage1/input_zx.h has the ZX ones).  Compare
// it with the value of input_capture_scancode() or pass it to
// input_key_pressed().  Values from cpctelera src/keyboard/keyboard.h;
// INPUT_KEY_ENTER is the big Return key.
////////////////////////////////////////////////////////////////////////////////

#define INPUT_KEY_0                  0x0104
#define INPUT_KEY_1                  0x0108
#define INPUT_KEY_2                  0x0208
#define INPUT_KEY_3                  0x0207
#define INPUT_KEY_4                  0x0107
#define INPUT_KEY_5                  0x0206
#define INPUT_KEY_6                  0x0106
#define INPUT_KEY_7                  0x0205
#define INPUT_KEY_8                  0x0105
#define INPUT_KEY_9                  0x0204
#define INPUT_KEY_A                  0x2008
#define INPUT_KEY_B                  0x4006
#define INPUT_KEY_C                  0x4007
#define INPUT_KEY_D                  0x2007
#define INPUT_KEY_E                  0x0407
#define INPUT_KEY_F                  0x2006
#define INPUT_KEY_G                  0x1006
#define INPUT_KEY_H                  0x1005
#define INPUT_KEY_I                  0x0804
#define INPUT_KEY_J                  0x2005
#define INPUT_KEY_K                  0x2004
#define INPUT_KEY_L                  0x1004
#define INPUT_KEY_M                  0x4004
#define INPUT_KEY_N                  0x4005
#define INPUT_KEY_O                  0x0404
#define INPUT_KEY_P                  0x0803
#define INPUT_KEY_Q                  0x0808
#define INPUT_KEY_R                  0x0406
#define INPUT_KEY_S                  0x1007
#define INPUT_KEY_T                  0x0806
#define INPUT_KEY_U                  0x0405
#define INPUT_KEY_V                  0x8006
#define INPUT_KEY_W                  0x0807
#define INPUT_KEY_X                  0x8007
#define INPUT_KEY_Y                  0x0805
#define INPUT_KEY_Z                  0x8008
#define INPUT_KEY_SPACE              CPC_Key_Space
#define INPUT_KEY_ENTER              CPC_Key_Return

////////////////////////////////////////////////////////////////////////////////
// Translated cpctelera keyboard primitives (engine/src/cpc/cpct_keyboard.asm).
//
// These are the real cpctelera C-ABI symbols, hand-translated sdas -> z80asm.
// input.c and the macros below call them.  cpct_isKeyPressed() is fastcall
// (keyID in HL); the scan/any routines take no args.  cpct_keyboardStatusBuffer
// is the 10-byte (80-bit) status array (0 = pressed, 1 = not pressed).
////////////////////////////////////////////////////////////////////////////////

extern uint8_t cpct_keyboardStatusBuffer[ 10 ];

extern void    cpct_scanKeyboard( void );
extern void    cpct_scanKeyboard_f( void );
extern uint8_t cpct_isKeyPressed( input_scancode_t keyID ) __z88dk_fastcall;
extern uint8_t cpct_isAnyKeyPressed_f( void );

////////////////////////////////////////////////////////////////////////////////
// HAL macro family (preprocessor-resolved entry points).
//
// input_state_read(), input_capture_scancode(), input_pause(),
// input_wait_key(), input_wait_nokey(), input_inkey() and input_lookup_key()
// are real functions (prototypes in input.h / below, bodies in input.c) and
// are intentionally NOT defined here as macros.
////////////////////////////////////////////////////////////////////////////////

// Per-frame keyboard refresh.  ZX is a no-op (in_stick_* read the port
// synchronously).  On CPC we must repopulate cpct_keyboardStatusBuffer once per
// frame before any read.  cpct_scanKeyboard_f() (unrolled, 170 us — ~42 us
// faster than the rolled cpct_scanKeyboard) manages its own DI/EI, so it is
// safe to call directly from C here (the _if variant requires caller-managed
// DI/EI, which a bare macro cannot wrap — deviation noted in input.md §4).
#define input_scan()                  cpct_scanKeyboard_f()

// "Is any key currently pressed?" -> cpct_isAnyKeyPressed_f() (reads the buffer
// last filled by input_scan()).
#define input_test_key()              cpct_isAnyKeyPressed_f()

// Single-key query by backend scancode (cpct_keyID) -> cpct_isKeyPressed().
#define input_key_pressed( sc )       cpct_isKeyPressed( (input_scancode_t)(sc) )

////////////////////////////////////////////////////////////////////////////////
// Prototypes for the CPC-specific HAL functions that are macros on ZX but
// real function bodies on CPC (input.md §3.2).  input.h already declares
// input_state_read / input_capture_scancode / input_wait_key /
// input_wait_nokey / input_lookup_key (the cross-platform contract), so only
// the CPC-only ones are declared here.
////////////////////////////////////////////////////////////////////////////////

// Busy-wait `ms` milliseconds, early-out on keypress, return remaining ms.
// ZX resolves this to z88dk's in_pause() via a macro; CPC implements a real
// loop (cpct_scanKeyboard_f + cpct_isAnyKeyPressed_f) in input.c.
uint16_t input_pause( uint16_t ms );

// ASCII of the single key currently down (0 if none/ambiguous). ZX -> macro
// over z88dk's in_inkey(); CPC walks the status buffer against a small
// keyID->ASCII table in input.c.
uint16_t input_inkey( void );

#endif // _RAGE1_INPUT_CPC_H

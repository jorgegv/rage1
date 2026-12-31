// cpc-banked-test (#418): what smoke_checks() (game_functions.c) and the
// codeset functions (codeset_<n>/) share.  A codeset is linked on its own
// and cannot name home code or data (doc/design/CODESET-DESIGN.md): the menu puts
// the address of the home smoke_hooks in game_state.beeper_fx, unused on
// the CPC, where the codeset functions find it.

#ifndef _SMOKE_HOOKS_H
#define _SMOKE_HOOKS_H

#include <stdint.h>

struct smoke_hooks_s {
    // codeset 0: a home function that changes home data
    void ( *home_fn )( void );
    // codeset 1: a home function that calls a bank-4 engine function
    // through its trampoline (a nested bank switch)
    void ( *nested_fn )( void );
    // codeset 2: the low byte of current_time.ticks
    volatile uint8_t *ticks;
    // memory_current_memory_bank
    uint8_t *bank;
    // the bank each codeset function saw last, after its calls
    uint8_t bank_seen[ 3 ];
    // the calls of the codeset 2 function
    uint8_t isr_calls;
};

#endif // _SMOKE_HOOKS_H

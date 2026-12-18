// cpc-banked-test, codeset 1 (#418): in its own bank (codeset_valid_banks[1],
// bank 6), called by smoke_checks() (game_functions.c).
//
// It calls a home function that calls a bank-4 engine function through its
// trampoline (memory_call_banked_function_a16): the trampoline pages bank 4
// in over this codeset's bank and pages this bank back in on return, so
// this function goes on running.  It then records the bank paged in.

#include <stdint.h>

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

#include "smoke_hooks.h"

extern struct codeset_assets_s all_codeset_assets;

void smoke_nested_fn( void ) {
    struct smoke_hooks_s *h = ( struct smoke_hooks_s * ) all_codeset_assets.game_state->beeper_fx;

    h->nested_fn();
    h->bank_seen[ 1 ] = *h->bank;
}

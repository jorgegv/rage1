// cpc-banked-test, codeset 2 (#418): in its own bank (codeset_valid_banks[2],
// bank 7).  The game's USER_GAME_INIT function: the engine calls it when a
// game starts (game_loop.c), and smoke_checks() (game_functions.c), run by
// a flow rule, calls it again.
//
// It waits 3 frame ticks with its bank paged in: the interrupt handler runs
// meanwhile, and its music tick pages bank 4 in (the tracker) and this
// bank back.  It then counts the call and records the bank paged in.

#include <stdint.h>

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

#include "smoke_hooks.h"

extern struct codeset_assets_s all_codeset_assets;

void smoke_isr_fn( void ) {
    struct smoke_hooks_s *h = ( struct smoke_hooks_s * ) all_codeset_assets.game_state->beeper_fx;
    uint8_t t0;

    t0 = *h->ticks;
    while ( ( uint8_t ) ( *h->ticks - t0 ) < 3 )
        ;
    h->isr_calls++;
    h->bank_seen[ 2 ] = *h->bank;
}

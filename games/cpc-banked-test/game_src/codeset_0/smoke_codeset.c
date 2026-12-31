// cpc-banked-test, codeset 0 (#408, #378, #412, #418): runs from its bank,
// paged in at the 0x4000 window by codeset_call_function(), called by
// smoke_checks() (game_functions.c).
//
// It calls a home function, which changes home data, as a codeset may on
// map S: the whole program is mapped while a bank is paged in (the screen is
// not: a codeset must not draw).  A codeset cannot call a home function by
// name (it is linked on its own, doc/design/CODESET-DESIGN.md): it finds its
// address in the home smoke_hooks (smoke_hooks.h).

#include <stdint.h>

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

#include "smoke_hooks.h"

// at the start of this codeset's bank (codeset_data.asm); init_codesets()
// points .game_state at the home game_state
extern struct codeset_assets_s all_codeset_assets;

void smoke_codeset_fn( void ) {
    struct smoke_hooks_s *h = ( struct smoke_hooks_s * ) all_codeset_assets.game_state->beeper_fx;

    h->home_fn();
    h->bank_seen[ 0 ] = *h->bank;
}

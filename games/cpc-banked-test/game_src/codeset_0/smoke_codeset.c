// cpc-banked-test, codeset 0 (#408, #378): runs from its bank, paged in at
// the 0x4000 window by codeset_call_function().
//
// It calls a home function and changes home data, as a codeset may on map S:
// the whole program is mapped while a bank is paged in.  A codeset cannot
// call a home function by name (it is linked on its own,
// doc/CODESET-DESIGN.md), so main() passes the function's address in
// game_state.beeper_fx, unused on the CPC.  The result goes to
// game_state.user_flags: the home function's value plus 2.

#include <stdint.h>

#include "features.h"

#include "rage1/codeset.h"
#include "rage1/game_state.h"

// at the start of this codeset's bank (codeset_data.asm); init_codesets()
// points .game_state at the home game_state
extern struct codeset_assets_s all_codeset_assets;

typedef uint8_t ( *home_function_t )( void );

void smoke_codeset_fn( void ) {
    struct game_state_s *gs = all_codeset_assets.game_state;
    gs->user_flags = ( ( home_function_t ) ( uint16_t ) gs->beeper_fx )() + 2;
}

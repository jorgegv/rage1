#include "rage1/btile.h"
#include "rage1/game_state.h"
#include "rage1/dataset.h"
#include "rage1/bullet.h"
#include "rage1/screen.h"
#include "rage1/memory.h"

#include "game_data.h"

#include "rage1/banked.h"

// B7 step 9.3: init_banked_code() sets up main_shared_data, which is ONLY read
// by engine code compiled as BANKED (-D_BANKED_CODE_BUILD, in a separate bank):
// on ZX 128, and on cpc-banked, whose banked code is in bank 4 (#413).
// (The dataset/codeset banking widenings live in map.c/memory.c.)
#if defined( BUILD_FEATURE_ZX_TARGET_128 ) || defined( BUILD_FEATURE_PLATFORM_CPC_BANKED )
void init_banked_code( void ) {
    struct main_shared_data_s data = {
        .game_state			= &game_state,
        .home_assets			= home_assets,
        .banked_assets			= banked_assets,
        .screen_pos_tile_type_data	= screen_pos_tile_type_data,
#ifdef BUILD_FEATURE_HERO_HAS_WEAPON
        .bullet_state_data		= bullet_state_data,
#endif
    };
    init_main_shared_data( &data );
}
#endif

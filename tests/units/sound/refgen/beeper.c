// Reference generator for the beeper variant (tests/units/sound/refgen.sh):
// the z88dk BeepFX player alone, interrupts disabled (bit_beepfx_di), on the
// effects the common Game.gdata binds: SOUND ITEM_GRABBED=BEEPFX_JUMP_2 (tag
// 1), GAME_WON=BEEPFX_SELECT_7 (tag 2), GAME_OVER=BEEPFX_JET_BURST (tag 4).

#include <stdint.h>
#include <sound/bit.h>

#include "refgen.h"

void main( void ) {
    rg_begin( 1 );
    bit_beepfx_di( BEEPFX_JUMP_2 );
    rg_end();
    rg_begin( 2 );
    bit_beepfx_di( BEEPFX_SELECT_7 );
    rg_end();
    rg_begin( 4 );
    bit_beepfx_di( BEEPFX_JET_BURST );
    rg_end();
    rg_done();
}

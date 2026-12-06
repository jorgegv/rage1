// Reference generator for the vortex2 variant (tests/units/sound/refgen.sh):
// the Vortex 2 player RAGE1 ships (engine/banked_code/128/vortex2-player_asm.inc)
// and the variant's PT3 songs, driven alone, without any RAGE1 code (see
// arkos2.c). Player API: engine/include/rage1/vortex2.h. refgen.sh links a
// copy of the player with its sections code_psg and data_psg renamed
// code_compiler and data_compiler (the z88dk crt places a section it does not
// know at address 0).

#include <stdint.h>
#include <intrinsic.h>

#include "refgen.h"

extern uint8_t tracker_song_game_song[], tracker_song_menu_song[];

extern void ay_vt2_init( uint8_t *song ) __z88dk_fastcall;
extern void ay_vt2_play( void );
extern void ay_vt2_start( void );
extern void ay_vt2_stop( void );

// the player trashes IX and IY (vortex2.h), which SDCC code needs kept
static void vt2_play( void ) __naked {
__asm
    push ix
    push iy
    call _ay_vt2_play
    pop iy
    pop ix
    ret
__endasm;
}

static void play( uint16_t n ) {
    while ( n-- ) {
        rg_tick();
        vt2_play();
    }
}

void main( void ) {
    intrinsic_di();

    // 1: game_song from its start (IN_GAME_SONG)
    rg_begin( 1 );
    ay_vt2_init( tracker_song_game_song );
    ay_vt2_start();
    play( SONG_TICKS + SECT_GAP );

    // 2: the music stopped (its own section: not part of section 1's ticks)
    rg_begin( 2 );
    ay_vt2_stop();

    // 3: menu_song from its start, the music stopped
    rg_begin( 3 );
    ay_vt2_init( tracker_song_menu_song );
    ay_vt2_start();
    play( SECT_TICKS + SECT_GAP );

    rg_done();
}

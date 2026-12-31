// Reference generator for the arkos2 variant (tests/units/sound/refgen.sh):
// the Arkos 2 player RAGE1 links, z88dk's (#398: asm_smc_PLY_AKG_* of its
// library), and the variant's songs and effects, driven alone, without any
// RAGE1 code: the player is called through its own register interface
// (PlayerAkg.asm, PlayerAkg_SoundEffects.asm), not through the C wrappers
// (ply_akg_*) RAGE1 calls.
// Each section begins with rg_begin( tag ); every player tick is preceded by
// rg_tick(); test.jds-style "AUD" lines are logged by refgen.jds.
//
// FX_CHANNEL and FX_VOLUME come from the variant's TRACKER line (refgen.sh;
// doc/design/DATAGEN.md: FX_VOLUME 0-16, low to high); the effect is played with the
// Arkos player API (PlayerAkg_SoundEffects.asm: A = effect number from 1,
// C = channel 0-2, B = inverted volume, 0 = full volume, 16 = no sound).

#include <stdint.h>
#include <intrinsic.h>

#include "refgen.h"

extern uint8_t tracker_song_game_song[], tracker_song_menu_song[];
extern void *all_sound_effects[];

// Init: HL = music address, A = subsong index
static void akg_init( void *song ) __z88dk_fastcall __naked {
    (void) song;
__asm
    EXTERN asm_smc_PLY_AKG_INIT
    xor a
    jp asm_smc_PLY_AKG_INIT
__endasm;
}

// InitSoundEffects: HL = address of the sound effects data
static void akg_initsoundeffects( void *effects ) __z88dk_fastcall __naked {
    (void) effects;
__asm
    EXTERN asm_smc_PLY_AKG_INITSOUNDEFFECTS
    jp asm_smc_PLY_AKG_INITSOUNDEFFECTS
__endasm;
}

// Play and Stop use IX and IY, which SDCC code needs kept
static void akg_play( void ) __naked {
__asm
    EXTERN asm_smc_PLY_AKG_PLAY
    push ix
    push iy
    call asm_smc_PLY_AKG_PLAY
    pop iy
    pop ix
    ret
__endasm;
}

static void akg_stop( void ) __naked {
__asm
    EXTERN asm_smc_PLY_AKG_STOP
    push ix
    push iy
    call asm_smc_PLY_AKG_STOP
    pop iy
    pop ix
    ret
__endasm;
}

// PlaySoundEffect: A = effect number (from 1), C = channel (0-2), B =
// inverted volume (0 = full volume, 16 = no sound)
static void akg_playsoundeffect( void ) __naked {
__asm
    EXTERN asm_smc_PLY_AKG_PLAYSOUNDEFFECT
    ld a,FX_DIRECT
    ld c,FX_CHANNEL
    ld b,16 - FX_VOLUME
    jp asm_smc_PLY_AKG_PLAYSOUNDEFFECT
__endasm;
}

static void play( uint16_t n ) {
    while ( n-- ) {
        rg_tick();
        akg_play();
    }
}

void main( void ) {
    intrinsic_di();
    akg_initsoundeffects( all_sound_effects );

    // 1: game_song from its start (IN_GAME_SONG)
    rg_begin( 1 );
    akg_init( tracker_song_game_song );
    play( SONG_TICKS + SECT_GAP );

    // 2: the music stopped (its own section: not part of section 1's ticks)
    rg_begin( 2 );
    akg_stop();

    // 3: menu_song from its start, the music stopped
    rg_begin( 3 );
    akg_init( tracker_song_menu_song );
    play( SECT_TICKS + SECT_GAP );

    // 4: game_song selected while menu_song plays: the playing song stops,
    // the new one starts from its beginning; effect FX_DIRECT after FX_AT
    // ticks
    rg_begin( 4 );
    akg_stop();
    akg_init( tracker_song_game_song );
    play( FX_AT );
    akg_playsoundeffect();
    play( SECT_TICKS - FX_AT + SECT_GAP );

    rg_done();
}

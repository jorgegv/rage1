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
// Amstrad CPC AY audio backend body — REAL Arkos2 bindings (Phase AU5 of
// doc/obsolete/multiplatform-plan/audio.md).
//
// This is the CPC counterpart of engine/banked_code/audio/audio_zx_ay_arkos2.c.
// The tracker_specific_* bodies are BYTE-FOR-BYTE the same ply_akg_* calls as
// the ZX path — the only platform difference is the PSG-output hardware, which
// is selected by the CPC player wrapper (audio_cpc_ay_arkos2_player_asm.inc ->
// PLY_AKG_HARDWARE_CPC) and lives entirely in the shared player asm.
//
// On ZX (128K) the generic tracker_* orchestration layer lives in the banked
// translation unit engine/banked_code/audio/audio_zx_ay.c. On CPC-flat there is
// no banking, so this single TU carries BOTH the generic tracker_* orchestration
// AND the Arkos2 tracker_specific_* bindings.
//
// Like audio_cpc_ay.c, this TU lives in engine/src/ (compiled by
// every build) and self-#ifdefs out to an EMPTY translation unit unless the CPC
// AY music backend is selected — so ZX builds stay byte-identical.
//

#include <stdint.h>

#include "features.h"

#ifdef BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY

#include "rage1/tracker.h"
#include "rage1/arkos2.h"
#include "rage1/game_state.h"
#include "rage1/audio_cpc_psg.h"
#include "rage1/interrupts.h"

#include "game_data.h"

// cpc-banked (#413): this file is banked code, in bank 4 with the songs, as
// on ZX 128 (Makefile-cpc-banked).  It reaches the game state through
// main_shared_data (banked.h), and it cannot reach interrupt_nesting_level,
// which is home data: it is called only through the banked-function
// trampolines, from main context with interrupts enabled, and they leave them
// enabled, so its PSG sequences disable them and enable them again.
#ifdef _BANKED_CODE_BUILD
#include "rage1/banked.h"
#define PSG_DI()	intrinsic_di()
#define PSG_EI()	intrinsic_ei()
#else
#define PSG_DI()	intrinsic_di_if_needed()
#define PSG_EI()	intrinsic_ei_if_needed()
#endif

// #360: with Vortex2 this file gives only the generic tracker_* layer below;
// the Vortex2 tracker_specific_* bindings and player are those of the ZX,
// engine/banked_code/audio/audio_zx_ay_vortex2.c, with the CPC PSG output.
#ifdef BUILD_FEATURE_AUDIO_MUSIC_ARKOS2

////////////////////////////////////////////////////////////////////////////////
// AU5-2.1: cold-boot PSG silence.
//
// On a cold CPC boot the PSG is in an undefined state and can leak white-noise
// / tone before the first song is selected. audio_music_init() (below) zeroes
// R7 (mixer: all tone+noise OFF when all bits set... actually R7=0 enables all
// channels) — see the note — and the amplitude registers R8/R9/R10 plus the
// envelope registers R11/R12/R13, so the PSG is silent until a song drives it.
//
// We write the registers through the 8255 PPI exactly like the AT2 player
// PLY_AKG_SENDPSGREGISTERS routine: port A (0xF4xx) = data, port C (0xF6xx) =
// PSG control function (0xF6C0 select-register via the Madram trick to avoid
// the tape relay, 0xF680 write-data, 0xF600 inactive).
//
// NOTE on R7 (mixer): the AY mixer bits are ACTIVE-LOW (bit set = channel
// muted). The intent of AU5-2.1 is no leakage. With the amplitude registers
// R8/R9/R10 forced to 0 the channels are silent regardless of the mixer, so
// the exact R7 value is not load-bearing for silence; we write 0 to all of
// R7..R13 as the spec asks, matching a known, defined PSG state.
//
// cpc_ay_write_reg( reg, value ) writes one AY register via the PPI; it lives
// in engine/src/audio_cpc_psg.c, shared with the CPC sound effects (#358).
////////////////////////////////////////////////////////////////////////////////

#endif // BUILD_FEATURE_AUDIO_MUSIC_ARKOS2

////////////////////////////////////////////////////////////////////////////////
// Generic tracker_* orchestration (CPC-flat copy of the platform-neutral body
// in engine/banked_code/audio/audio_zx_ay.c). Drives muted / current_song state
// on top of the tracker_specific_* bindings below.
////////////////////////////////////////////////////////////////////////////////

// muted flag - if 1, sound does not play
uint8_t muted;
uint8_t current_song = 255;	// invalid song

void init_tracker( void ) {
    tracker_specific_init();
    // tracker-independent initialization: sound muted, first song active
    muted = 1;
    tracker_select_song( 0 );
}

void tracker_select_song( uint8_t song_id ) {
    // do nothing if the required song is already the current one
    if ( current_song == song_id )
        return;
    current_song = song_id;

    uint8_t was_muted = muted;
    tracker_stop();
    tracker_specific_select_song( song_id );
    if ( ! was_muted )
        tracker_start();
}

void tracker_start( void ) {
    muted = 0;
    tracker_specific_start();
}

void tracker_stop( void ) {
    muted = 1;
    tracker_specific_stop();
}

void tracker_rewind( void ) {
    uint8_t was_muted = muted;
    tracker_stop();
    tracker_specific_rewind();
    if ( ! was_muted )
        tracker_start();
}

#if defined( _BANKED_CODE_BUILD ) && defined( BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND )
// cpc6128 with SOUND events (#429): the music tick also plays the frame of
// the sound effect, after the music, with the effect code in this same bank
// 4: one bank switch per tick for both (interrupts.c does not call it then)
void audio_cpc_sfx_tick( void );

void tracker_do_periodic_tasks( void ) {
    if ( ! muted )
        tracker_specific_do_periodic_tasks();
    audio_cpc_sfx_tick();
}
#else
void tracker_do_periodic_tasks( void ) {
    // return immediately if we are muted
    if ( muted ) return;
    tracker_specific_do_periodic_tasks();
}
#endif

#ifdef BUILD_FEATURE_AUDIO_MUSIC_ARKOS2

////////////////////////////////////////////////////////////////////////////////
// Arkos2 tracker_specific_* bindings — IDENTICAL ply_akg_* calls to the ZX
// path (engine/banked_code/audio/audio_zx_ay_arkos2.c). The platform-specific
// player asm (CPC variant) provides these symbols.
////////////////////////////////////////////////////////////////////////////////

// The PSG writes below run in main context, but the 50 Hz ISR writes the PSG
// too (the SOUND effects, #358): a tick inside a select/write sequence would
// leave the PSG with another register selected, and the rest of the sequence
// would go to the wrong registers. So every main-context PSG sequence runs
// with interrupts disabled.

void tracker_specific_init( void ) {
    // AU5-2.1: silence the PSG on cold boot before any song selection.
    // Zero the mixer/amplitude/envelope registers R7..R13.
    PSG_DI();
    cpc_ay_write_reg(  7, 0 );      // mixer
    cpc_ay_write_reg(  8, 0 );      // amplitude A
    cpc_ay_write_reg(  9, 0 );      // amplitude B
    cpc_ay_write_reg( 10, 0 );      // amplitude C
    cpc_ay_write_reg( 11, 0 );      // envelope period (fine)
    cpc_ay_write_reg( 12, 0 );      // envelope period (coarse)
    cpc_ay_write_reg( 13, 0 );      // envelope shape
    PSG_EI();
}

void tracker_specific_select_song( uint8_t song_id ) {
    ply_akg_init( all_songs[ song_id ], DEFAULT_SUBSONG );
}

void tracker_specific_start( void ) {
    // no special code for Arkos2
}

void tracker_specific_stop( void ) {
    // ply_akg_stop sends all the PSG registers (see above)
    PSG_DI();
    ply_akg_stop();
    PSG_EI();
}

void tracker_specific_rewind( void ) {
    ply_akg_init( all_songs[ current_song ], DEFAULT_SUBSONG );
}

void tracker_specific_do_periodic_tasks( void ) {
    // #421: the player uses SP as a data pointer (ld sp,hl / pop) while it
    // reads the song.  The CPC runs the 50 Hz tick, which calls this, with
    // interrupts enabled, and a 300 Hz interrupt taken there would push its
    // return address into the song or the player tables.  So the play call
    // runs with interrupts disabled.  PSG_EI() puts them back: by the nesting
    // level on cpc-flat; with a plain ei on cpc-banked, where the only
    // caller, the 50 Hz tick (through its trampoline), has them enabled.
    // The player itself is left as it is (#398 replaces it with z88dk's).
    PSG_DI();
    ply_akg_play();
    PSG_EI();
}

#ifdef BUILD_FEATURE_AUDIO_SFX_TRACKER

/////////////////////////////////////
// Tracker sound effects functions
/////////////////////////////////////

// Generic SFX orchestration (CPC-flat copy of audio_zx_ay.c).

void init_tracker_sound_effects( void ) {
    tracker_specific_init_sound_effects();
}

void tracker_play_fx( uint8_t effect_id ) {
    tracker_specific_play_fx( effect_id );
}

void tracker_play_pending_fx( void ) {
    tracker_specific_play_fx( game_state.tracker_fx );
}

void tracker_request_fx( uint16_t fxid ) {
    game_state.tracker_fx = fxid;
    SET_LOOP_FLAG( F_LOOP_PLAY_TRACKER_FX );
}

// Arkos2 SFX bindings — identical ply_akg_* calls to the ZX path.

void tracker_specific_init_sound_effects( void ) {
    ply_akg_initsoundeffects( all_sound_effects );
}

void tracker_specific_play_fx( uint8_t effect_id ) {
    // ignore if invalid effect id > TRACKER_SOUNDFX_NUM_EFFECTS (NOT zero-based!)
    if ( ( ! effect_id ) || ( effect_id > TRACKER_SOUNDFX_NUM_EFFECTS ) )
        return;
    // volume in arkos fx player is inverted: 0 -> max, 16 -> mute
    ply_akg_playsoundeffect( effect_id, TRACKER_SOUNDFX_CHANNEL, 16 - TRACKER_SOUNDFX_VOLUME );
}

#endif // BUILD_FEATURE_AUDIO_SFX_TRACKER

////////////////////////////////////////////////////////////////////////////////
// Include the asm player (CPC variant). The wrapper sets PLY_AKG_HARDWARE_CPC
// and pulls in the shared C stubs + the shared player asm. Gated the same way
// as the ZX path (BUILD_FEATURE_AUDIO_SFX_TRACKER guards the stubs that expose
// the sound-effect entry points); on a music-only CPC build the stubs/player
// are still required, so the include is OUTSIDE the SFX guard (unlike the ZX
// file, whose 128K banking layout placed it inside). The player asm has no SFX
// dependency at assembly time.
////////////////////////////////////////////////////////////////////////////////

void cpc_arkos2_wrapper( void ) __naked {
__asm
    include "engine/banked_code/audio/audio_cpc_ay_arkos2_player_asm.inc"
__endasm;
}

#endif // BUILD_FEATURE_AUDIO_MUSIC_ARKOS2

#endif // BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY

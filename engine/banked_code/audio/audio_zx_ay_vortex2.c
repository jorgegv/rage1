////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#include <stdint.h>

#include "features.h"

#include "rage1/tracker.h"
#include "rage1/banked.h"
#include "rage1/interrupts.h"

#include "game_data.h"

#ifdef BUILD_FEATURE_AUDIO_MUSIC_VORTEX2

#include "rage1/vortex2.h"

// On the CPC the 50 Hz ISR writes the PSG too (the SOUND effects, #358): a
// tick inside a main-context register send (ay_vt2_init and ay_vt2_stop end
// in one) would leave another register selected, so those calls run with
// interrupts disabled there. Nothing changes on ZX.
#ifdef BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY
#define PSG_SEND_BEGIN()	intrinsic_di_if_needed()
#define PSG_SEND_END()		intrinsic_ei_if_needed()
#else
#define PSG_SEND_BEGIN()
#define PSG_SEND_END()
#endif

void tracker_specific_init( void ) {
    // no special code for Vortex2
}

void tracker_specific_select_song( uint8_t song_id ) {
    PSG_SEND_BEGIN();
    ay_vt2_init( all_songs[ song_id ] );
    PSG_SEND_END();
}

void tracker_specific_start( void ) {
    ay_vt2_start();
}

void tracker_specific_stop( void ) {
    PSG_SEND_BEGIN();
    ay_vt2_stop();
    PSG_SEND_END();
}

void tracker_specific_rewind( void ) {
    PSG_SEND_BEGIN();
    ay_vt2_init( all_songs[ current_song ] );
    PSG_SEND_END();
}

void tracker_specific_do_periodic_tasks( void ) {
    ay_vt2_play();
}

// we need to do the following because Vortex is not supported by Z88DK when
// compiling for NEWLIB

// include the asm player; on CPC with the PSG output through the PPI (#360)
void vortex2_wrapper( void ) __naked {
__asm
#ifdef BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY
    defc VT2_HARDWARE_CPC = 1
#endif
    include "engine/banked_code/128/vortex2-player_asm.inc"
__endasm;
}

/////////////////////////////////////
// Tracker sound effects functions
/////////////////////////////////////

// Vortex2 does not support sound fx

#ifdef BUILD_FEATURE_AUDIO_SFX_TRACKER
  #error Vortex2 does not support Sound FX!
#endif

#endif // BUILD_FEATURE_AUDIO_MUSIC_VORTEX2


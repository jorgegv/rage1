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
// On cpc-banked this file is banked code, in bank 4 (#414), as the Arkos2
// bindings (audio_cpc_ay_arkos2.c, #413): it cannot reach
// interrupt_nesting_level, which is home data. Those calls come only through
// the banked-function trampolines, from main context with interrupts enabled
// (the ISR music tick reaches only tracker_specific_do_periodic_tasks), and
// the trampolines leave them enabled, so a plain di/ei is enough there.
#ifdef BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY
#ifdef _BANKED_CODE_BUILD
#define PSG_SEND_BEGIN()	intrinsic_di()
#define PSG_SEND_END()		intrinsic_ei()
#else
#define PSG_SEND_BEGIN()	intrinsic_di_if_needed()
#define PSG_SEND_END()		intrinsic_ei_if_needed()
#endif
#else
#define PSG_SEND_BEGIN()
#define PSG_SEND_END()
#endif

// Packed songs (TRACKER_SONG with ADDRESS, #517): the ZX0 stream is here, in
// the bank, and the song is unpacked to its address, in the dataset buffer,
// each time it is selected or rewound (muted then: the ISR is not reading it)
#ifdef BUILD_FEATURE_TRACKER_PACKED_SONGS
#include <compress/zx0.h>
#include "rage1/dataset.h"

// the end of the dataset buffer, as the Makefiles' DATASET_MAXSIZE
#ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
#include "jsp_config.h"
#define PACKED_SONGS_LIMIT	JSP_CPC_DATA_START
#else
#define PACKED_SONGS_LIMIT	( BANKED_DATASET_BASE_ADDRESS + BUILD_MAX_DATASET_SIZE )
#endif

#if TRACKER_PACKED_SONGS_START < BANKED_DATASET_BASE_ADDRESS
#error TRACKER_SONG: a packed song starts below the dataset buffer, use a higher ADDRESS
#endif
#if TRACKER_PACKED_SONGS_END > PACKED_SONGS_LIMIT
#error TRACKER_SONG: a packed song ends above the dataset buffer, use a lower ADDRESS
#endif

static void unpack_song( uint8_t song_id ) {
    if ( all_packed_songs[ song_id ] )
        dzx0_standard( all_packed_songs[ song_id ], all_songs[ song_id ] );
}
#else
#define unpack_song( song_id )
#endif

void tracker_specific_init( void ) {
    // no special code for Vortex2
}

void tracker_specific_select_song( uint8_t song_id ) {
    unpack_song( song_id );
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
    unpack_song( current_song );
    PSG_SEND_BEGIN();
    ay_vt2_init( all_songs[ current_song ] );
    PSG_SEND_END();
}

void tracker_specific_do_periodic_tasks( void ) {
    // #421: the player uses SP as a data pointer (ld sp,hl / pop) while it
    // reads the song, and the CPC runs the 50 Hz tick, which calls this,
    // with interrupts enabled: an interrupt there would push its return
    // address into the song.  So on the CPC the play call runs with them
    // disabled (the only caller, the tick, has them enabled; on cpc-flat the
    // nesting level puts them back as found).  On ZX the ISR runs with
    // interrupts disabled, and nothing changes.
    PSG_SEND_BEGIN();
    ay_vt2_play();
    PSG_SEND_END();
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


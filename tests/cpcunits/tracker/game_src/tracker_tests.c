////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// CPC tier U program "tracker" (doc/testing/TEST-PLAN.md §6a.4), run under
// z88dk-ticks with an interrupt every 13312 T-states (6 per CPC frame): the
// music tick of the CPC AY backend (tracker_do_periodic_tasks(),
// engine/src/audio_cpc_ay_arkos2.c and engine/banked_code/audio/
// audio_zx_ay_vortex2.c) with the Arkos2 player (variant arkos2) and the
// Vortex2 one (variant vortex2).  Both players use SP as a data pointer
// (ld sp,hl / pop) while they read the song; an interrupt taken then pushes
// its return address into the song (#421).  The tick disables interrupts
// around the player call and restores them after it.
//
// The cases run in USER_INIT, after init_program() (interrupts on); the
// program ends at the second game-loop iteration (rt_done).

#include <stdint.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/interrupts.h"
#include "rage1/tracker.h"

#include "rt.h"
#include "test_variant.h"

// the song bytes checked: the whole song (arkos2: music1.asm assembles to
// 2910 bytes; vortex2: music1.pt3, included as it is, 1646 bytes)
#ifdef TEST_VARIANT_arkos2
#define SONG_CHECK_BYTES	2910
#endif
#ifdef TEST_VARIANT_vortex2
#define SONG_CHECK_BYTES	1646
#endif

// player ticks in UC-tracker-01
#define PLAY_CALLS		3000

// 1 if interrupts are enabled: IFF2, read by LD A,I
static uint8_t ints_enabled( void ) __naked {
__asm
    ld      a, i
    ld      l, 0
    jp      po, tracker_tests_ints_off
    inc     l
tracker_tests_ints_off:
    ret
__endasm;
}

static uint16_t song_sum( void ) {
    uint8_t *p = all_songs[ 0 ];
    uint16_t s = 0;
    uint16_t i;
    for ( i = 0; i < SONG_CHECK_BYTES; i++ )
        s = ( ( s << 1 ) | ( s >> 15 ) ) ^ *p++;
    return s;
}

static uint8_t saved_periodic;
static uint16_t sum0;
static uint32_t t0;

////////////////////////////////////////////////////////////////////////////////
// UC-tracker-01: PLAY_CALLS music ticks from main context with interrupts
// on (the 50 Hz tick of the handler does not play meanwhile): interrupts
// are taken between the ticks (the 50 Hz timer advances; z88dk-ticks drops
// an interrupt raised while they are off, so with the guard only a few
// frame ticks pass, without it 18 to 65), the song bytes stay as they
// were, and interrupts are on again after each tick with the nesting level
// back at 0.
////////////////////////////////////////////////////////////////////////////////

static void case_tracker_01( void ) {
    uint16_t i;

    rt_case_begin( "UC-tracker-01" );

    intrinsic_di();
    saved_periodic = periodic_tasks_enabled;
    periodic_tasks_enabled = 0;
    intrinsic_ei();

    tracker_start();
    sum0 = song_sum();
    t0 = current_time.ticks;
    for ( i = 0; i < PLAY_CALLS; i++ )
        tracker_do_periodic_tasks();
    // the frame ticks taken during the loop, in the output (EV 1 <n>)
    rt_event( 1, (uint8_t) ( current_time.ticks - t0 ) );
    rt_check( current_time.ticks != t0, 1 );
    rt_check_eq16( song_sum(), sum0, 2 );
    rt_check( ints_enabled(), 3 );
    rt_check_eq16( interrupt_nesting_level, 0, 4 );

    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// UC-tracker-02: a music tick called with interrupts off leaves them off
// (and the nesting level as it was); called with them on, leaves them on.
////////////////////////////////////////////////////////////////////////////////

static void case_tracker_02( void ) {
    rt_case_begin( "UC-tracker-02" );

    intrinsic_di_if_needed();
    tracker_do_periodic_tasks();
    rt_check( ! ints_enabled(), 1 );
    rt_check_eq16( interrupt_nesting_level, 1, 2 );
    intrinsic_ei_if_needed();

    tracker_do_periodic_tasks();
    rt_check( ints_enabled(), 3 );
    rt_check_eq16( interrupt_nesting_level, 0, 4 );

    tracker_stop();
    intrinsic_di();
    periodic_tasks_enabled = saved_periodic;
    intrinsic_ei();

    rt_case_end();
}

void tracker_user_init( void ) {
    case_tracker_01();
    case_tracker_02();
}

static uint8_t loops;

void tracker_user_game_loop( void ) {
    if ( ++loops == 2 )
        rt_done();
}

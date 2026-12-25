////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "sound" (doc/testing/TEST-PLAN.md 6.14).
//
// The guest plays the sounds; the test script logs each audio section
// ("AUD" lines: anchors, player ticks, interrupts) and JNEXT the audio writes
// (audio.csv); postcheck.pl compares them with the references made by the
// reference generators (refgen/: the same players and songs without RAGE1).
//
// Variant beeper (the sounds of the common Game.gdata), from the
// USER_GAME_LOOP hook, one step per iteration; snd_tag names the section
// test.jds logs at bit_beepfx_fastcall:
//   1  PLAY_SOUND SOUND_ITEM_GRABBED by a rule (U-sound-01, -07)
//   2  beeper_play_fx( SOUND_GAME_WON ) from this code (U-sound-02, -07)
//   3  PLAY_SOUND SOUND_GAME_WON by a rule (U-sound-02, -07)
//   4  U-sound-03: SOUND_GAME_OVER played back to back within one iteration
//      for at least 3 seconds (-07 too). The ISR keeps counting time during
//      the effects, but game_time moves at most once per iteration, so it
//      falls behind by the time the effects took, less one second: the drift
//      the owner calls intended (TEST-PLAN.md 13 Q6c). The check is on the
//      game_time step across that one iteration, which is 1 whether the
//      timer counts seconds or (z88dk bug #199, host builds) iterations.
//
// Variants arkos2 and vortex2, from USER_GAME_INIT (no game loop runs while
// it waits; every HALT is one interrupt, one player tick); test.jds begins a
// section at the engine's tracker_start (1) and at rt_mark( n ):
//   1  the engine starts IN_GAME_SONG; SONG_TICKS ticks of it (U-sound-04/05;
//      U-sound-06 measures the ISR over them)
//   2  tracker_stop(): silence for STOP_TICKS ticks
//   3  tracker_select_song( menu_song ) while stopped, tracker_start()
//   4  (arkos2) tracker_select_song( game_song ) while playing, effect
//      FX_DIRECT after FX_AT ticks
// then, from the game loop, a TRACKER_PLAY_FX rule: arkos2 plays effect
// FX_RULE; vortex2 fires it during section 3, after FX_AT ticks (no sound
// effects: a no-op).
//
// Variant vortex2_packed is vortex2 with menu_song packed (TRACKER_SONG
// ADDRESS, #517). Unpacking takes some ticks, so menu_song is selected before
// section 3, which only starts it; U-sound-08 checks there that selecting it
// again and rewinding it unpack it again after its memory was overwritten.
// Section 3 then plays what the rewind unpacked. After it the game ends, the
// intro leaves menu_song playing and a new game starts: U-sound-09 (test.jds)
// checks that its first dataset is unpacked with the player stopped.
//
// Expected values come from the game data (common Game.gdata SOUND lines,
// the variants' TRACKER lines and rules) and the players' documentation,
// through the references; nothing is taken from the engine under test.

#include <stdint.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/interrupts.h"
#include "rage1/beeper.h"
#include "rage1/tracker.h"
#include "rage1/memory.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"
#include "sound_ref.h"

static uint8_t phase;

static uint16_t ticks( void ) {
    uint16_t t;
    intrinsic_di();
    t = current_time.ticks;
    intrinsic_ei();
    return t;
}

////////////////////////////////////////////////////////////////////////////////
// variant beeper
////////////////////////////////////////////////////////////////////////////////

#ifdef TEST_VARIANT_beeper

uint8_t snd_tag;		// section tag, read by test.jds

static uint16_t t0, el;
static uint8_t gt0, n03;

void snd_user_game_init( void ) {
}

void snd_user_game_loop( void ) {
    uint8_t d;

    switch ( phase++ ) {
        case 0:
            // the rule runs in the next iteration; the effect is played at
            // the end of it (check_loop_flags)
            snd_tag = 1;
            all_flow_vars[ 0 ] = 1;
            break;
        case 2:
            snd_tag = 2;
            beeper_play_fx( SOUND_GAME_WON );
            snd_tag = 3;
            all_flow_vars[ 0 ] = 2;
            break;
        case 4:
            snd_tag = 4;
            gt0 = game_state.game_time;
            t0 = ticks();
            n03 = 0;
            // at least 3 seconds (150 ticks); bounded by a count in case
            // time stops during the effects
            while ( ( el = ticks() - t0 ) < 150 && n03 < 40 ) {
                beeper_play_fx( SOUND_GAME_OVER );
                n03++;
            }
            snd_tag = 0;
            break;
        case 5:
            d = game_state.game_time - gt0;
            rt_case_begin( "U-sound-03" );
            // the effects took 3 s or more, with the ISR counting time
            rt_check_eq16( el >= 150 ? 1 : el, 1, 1 );
            // game_time moved by 1 across them (tolerance +1)
            rt_check_eq16( ( d >= 1 && d <= 2 ) ? 1 : d, 1, 2 );
            rt_case_end();
            rt_done();
            break;
        default:
            break;
    }
}

#endif // TEST_VARIANT_beeper

////////////////////////////////////////////////////////////////////////////////
// variants arkos2 and vortex2
////////////////////////////////////////////////////////////////////////////////

#ifdef BUILD_FEATURE_TRACKER

const uint16_t snd_song_ticks = SONG_TICKS;	// read by test.jds (U-sound-06)

static uint16_t t0;

static void halts( uint16_t n ) __z88dk_fastcall {
    while ( n-- )
        intrinsic_halt();
}

#ifdef TEST_VARIANT_vortex2_packed
// the memory of the packed song (generated game_data.h), added up, then
// overwritten
static uint16_t sum_and_trash( void ) {
    uint8_t *p = ( uint8_t * ) TRACKER_PACKED_SONGS_START;
    uint16_t sum = 0;
    while ( p != ( uint8_t * ) TRACKER_PACKED_SONGS_END ) {
        sum = ( sum << 1 ) + ( sum >> 15 ) + *p;
        *p++ = 0x55;
    }
    return sum;
}

static void check_packed_song( void ) {
    uint16_t first, trashed;

    tracker_select_song( TRACKER_SONG_MENU_SONG );
    first = sum_and_trash();
    trashed = sum_and_trash();
    rt_case_begin( "U-sound-08" );
    // the memory held a song, and now it does not
    rt_check( first != trashed, 1 );
    // the current song, selected again
    tracker_select_song( TRACKER_SONG_MENU_SONG );
    rt_check_eq16( sum_and_trash(), first, 2 );
    // and rewound (twice: the last one is played)
    tracker_rewind();
    rt_check_eq16( sum_and_trash(), first, 3 );
    tracker_rewind();
    rt_case_end();
    halts( 1 );
}
#endif

#ifdef TEST_VARIANT_vortex2_packed
// the second game (U-sound-09) starts with a packed song playing
void snd_intro( void ) {
    if ( phase ) {
        tracker_select_song( TRACKER_SONG_MENU_SONG );
        tracker_start();
    }
}
#endif

void snd_user_game_init( void ) {
#ifdef TEST_VARIANT_vortex2_packed
    if ( phase )
        rt_done();
#endif

    // each section lasts SECT_GAP ticks more than are compared, as in the
    // reference generator: the player keeps some state (the envelope
    // period) across a song change, so both must play a song as long. Every
    // call below comes right after an interrupt (the end of halts()), far
    // from the next one.

    // 1: the engine has just started IN_GAME_SONG
    halts( SONG_TICKS + SECT_GAP );

    // 2: stop
    rt_mark( 2 );
    tracker_stop();
    halts( STOP_TICKS + SECT_GAP );

    // 3: select menu_song while stopped, start
#ifdef TEST_VARIANT_vortex2_packed
    check_packed_song();
    rt_mark( 3 );
#else
    rt_mark( 3 );
    tracker_select_song( TRACKER_SONG_MENU_SONG );
#endif
    tracker_start();

#ifdef TEST_VARIANT_arkos2
    halts( SECT_TICKS + SECT_GAP );

    // 4: select game_song while playing, an effect after FX_AT ticks
    rt_mark( 4 );
    tracker_select_song( TRACKER_SONG_GAME_SONG );
    halts( FX_AT );
    tracker_play_fx( FX_DIRECT );
    halts( SECT_TICKS - FX_AT + SECT_GAP );
#else
    // the rule fires after FX_AT ticks of section 3, inside the compared ticks
    halts( FX_AT );
#endif

    // the TRACKER_PLAY_FX rule (vortex2: still in section 3)
    all_flow_vars[ 0 ] = 1;
    t0 = ticks();
}

void snd_user_game_loop( void ) {
    // the rule has run (it clears the var), and section 3 is over
    if ( phase || all_flow_vars[ 0 ] || ( uint16_t ) ( ticks() - t0 ) < SECT_TICKS + SECT_GAP )
        return;
    phase = 1;
#ifdef TEST_VARIANT_vortex2_packed
    SET_GAME_FLAG( F_GAME_OVER );
#else
    rt_done();
#endif
}

#endif // BUILD_FEATURE_TRACKER

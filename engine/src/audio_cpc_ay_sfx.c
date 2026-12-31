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
// Amstrad CPC: AY sound effects for the SOUND events (#358).
//
// On ZX a SOUND event is a beeper effect (z88dk BEEPFX_*). The CPC has no
// beeper: datagen maps each SOUND event to one of the built-in AY effects
// below, by the game's CPC_SOUND_MAP or, without one, by the kind of BEEPFX the
// event names (doc/design/DATAGEN.md, CPC_SOUND_MAP). SOUND_<EVENT> is then a pointer to
// the effect, and the engine's audio_sfx_beeper_request/play() calls (flow
// PLAY_SOUND, game code) start it here.
//
// The effect plays on AY channel C, one frame per 50 Hz tick
// (do_periodic_isr_tasks); it does not block the game as the beeper does. A
// new effect replaces the one playing. With Arkos2 music, the effect runs after
// the music tick: it takes channel C (and the noise period, when it uses
// noise) while it plays, and keeps the mixer bits of channels A and B that the
// music has just written.
//
// Effect: 8 bytes
//   0-1  tone period, 12 bits (AY clock 1 MHz on the CPC: 62500 / period Hz)
//   2-3  signed period change per frame
//   4    noise period 1-31, 0 = no noise
//   5    1 = tone on, 0 = tone off
//   6    low nibble: start volume 0-15; high nibble: frames per volume step
//        down (0 = constant volume)
//   7    length in frames
//
// The names (lowercase after audio_cpc_sfx_) are the values CPC_SOUND_MAP takes;
// lib/RAGE/Datagen/GameConfig.pm lists the same names.
//
// cpc6128 (#429): this file is banked code, in bank 4 with the tracker
// (Makefile-cpc-banked), and the effects are there too. Home code calls
// audio_cpc_sfx_play() through the banked-function trampolines
// (etc/rage1-config.yml), and SOUND_<EVENT> is the index of the effect in
// audio_cpc_sfx_table, in the order of GameConfig.pm's list. The 50 Hz tick
// calls audio_cpc_sfx_tick() through them too, or, with music, the music tick
// calls it in bank 4 (tracker_do_periodic_tasks, audio_cpc_ay_arkos2.c), so
// the tick pages bank 4 in once for both. Neither function enables or disables interrupts: the tick runs in the
// ISR, and play writes no PSG register.
//

#include <stdint.h>

#include "features.h"

#ifdef BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND

#include "rage1/audio_cpc_psg.h"

#define SFX_PERIOD(p)		( (p) & 0xff ), ( ( (p) >> 8 ) & 0xff )
#define SFX_VOLUME(v,d)		( (v) | ( (d) << 4 ) )

//                                          period          change/frame      noise tone volume,decay   frames
const uint8_t audio_cpc_sfx_shot[ 8 ]  = { SFX_PERIOD( 0x060 ), SFX_PERIOD( 0x030 ),  6, 1, SFX_VOLUME( 15, 1 ), 12 };
const uint8_t audio_cpc_sfx_hit[ 8 ]   = { SFX_PERIOD( 0x000 ), SFX_PERIOD( 0x000 ), 12, 0, SFX_VOLUME( 15, 1 ), 10 };
const uint8_t audio_cpc_sfx_boom[ 8 ]  = { SFX_PERIOD( 0x000 ), SFX_PERIOD( 0x000 ), 31, 0, SFX_VOLUME( 15, 2 ), 30 };
const uint8_t audio_cpc_sfx_jump[ 8 ]  = { SFX_PERIOD( 0x180 ), SFX_PERIOD( -0x14 ),  0, 1, SFX_VOLUME( 13, 2 ), 14 };
const uint8_t audio_cpc_sfx_item[ 8 ]  = { SFX_PERIOD( 0x080 ), SFX_PERIOD( -0x06 ),  0, 1, SFX_VOLUME( 14, 2 ), 10 };
const uint8_t audio_cpc_sfx_beep[ 8 ]  = { SFX_PERIOD( 0x0a0 ), SFX_PERIOD( 0x000 ),  0, 1, SFX_VOLUME( 13, 0 ),  4 };
const uint8_t audio_cpc_sfx_nope[ 8 ]  = { SFX_PERIOD( 0x280 ), SFX_PERIOD( 0x018 ),  0, 1, SFX_VOLUME( 14, 3 ), 18 };
const uint8_t audio_cpc_sfx_alarm[ 8 ] = { SFX_PERIOD( 0x060 ), SFX_PERIOD( 0x008 ),  0, 1, SFX_VOLUME( 14, 0 ), 20 };

#ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
// the effects by index (SOUND_<EVENT>): the order of @cpc_sound_effects in
// lib/RAGE/Datagen/GameConfig.pm
static const uint8_t * const audio_cpc_sfx_table[] = {
    audio_cpc_sfx_shot, audio_cpc_sfx_hit, audio_cpc_sfx_boom, audio_cpc_sfx_jump,
    audio_cpc_sfx_item, audio_cpc_sfx_beep, audio_cpc_sfx_nope, audio_cpc_sfx_alarm,
};
#endif

// state of the effect playing; sfx_frames == 0: none
static uint16_t sfx_period;
static int16_t sfx_change;
static uint8_t sfx_noise;
static uint8_t sfx_tone;
static uint8_t sfx_volume;
static uint8_t sfx_decay;
static uint8_t sfx_decay_count;
static uint8_t sfx_frames;
static uint8_t sfx_active;

#ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
// called through memory_call_banked_function_a16(): no fastcall
void audio_cpc_sfx_play( uint16_t sfx ) {
    const uint8_t *fx = audio_cpc_sfx_table[ sfx ];
#else
void audio_cpc_sfx_play( const void *sfx ) __z88dk_fastcall {
    const uint8_t *fx = sfx;
#endif
    // the ISR tick does nothing while sfx_active is 0: clear it first, set it
    // last (one byte write each), so the tick never sees a half-written effect
    sfx_active = 0;
    sfx_period = fx[0] | ( fx[1] << 8 );
    sfx_change = fx[2] | ( fx[3] << 8 );
    sfx_noise = fx[4];
    sfx_tone = fx[5];
    sfx_volume = fx[6] & 0x0f;
    sfx_decay = fx[6] >> 4;
    sfx_decay_count = 0;
    sfx_frames = fx[7];
    sfx_active = 1;
}

// 50 Hz, from do_periodic_isr_tasks, after the music tick
void audio_cpc_sfx_tick( void ) {
    uint8_t mixer;

    if ( ! sfx_active )
        return;

    if ( ! sfx_frames ) {
        sfx_active = 0;
        // silence channel C (music playing writes it again on its next tick)
        cpc_ay_write_reg( 10, 0 );
        return;
    }

    // mixer (R7): a bit set turns a tone/noise off; bits 6-7 stay 0 (on the
    // CPC, bit 6 = 0 keeps the PSG port as the keyboard input)
#ifdef BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY
    mixer = cpc_ay_read_reg( 7 ) & 0x1b;	// channels A and B as the music left them
#else
    mixer = 0x1b;				// channels A and B off
#endif
    if ( ! sfx_tone )
        mixer |= 0x04;
    if ( sfx_noise )
        cpc_ay_write_reg( 6, sfx_noise );
    else
        mixer |= 0x20;

    cpc_ay_write_reg( 4, sfx_period & 0xff );
    cpc_ay_write_reg( 5, ( sfx_period >> 8 ) & 0x0f );
    cpc_ay_write_reg( 7, mixer );
    cpc_ay_write_reg( 10, sfx_volume );

    // next frame
    sfx_period += sfx_change;
    if ( sfx_decay && ( ++sfx_decay_count == sfx_decay ) ) {
        sfx_decay_count = 0;
        if ( sfx_volume )
            sfx_volume--;
    }
    sfx_frames--;
}

#endif // BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND

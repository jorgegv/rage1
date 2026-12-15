////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#ifndef _AUDIO_ZX_AY_H
#define _AUDIO_ZX_AY_H

// Phase AU2 (cross-platform plan, doc/multiplatform-plan/audio.md):
// ZX128 AY backend HAL header (Arkos2 or Vortex2 dispatcher).
//
// AU2-1 carves the file shape and exposes the audio_sfx_tracker_t
// type. AU2-2 fills in the redirect aliases over the existing
// tracker_* symbols. No new translation unit is introduced; ZX
// builds stay byte-identical.
//
// The aliases are macros, not static-inline functions: SDCC emits the
// body of every static-inline function into every file that includes
// this header, referenced or not, so inline aliases add code to the ZX
// binary. A macro maps the HAL name straight to the tracker_* call
// (a banked call on 128K, via banked_function_defs.h).
//
// The old tracker_* names remain valid and supported indefinitely
// (per README §5.6 — permanent silent aliases). New code is
// encouraged to use the audio_* names; external games that still
// call tracker_* keep working forever.

#include <stdint.h>

#include "features.h"
// memory.h must be included before tracker.h so that, on 128K builds, the
// banked-call macros (banked_function_defs.h) are defined where the aliases
// below are used — they must expand to banked calls, not direct calls to
// symbols that only exist inside the banked code.
#include "rage1/memory.h"
#include "rage1/tracker.h"

// SFX index type (0 .. TRACKER_SOUNDFX_NUM_EFFECTS-1). For the
// Vortex2 backend variant, the type is present but the player
// itself does not support SFX, so audio_sfx_tracker_play /
// audio_sfx_tracker_request become no-ops at the backend level.
typedef uint8_t audio_sfx_tracker_t;

////////////////////////////////////////////////////////
// HAL contract — Music ops (AU2-2 aliases)
////////////////////////////////////////////////////////

// audio_music_init() — initialise the AY music backend.
#define audio_music_init()			init_tracker()

// audio_music_select_song(song_id) — pick the active song.
#define audio_music_select_song( song_id )	tracker_select_song( song_id )

// audio_music_start() — start playback of the selected song.
#define audio_music_start()			tracker_start()

// audio_music_stop() — stop playback.
#define audio_music_stop()			tracker_stop()

// audio_music_rewind() — rewind the active song to the start.
#define audio_music_rewind()			tracker_rewind()

// audio_music_tick() — ISR-time per-frame service tick.
#define audio_music_tick()			tracker_do_periodic_tasks()

// audio_music_set_volume(vol) — AU5-4. The Arkos2 AKG player (and the Vortex2
// player) expose NO fade / master-volume primitive in RAGE1's integration, so
// this is a documented no-op on the ZX AY backend, matching the CPC AY backend
// (audio_cpc_ay.h).
//
// A macro like the other aliases: it expands to nothing and emits no symbol.
#define audio_music_set_volume( vol )	( (void)( vol ) )

////////////////////////////////////////////////////////
// HAL contract — SFX ops (AY tracker channel)
////////////////////////////////////////////////////////

// The underlying tracker SFX symbols (init_tracker_sound_effects,
// tracker_request_fx, tracker_play_fx, tracker_play_pending_fx) only
// exist when the build configures an AY SFX channel (TRACKER ... FX_CHANNEL,
// i.e. BUILD_FEATURE_AUDIO_SFX_TRACKER), so these aliases are gated to match.
#ifdef BUILD_FEATURE_AUDIO_SFX_TRACKER

// audio_sfx_tracker_init() — initialise the AY SFX channel.
#define audio_sfx_tracker_init()		init_tracker_sound_effects()

// audio_sfx_tracker_request(sfx) — queue an AY SFX for the next
// game-loop chokepoint drain. The legacy entry point takes a
// uint16_t for ABI reasons; the HAL type is uint8_t.
#define audio_sfx_tracker_request( sfx )	tracker_request_fx( (uint16_t)(audio_sfx_tracker_t)( sfx ) )

// audio_sfx_tracker_play(sfx) — play an AY SFX immediately.
#define audio_sfx_tracker_play( sfx )		tracker_play_fx( sfx )

// audio_sfx_tracker_play_pending() — drain queued AY SFX requests.
#define audio_sfx_tracker_play_pending()	tracker_play_pending_fx()

#endif // BUILD_FEATURE_AUDIO_SFX_TRACKER

#endif // _AUDIO_ZX_AY_H

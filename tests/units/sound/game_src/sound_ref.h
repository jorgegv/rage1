// Section lengths and effect numbers shared by the guest
// (game_src/sound_tests.c) and the reference generators (refgen/), in player
// ticks. SONG_TICKS covers the first pass of game_song (the IN_GAME_SONG) up
// to the end of its first repetition, as found in the reference generator's
// own output (the tick at which the AY writes start repeating, plus one
// period): Arkos2 (games/default's music1) 193 + 2304, Vortex2
// (games/vortex2's music1.pt3) 3463 + 1920.

#ifndef _SOUND_REF_H
#define _SOUND_REF_H

#ifdef TEST_VARIANT_arkos2
#define SONG_TICKS	2497
#endif
#ifdef TEST_VARIANT_vortex2
#define SONG_TICKS	5383
#endif
#ifdef TEST_VARIANT_vortex2_packed
#define SONG_TICKS	5383
#endif

#define SECT_GAP	2	// ticks each section plays beyond its compared ones
#define STOP_TICKS	50	// section 2: silent ticks after tracker_stop()
#define SECT_TICKS	100	// sections 3 and 4
#define FX_AT		10	// section 4: ticks before the effect
#define FX_DIRECT	2	// section 4: tracker_play_fx( FX_DIRECT )
#define FX_RULE		3	// variants/arkos2/game_data/flow/Tracker.gdata

#endif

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

#include "rage1/animation.h"

#include "game_data.h"

#include "rage1/banked.h"

// animation can be in 2 states: animating frames or waiting for the next sequence run
// logic: frame_delay_counter counts the ticks of the current state: the delay of the
// current frame while animating, or the delay before the next sequence run while
// waiting. sequence_delay_counter is != 0 while waiting (it is only a flag)
// the counter is decremented before it is tested, so a delay of 0 lasts 256 ticks

uint8_t animation_sequence_tick( struct animation_data_s *anim, uint8_t max_frames ) {
    if ( --anim->current.frame_delay_counter )
        return 0;

    // the wait period of the current state has finished
    if ( ! anim->current.sequence_delay_counter && ( ++anim->current.sequence_counter == max_frames ) ) {
        // animating and there were no more frames, so restart sequence and
        // wait for the next sequence run
        anim->current.sequence_delay_counter = 1;
        anim->current.sequence_counter = 0;	// initial frame index
        anim->current.frame_delay_counter = anim->delay_data.sequence_delay;
        return 0;
    }

    // either the next frame of the sequence, or the end of the wait for the
    // next sequence run (sequence_counter is 0 then, the initial frame):
    // reload frame_delay_counter. sequence_counter holds the current frame
    // index into the sequence
    anim->current.sequence_delay_counter = 0;
    anim->current.frame_delay_counter = anim->delay_data.frame_delay;
    return 1;
}

void animation_set_sequence( struct animation_data_s *anim, uint8_t sequence ) {
    anim->current.sequence = sequence;
    anim->current.sequence_counter = 0;
}

void animation_reset_state( struct animation_data_s *anim ) {
    anim->current.frame_delay_counter = anim->delay_data.frame_delay;
    anim->current.sequence = anim->sequence_data.initial_sequence;
    anim->current.sequence_counter = 0;
    anim->current.sequence_delay_counter = 0;
}

#include <stdint.h>
#include <stdlib.h>

//////////////////////////////////
// Tracker songs data and table
//////////////////////////////////

extern uint8_t tracker_song_title[];
extern uint8_t tracker_song_tune[];

// songs table
uint8_t *all_songs[ 2 ] = {
	&tracker_song_title[0],
	&tracker_song_tune[0],
};

// Hooks of the reference generators for refgen.jds (rg.c); the section
// lengths are in game_src/sound_ref.h.
#include <stdint.h>

#include "sound_ref.h"

void rg_begin( uint8_t tag ) __z88dk_fastcall;
void rg_tick( void );
void rg_end( void );
void rg_done( void );

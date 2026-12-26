////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

#ifndef _AUDIO_CPC_PSG_H
#define _AUDIO_CPC_PSG_H

// Amstrad CPC: direct access to the AY registers through the 8255 PPI
// (engine/src/audio_cpc_psg.c). Used by the Arkos2 music backend and by the
// CPC sound effects of the SOUND events (#358).

#include <stdint.h>

// write one AY register
void cpc_ay_write_reg( uint8_t reg, uint8_t value ) __z88dk_callee;

// read one AY register back (only in a game with SOUND effects and music);
// called from the 50 Hz ISR tick only, where it
// cannot interrupt the keyboard scan (which runs with interrupts disabled)
uint8_t cpc_ay_read_reg( uint8_t reg ) __z88dk_fastcall;

#endif // _AUDIO_CPC_PSG_H

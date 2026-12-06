// refgen.jds hooks (see refgen.h); each stores its own value, so that the
// compiler cannot fold them into one function
#include "refgen.h"

volatile uint8_t rg_last;

void rg_begin( uint8_t tag ) __z88dk_fastcall { rg_last = tag; }
void rg_tick( void ) { rg_last = 0xFD; }
void rg_end( void ) { rg_last = 0xFE; }
void rg_done( void ) { rg_last = 0xFF; }

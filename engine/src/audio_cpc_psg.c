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
// Amstrad CPC: AY register access through the 8255 PPI, shared by the Arkos2
// music backend (audio_cpc_ay_arkos2.c) and the sound effects of the SOUND
// events (audio_cpc_ay_sfx.c, #358). Port A (0xF4xx) carries the register
// number or the data, port C (0xF6xx) the PSG function (0xC0 select register,
// 0x80 write, 0x40 read, 0x00 inactive), 0xF7xx is the PPI control register.
//
// Like the other CPC audio files, this TU self-#ifdefs out to an empty
// translation unit unless a CPC backend that uses it is selected (Arkos2 music
// or the SOUND effects; Vortex2 has its own PSG output), so ZX builds and
// silent CPC games link nothing from it.
//
// (No apostrophes/quotes in the inline-asm comments below: the SDCC C
//  pre-processor scans __asm blocks and an apostrophe would be read as an
//  unterminated character constant.)
//

#include <stdint.h>

#include "features.h"

#if ( defined( BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY ) && defined( BUILD_FEATURE_AUDIO_MUSIC_ARKOS2 ) ) || \
    defined( BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND )

#include "rage1/audio_cpc_psg.h"

#pragma disable_warning 85      // unreferenced function argument (params used in asm)

// cpc_ay_write_reg( reg, value ): write one AY register via the PPI.
//
// ABI: SDCC + __z88dk_callee PACKS the two uint8_t arguments into a SINGLE
// 16-bit stack word (it does NOT push two separate words): the first arg (reg)
// in the LOW byte (E) and the second arg (value) in the HIGH byte (D). So on
// entry the stack is: SP -> retaddr, then ONE word (E=reg, D=value). The callee
// (us) pops exactly that one arg word plus the return address. Popping a second
// word — as a naive "one stack word per argument" translation would — corrupts
// the stack and crashes on ret (verified against the SDCC .lis codegen, which
// emits a single `ld e,reg / ld d,value / push de` per call).
void cpc_ay_write_reg( uint8_t reg, uint8_t value ) __z88dk_callee __naked {
__asm
    pop  hl                 ; HL = retaddr
    pop  de                 ; E = reg, D = value  (single packed arg word)
    push hl                 ; restore retaddr

    ;; the PSG function on port C: 0xC0 select register, 0x80 write, 0x00
    ;; inactive; it latches port A as it is when the function is set (and
    ;; while select or write is held), so port A must hold the register
    ;; number for select and the value for write, with inactive in between.
    ;; (#358: this routine set write with the register number on port A and
    ;; held select while it put the value there: it wrote the register
    ;; number into the register, then the value into the register the value
    ;; named.)
    ld   b,0xf4
    out  (c),e              ; 0xF400 + register number
    ld   bc,0xf6c0
    out  (c),c              ; 0xF6C0 select register
    ld   c,0
    out  (c),c              ; 0xF600 inactive
    ld   b,0xf4
    out  (c),d              ; 0xF400 + value
    ld   bc,0xf680
    out  (c),c              ; 0xF680 write
    ld   c,0
    out  (c),c              ; 0xF600 inactive
    ret
__endasm;
}

#if defined( BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND ) && defined( BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY )
// cpc_ay_read_reg( reg ), only for the SOUND effects of a game with music
// (audio_cpc_ay_sfx.c): read one AY register back (L = reg, fastcall; the
// value is returned in L). Port A is switched to input for the read and back
// to output after it, as the keyboard scan does (engine/src/cpc/cpct_keyboard.asm);
// writing the PPI control register clears port C, i.e. PSG inactive.
uint8_t cpc_ay_read_reg( uint8_t reg ) __z88dk_fastcall __naked {
__asm
    ld   bc,0xf782
    out  (c),c              ; PPI: port A output
    ld   b,0xf4
    out  (c),l              ; 0xF400 + register number
    ld   bc,0xf6c0
    out  (c),c              ; 0xF6C0 select register
    ld   c,0
    out  (c),c              ; 0xF600 inactive
    ld   bc,0xf792
    out  (c),c              ; PPI: port A input
    ld   bc,0xf640
    out  (c),c              ; 0xF640 read
    ld   b,0xf4
    in   l,(c)              ; L = register value
    ld   bc,0xf782
    out  (c),c              ; PPI: port A output, port C cleared (inactive)
    ret
__endasm;
}
#endif

#endif

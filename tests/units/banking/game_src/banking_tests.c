////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "banking" (doc/testing/TEST-PLAN.md 6.15), 128K only.
//
// Variant base. USER_INIT (before any screen sprite exists, TEST-PLAN.md
// 3.5): U-banking-01 (memory_switch_bank), U-banking-02 (every dataset),
// U-banking-06 (dataset loads and banked calls under the tracker's ISR).
// USER_GAME_INIT of game 1: U-banking-05 (every banked trampoline), then
// U-banking-04 (codesets), which goes on through three games: game 1 ends
// at once (GAME_END), game 2 too (GAME_OVER), game 3 reports and calls
// rt_done. Variant maxds: U-banking-03 in USER_INIT, then rt_done.
//
// Port 0x7FFD, the paged bank and IFF1 are only visible to the script, so
// the guest frames each call under test with rt_mark( M_OPEN ) /
// rt_mark( M_CLOSE ), after a HALT (no interrupt in between: the ISR's
// banked tracker call writes 0x7FFD every frame), and says in bk_want,
// bk_nwr and bk_iff what the script must find at M_CLOSE: the bank paged
// in at 0xC000 (the last 0x7FFD write, 0x10 | bank), the number of 0x7FFD
// writes and IFF1. Its own checks go to bk_fails / bk_first, which the
// script logs at the case's end mark: the script reports U-banking-01,
// tests/units/banking/postcheck.pl reports U-banking-02 (with the dumps of
// 0x5B00 the script takes at rt_mark( M_DS + d )), -05 and -06 from the
// script's BKnn lines; the guest reports U-banking-03 and -04 itself.
//
// Expected values come from the game data and config (three datasets:
// Screen01, Screen02, Screen03; codeset 0 functions and their markers,
// game_src/codeset_0/bk_codeset.c; the banked functions of
// etc/rage1-config.yml) and the documented semantics (doc/design/BANKED-FUNCTIONS.md,
// doc/design/DATAGEN.md, the comments of engine/include/rage1/*.h), never from the
// engine's runtime output. All this code is home code below 0xC000 (B-22),
// so it may run with any bank paged in.

#include <stdint.h>
#include <string.h>
#include <intrinsic.h>
#include <sound/bit.h>

#include "features.h"

// before memory.h, whose banked_function_defs.h makes the banked functions
// macros
#include "rage1/animation.h"
#include "rage1/game_state.h"
#include "rage1/memory.h"
#include "rage1/interrupts.h"
#include "rage1/dataset.h"
#include "rage1/codeset.h"
#include "rage1/banked.h"
#include "rage1/crumb.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

// script sync points (test.jds)
#define M_INIT		1	// USER_INIT entered: dump of 0x5B00 (U-banking-02-init)
#define M_OPEN		2	// start counting 0x7FFD writes
#define M_CLOSE		3	// check writes, bank, IFF1 against bk_*
#define M_END01		4	// report U-banking-01
#define M_END02		5	// log BK02
#define M_AYA		6	// the next tracker_rewind starts AY window A
#define M_AYB		7	// ... window B, and the stress phase
#define M_END06		8	// log BK06
#define M_BEGIN05	9	// trampoline calls follow
#define M_END05		10	// log BK05
#define M_DS		0x20	// + d: dataset d is active, dump of 0x5B00
#define M_CALL		0x50	// + i: trampoline call i returned

#define NUM_DS		3	// datasets 0, 1, 2 (game_data/map)
#define WIN		256	// cleared and summed at 0x5B00 (datasets: 66-132 bytes)
#define AY_WAIT		110	// ticks of AY window A: more than test.jds's AYK
#define STRESS_TICKS	200	// ticks of the stress phase: covers AY window B

// read by the script (test.jds)
uint8_t bk_want, bk_nwr, bk_iff;	// at M_CLOSE: bank, 0x7FFD writes, IFF1
uint8_t bk_fails, bk_first;		// guest checks of the current case

extern unsigned char *_malloc_heap;	// heap start (engine/src/memory.c)

// a Fletcher-style sum of n bytes at p
static uint16_t sum( uint8_t *p, uint16_t n ) __z88dk_callee {
    uint8_t a = 0, b = 0;
    while ( n-- ) {
        a += *p++;
        b += a;
    }
    return ( b << 8 ) | a;
}

#ifdef TEST_VARIANT_base

static uint8_t game_no;
static uint16_t ds_sum[ NUM_DS ];

static void chk( uint8_t cond, uint8_t n ) {
    if ( ! cond && ! bk_fails++ )
        bk_first = n;
}

static uint8_t ticks( void ) {
    return current_time.ticks_bytes.b0;
}

// start of a window: nwr 0x7FFD writes expected, no interrupt inside
static void open( uint8_t nwr ) __z88dk_fastcall {
    bk_nwr = nwr;
    intrinsic_halt();
    rt_mark( M_OPEN );
}

// clear the dataset window and load dataset d
static void load( uint8_t d ) __z88dk_fastcall {
    memset( ( void * ) BANKED_DATASET_BASE_ADDRESS, 0, WIN );
    dataset_activate_force( d );
}

////////////////////////////////////////////////////////////////////////////////
// U-banking-01: memory_switch_bank() writes 0x10 | n to port 0x7FFD (bank n
// at 0xC000, 48K ROM), returns the previous bank, updates
// memory_current_memory_bank, and re-enables interrupts only when the
// nesting level returns to 0 (engine/src/00bswitch.c header comment,
// doc/design/BANKED-FUNCTIONS.md)
////////////////////////////////////////////////////////////////////////////////

static void case01( void ) {
    uint8_t b, p, prev = 0;

    bk_fails = 0;
    bk_iff = 1;
    chk( memory_current_memory_bank == 0, 1 );
    // banks 1..7, then 0, each from the previous one
    for ( b = 1; b != 9; b++ ) {
        bk_want = b & 7;
        open( 1 );
        p = memory_switch_bank( bk_want );
        rt_mark( M_CLOSE );
        chk( p == prev, 2 );
        chk( memory_current_memory_bank == bk_want, 3 );
        chk( interrupt_nesting_level == 0, 4 );
        prev = bk_want;
    }
    // inside a critical section (nesting 1): interrupts stay disabled
    intrinsic_halt();
    intrinsic_di();
    interrupt_nesting_level = 1;
    bk_want = 3;
    bk_iff = 0;
    bk_nwr = 1;
    rt_mark( M_OPEN );
    memory_switch_bank( 3 );
    rt_mark( M_CLOSE );
    chk( interrupt_nesting_level == 1, 5 );
    memory_switch_bank( 0 );
    interrupt_nesting_level = 0;
    intrinsic_ei();
    bk_iff = 1;
    rt_mark( M_END01 );
}

////////////////////////////////////////////////////////////////////////////////
// U-banking-02: dataset_activate( d ) decompresses dataset d to 0x5B00 (the
// script dumps it, postcheck.pl compares it with dataset_d.bin.save) and
// restores bank 0; activating the active dataset does nothing;
// dataset_activate_force() reloads it (engine/include/rage1/dataset.h)
////////////////////////////////////////////////////////////////////////////////

static void case02( void ) {
    uint8_t i, d, c;
    uint8_t *p = ( uint8_t * ) BANKED_DATASET_BASE_ADDRESS;

    bk_fails = 0;
    bk_want = 0;
    // 1, 2, 0: game_state says dataset 0 is active already
    for ( i = 1; i <= NUM_DS; i++ ) {
        d = i % NUM_DS;
        memset( p, 0, WIN );
        open( 2 );
        dataset_activate( d );
        rt_mark( M_CLOSE );
        rt_mark( M_DS + d );
        chk( game_state.active_dataset == d, 1 );
        chk( memory_current_memory_bank == 0, 2 );
        ds_sum[ d ] = sum( p, WIN );
    }
    // dataset 0 is active: activating it again does not reload it
    c = *p;
    *p = ~c;
    open( 0 );
    dataset_activate( 0 );
    rt_mark( M_CLOSE );
    chk( *p == ( uint8_t ) ~c, 3 );
    // dataset_activate_force() does
    open( 2 );
    dataset_activate_force( 0 );
    rt_mark( M_CLOSE );
    chk( *p == c, 4 );
    chk( game_state.active_dataset == 0, 5 );
    rt_mark( M_END02 );
}

////////////////////////////////////////////////////////////////////////////////
// U-banking-06: with the tracker playing (a banked call from the ISR every
// tick), the main program loads datasets and makes banked calls (and a
// beeper effect, interrupts enabled, every 16 rounds) for STRESS_TICKS
// ticks: every load gives the bytes of U-banking-02 (the same sum of the
// cleared window). The script counts the interrupts taken with a
// dataset bank and with the banked code bank paged in, and compares the AY
// writes of AYK ticks from the song's start in window A (idle main program)
// and B (this stress); postcheck.pl checks the dataset bytes in their banks
// at rt_done (save_snapshot)
////////////////////////////////////////////////////////////////////////////////

static void case06( void ) {
    uint8_t t, d, n = 0;
    struct animation_data_s a;

    bk_fails = 0;
    rt_mark( M_AYA );
    tracker_rewind();
    tracker_start();
    t = ticks();
    while ( ( uint8_t ) ( ticks() - t ) < AY_WAIT )
        intrinsic_halt();

    rt_mark( M_AYB );
    tracker_rewind();
    t = ticks();
    while ( ( uint8_t ) ( ticks() - t ) < STRESS_TICKS ) {
        for ( d = 1; d <= NUM_DS; d++ ) {
            load( d % NUM_DS );
            chk( sum( ( uint8_t * ) BANKED_DATASET_BASE_ADDRESS, WIN ) == ds_sum[ d % NUM_DS ], 1 );
            animation_reset_state( &a );
        }
        // a beeper effect every 16 rounds: it runs for a while from bank 4
        if ( ! ( ++n & 15 ) )
            beeper_play_fx( SOUND_ENEMY_KILLED );
        chk( memory_current_memory_bank == 0, 2 );
    }
    // dataset 0 is active (the last one loaded)
    rt_mark( M_END06 );
}

////////////////////////////////////////////////////////////////////////////////
// U-banking-05: every banked trampoline of this build but the tracker's
// (owned by sound): the script checks that the banked function is reached
// (rt_mark( M_CALL + i ) after call i); call i is made with bank 1 (i even)
// or 3 (i odd) paged in, which must be paged in again on return (never
// bank 0, where a wrong restore to bank 0 would pass, nor 4, the banked
// code's); the a16 argument, the a16_a8_r8 arguments and return value
// arrive (animation.h, audio_zx_beeper.c)
////////////////////////////////////////////////////////////////////////////////

#define CALL_BANK( i ) ( ( ( i ) & 1 ) ? 3 : 1 )

static void call_bank( uint8_t i ) __z88dk_fastcall {
    memory_switch_bank( CALL_BANK( i ) );
}

static void call_end( uint8_t i ) __z88dk_fastcall {
    chk( memory_current_memory_bank == CALL_BANK( i ), i + 1 );
    memory_switch_bank( 0 );
    rt_mark( M_CALL + i );
}

static void case05( void ) {
    struct animation_data_s a = { { 3, 5 }, { 2 }, { 9, 9, 9, 9 } };
    uint8_t r;

    bk_fails = 0;
    rt_mark( M_BEGIN05 );
    // 0: init_main_shared_data, with the data of init_program()
    call_bank( 0 ); init_banked_code(); call_end( 0 );
    // 1-4: beeper
    call_bank( 1 ); beeper_request_fx( SOUND_GAME_WON ); call_end( 1 );
    chk( game_state.beeper_fx == SOUND_GAME_WON, 20 );
    call_bank( 2 ); beeper_play_pending_fx(); call_end( 2 );
    call_bank( 3 ); init_beeper(); call_end( 3 );
    call_bank( 4 ); beeper_play_fx( SOUND_ITEM_GRABBED ); call_end( 4 );
    // 5-6: animation
    call_bank( 5 ); animation_reset_state( &a ); call_end( 5 );
    chk( a.current.sequence == 2 && a.current.sequence_counter == 0 &&
        a.current.frame_delay_counter == 3 && a.current.sequence_delay_counter == 0, 21 );
    a.current.frame_delay_counter = 1;
    call_bank( 6 ); r = animation_sequence_tick( &a, 2 ); call_end( 6 );
    chk( r == 1 && a.current.sequence_counter == 1 && a.current.frame_delay_counter == 3, 22 );
    // 7-10: sprites (the game has started: hero, screen and bullets exist)
    call_bank( 7 ); hero_animate_and_move(); call_end( 7 );
    call_bank( 8 ); enemy_animate_and_move_all(); call_end( 8 );
    call_bank( 9 ); bullet_animate_and_move_all(); call_end( 9 );
    call_bank( 10 ); bullet_add(); call_end( 10 );
    rt_mark( M_END05 );
}

#endif // TEST_VARIANT_base

#ifdef TEST_VARIANT_maxds

////////////////////////////////////////////////////////////////////////////////
// U-banking-03: dataset 1 has the largest size datagen allows
// (variants/maxds); activating it must not change the heap, which is
// BUILD_MAX_HEAP_SPRITE_USAGE bytes ending at the IV table
// (engine/src/memory.c); the hero and bullet sprites are allocated at its
// start (D-01)
////////////////////////////////////////////////////////////////////////////////

static void case03( void ) {
    uint16_t s;

    rt_case_begin( "U-banking-03" );
    rt_check_eq16( ( uint16_t ) _malloc_heap + BUILD_MAX_HEAP_SPRITE_USAGE, RAGE1_CONFIG_INT128_IV_TABLE_ADDR, 1 );
    s = sum( _malloc_heap, BUILD_MAX_HEAP_SPRITE_USAGE );
    dataset_activate( 1 );
    rt_check_eq16( sum( _malloc_heap, BUILD_MAX_HEAP_SPRITE_USAGE ), s, 2 );
    dataset_activate( 0 );
    rt_case_end();
}

#endif // TEST_VARIANT_maxds

void bk_user_init( void ) {
#ifdef TEST_VARIANT_base
    rt_mark( M_INIT );
    memset( game_state.custom_data, 0, CUSTOM_STATE_DATA_SIZE );
    game_no = 0;
    case01();
    case02();
    case06();
#endif
#ifdef TEST_VARIANT_maxds
    case03();
    rt_done();
#endif
}

////////////////////////////////////////////////////////////////////////////////
// U-banking-04: codeset functions (codeset_call_function() through the
// CALL_CODESET_FUNCTION_* macros) run the function asked for and page the
// caller's bank in again; the MENU, INTRO, GAME_END and GAME_OVER functions
// in codeset 0 run when the engine calls them (markers in custom_data,
// game_src/codeset_0/bk_codeset.c)
////////////////////////////////////////////////////////////////////////////////

////////////////////////////////////////////////////////////////////////////////
// U-banking-07: a crumb action function in codeset 0 (CRUMB_TYPE CsPill,
// CODESET=0, #248): crumb_was_grabbed() runs it with the crumb type's
// entry of all_crumb_types as its argument (custom_data[6]/[7],
// game_src/codeset_0/bk_codeset.c) and pages the caller's bank in again
////////////////////////////////////////////////////////////////////////////////

#ifdef TEST_VARIANT_base
static void case07( void ) {
    uint8_t *m = game_state.custom_data;

    rt_case_begin( "U-banking-07" );
    rt_check_eq16( m[ 6 ] | ( m[ 7 ] << 8 ), 0, 1 );
    memory_switch_bank( 1 );
    crumb_was_grabbed( CRUMB_TYPE_CSPILL );
    rt_check_eq16( memory_current_memory_bank, 1, 2 );
    memory_switch_bank( 0 );
    rt_check_eq16( m[ 6 ] | ( m[ 7 ] << 8 ), ( uint16_t ) &all_crumb_types[ CRUMB_TYPE_CSPILL ], 3 );
    rt_check_eq16( all_crumb_types[ CRUMB_TYPE_CSPILL ].counter, 1, 4 );
    rt_case_end();
}
#endif

void bk_user_game_init( void ) {
#ifdef TEST_VARIANT_base
    uint8_t *m = game_state.custom_data;

    game_no++;
    if ( game_no == 1 ) {
        case05();
        rt_case_begin( "U-banking-04" );
        rt_check_eq16( m[ 2 ], 1, 1 );		// MENU
        rt_check_eq16( m[ 3 ], 1, 2 );		// INTRO
        CALL_CODESET_FUNCTION_BK_CS_F0();
        rt_check_eq16( memory_current_memory_bank, 0, 3 );
        rt_check_eq16( m[ 0 ], 0xA0, 4 );
        rt_check_eq16( m[ 1 ], 0, 5 );
        memory_switch_bank( 1 );
        CALL_CODESET_FUNCTION_BK_CS_F1();
        rt_check_eq16( memory_current_memory_bank, 1, 6 );
        memory_switch_bank( 0 );
        rt_check_eq16( m[ 1 ], 0xA1, 7 );
        SET_GAME_FLAG( F_GAME_END );		// ends before its first iteration
    } else if ( game_no == 2 ) {
        rt_check_eq16( m[ 4 ], 1, 8 );		// GAME_END
        rt_check_eq16( m[ 5 ], 0, 9 );
        rt_check_eq16( m[ 2 ], 2, 10 );
        SET_GAME_FLAG( F_GAME_OVER );
    } else {
        rt_check_eq16( m[ 5 ], 1, 11 );		// GAME_OVER
        rt_check_eq16( m[ 4 ], 1, 12 );
        rt_check_eq16( m[ 2 ], 3, 13 );
        rt_check_eq16( m[ 3 ], 3, 14 );
        rt_check_eq16( memory_current_memory_bank, 0, 15 );
        rt_case_end();
        case07();
        rt_done();
    }
#endif
}

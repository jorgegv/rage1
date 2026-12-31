////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "flow" (doc/testing/TEST-PLAN.md 6.11). One part per
// variant: on 128K all test code is home code, which must end below 0xC000
// (B-22, B-16a), and the parts together do not fit.
//
// checks, actions (USER_GAME_INIT): every do_rule_check_* (U-flow-01-<check>)
// or do_rule_action_* (U-flow-02-<action>) function of engine/src/flow.c is
// called directly with crafted structures, table-driven, one case per
// function. rt_reset_game() then puts the game back to its initial state.
//
// scn (USER_GAME_LOOP): U-flow-03..07, the rules of game_data/flow/Rules.gdata
// run by the real game loop. The hook sets flow var 0 (the selector) to the
// number of the rule it wants to run in the next iteration, and checks the
// effect in that iteration's hook (which runs after the rules, the events
// table and before the loop flags are cleared). Every iteration is also
// checked against a model: which GAME_LOOP table ran, the loop flag rules,
// the event rules, the custom check calls, the log of ENTER/EXIT rules.
//
// tracker (128K): the 4 tracker actions, called directly (U-flow-02) and
// through their rules (U-flow-03-tracker, variants/tracker/Tracker.gdata);
// the effect of 3 of them is in banked memory, which variants/tracker/test.jds
// checks at the guest's rt_mark() calls.  Also INC_LIVES with the hero's MAX_LIVES
// set (U-flow-02-INC_LIVES-maxcfg, variants/tracker/hero.extra).
//
// Waits count iterations and events, never frames (D-54, #199); the hook
// ends with a HALT, so every iteration takes at least one frame.
// Expected values come from the game data (game_data/, Rules.gdata) and the
// documented semantics (doc/design/DATAGEN.md FLOWGEN, doc/design/GAME-EVENTS.md), never
// from the engine code under test. Flow var arithmetic is checked modulo 256
// ("VAR values can also be 0-255").

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/flow.h"
#include "rage1/hero.h"
#include "rage1/hotzone.h"
#include "rage1/btile.h"
#include "rage1/enemy.h"
#include "rage1/map.h"
#include "rage1/inventory.h"
#include "rage1/crumb.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

#if defined( TEST_VARIANT_checks )
#define CHK_PART
#elif defined( TEST_VARIANT_actions )
#define ACT_PART
#elif defined( TEST_VARIANT_scn )
#define SCN_PART
#else
#define TRK_PART
#endif

////////////////////////////////////////////////////////////////////////////////
// the functions under test (flow.c has no prototypes for them)
////////////////////////////////////////////////////////////////////////////////

typedef uint8_t (*chk_fn)( struct flow_rule_check_s * ) __z88dk_fastcall;
typedef void (*act_fn)( struct flow_rule_action_s * ) __z88dk_fastcall;
extern chk_fn rule_check_fn[];
extern act_fn rule_action_fn[];

#define DC( n )	uint8_t do_rule_check_##n( struct flow_rule_check_s * ) __z88dk_fastcall;
#define DA( n )	void do_rule_action_##n( struct flow_rule_action_s * ) __z88dk_fastcall;
DC( game_flag_is_set ) DC( game_flag_is_reset ) DC( loop_flag_is_set ) DC( loop_flag_is_reset )
DC( user_flag_is_set ) DC( user_flag_is_reset ) DC( lives_equal ) DC( lives_more_than )
DC( lives_less_than ) DC( enemies_alive_equal ) DC( enemies_alive_more_than )
DC( enemies_alive_less_than ) DC( enemies_killed_equal ) DC( enemies_killed_more_than )
DC( enemies_killed_less_than ) DC( call_custom_function ) DC( item_is_owned )
DC( hero_over_hotzone ) DC( screen_flag_is_set ) DC( screen_flag_is_reset )
DC( flow_var_equal ) DC( flow_var_more_than ) DC( flow_var_less_than ) DC( game_time_equal )
DC( game_time_more_than ) DC( game_time_less_than ) DC( game_event_happened )
DC( item_is_not_owned )
DA( set_user_flag ) DA( reset_user_flag ) DA( audio_sfx ) DA( inc_lives )
DA( call_custom_function ) DA( end_of_game ) DA( warp_to_screen ) DA( enable_hotzone )
DA( disable_hotzone ) DA( enable_btile ) DA( disable_btile ) DA( add_to_inventory )
DA( remove_from_inventory ) DA( set_screen_flag ) DA( reset_screen_flag ) DA( flow_var_store )
DA( flow_var_inc ) DA( flow_var_add ) DA( flow_var_dec ) DA( flow_var_sub )
DA( hero_enable_weapon ) DA( hero_disable_weapon ) DA( enable_enemy ) DA( disable_enemy )
DA( audio_music_select_song ) DA( audio_music_stop ) DA( audio_music_start ) DA( audio_sfx_tracker )

#define NCHK	( RULE_CHECK_MAX + 1 )
#define NACT	( RULE_ACTION_MAX + 1 )

// in RULE_CHECK_* / RULE_ACTION_* order (flow.h); the tracker slots are
// NULL (not compiled outside the tracker variant)
#if defined( CHK_PART ) || defined( SCN_PART )
static const chk_fn ctab[ NCHK ] = {
    do_rule_check_game_flag_is_set, do_rule_check_game_flag_is_reset,
    do_rule_check_loop_flag_is_set, do_rule_check_loop_flag_is_reset,
    do_rule_check_user_flag_is_set, do_rule_check_user_flag_is_reset,
    do_rule_check_lives_equal, do_rule_check_lives_more_than, do_rule_check_lives_less_than,
    do_rule_check_enemies_alive_equal, do_rule_check_enemies_alive_more_than,
    do_rule_check_enemies_alive_less_than, do_rule_check_enemies_killed_equal,
    do_rule_check_enemies_killed_more_than, do_rule_check_enemies_killed_less_than,
    do_rule_check_call_custom_function, do_rule_check_item_is_owned,
    do_rule_check_hero_over_hotzone, do_rule_check_screen_flag_is_set,
    do_rule_check_screen_flag_is_reset, do_rule_check_flow_var_equal,
    do_rule_check_flow_var_more_than, do_rule_check_flow_var_less_than,
    do_rule_check_game_time_equal, do_rule_check_game_time_more_than,
    do_rule_check_game_time_less_than, do_rule_check_game_event_happened,
    do_rule_check_item_is_not_owned,
};
#endif
#if defined( ACT_PART ) || defined( SCN_PART )
static const act_fn atab[ NACT ] = {
    do_rule_action_set_user_flag, do_rule_action_reset_user_flag, do_rule_action_audio_sfx,
    do_rule_action_inc_lives, do_rule_action_call_custom_function, do_rule_action_end_of_game,
    do_rule_action_warp_to_screen, do_rule_action_enable_hotzone, do_rule_action_disable_hotzone,
    do_rule_action_enable_btile, do_rule_action_disable_btile, do_rule_action_add_to_inventory,
    do_rule_action_remove_from_inventory, do_rule_action_set_screen_flag,
    do_rule_action_reset_screen_flag, do_rule_action_flow_var_store, do_rule_action_flow_var_inc,
    do_rule_action_flow_var_add, do_rule_action_flow_var_dec, do_rule_action_flow_var_sub,
    NULL, NULL, NULL, NULL,
    do_rule_action_hero_enable_weapon, do_rule_action_hero_disable_weapon,
    do_rule_action_enable_enemy, do_rule_action_disable_enemy,
};
#endif

////////////////////////////////////////////////////////////////////////////////
// game data (game_data/map, Rules.gdata)
////////////////////////////////////////////////////////////////////////////////

#define S1		MAP_INITIAL_SCREEN
#define S2		( 1 - MAP_INITIAL_SCREEN )
#define XY( x, y )	( (x) | ( (uint16_t) (y) << 8 ) )
#define PARK		XY( 24, 24 )	// hero start on both screens
#define HZS_XY		XY( 160, 32 )	// HzS: ROW=4 COL=20, 2x2 cells, with a state
#define HZN_XY		XY( 160, 80 )	// HzN: ROW=10 COL=20, without a state
#define ITEM_XY		XY( 32, 80 )	// I0: ROW=10 COL=4
#define CRUMB_XY	XY( 80, 80 )	// C0: ROW=10 COL=10
#define E1_XY		XY( 200, 136 )	// E1 (enemy 0)
#define NFV		22		// flow vars 0-21
#define V_SEL		0
#define V_MARK		1
#define V_G1		2
#define V_G2		3
#define V_DUP		4
#define V_EV		5		// 5-10: one per event bit
#define V_ANY		11
#define V_L0		12
#define V_LS		13
#define V_LR		14
#define V_ELS		15
#define V_ELR		16

#define K_FIRE		0x10	// test.jds presses SPACE while bit 4 is set
uint8_t fl_keys;
static uint8_t done, ran_once;

// custom functions (CALL_CUSTOM_FUNCTION in Rules.gdata), and their
// indexes in datagen's tables
static uint8_t cc_id, act_id;
static uint8_t cc_ret[ 4 ], cc_calls[ 4 ], act_calls, act_last;
#ifdef SCN_PART
static uint8_t lg[ 16 ], lg_len, lg_badscr;
#endif

// each part has only the bodies it uses (128K home memory)
uint8_t fl_cc( uint8_t p ) {
#if defined( CHK_PART ) || defined( SCN_PART )
    p &= 3;
    cc_calls[ p ]++;
    return cc_ret[ p ];
#else
    return p & 0;
#endif
}

void fl_act( uint8_t p ) {
#if defined( ACT_PART ) || defined( SCN_PART )
    act_calls++;
    act_last = p;
#else
    (void) p;
#endif
}

// logs p (0xSK: screen S, 0 Screen01, 1 Screen02), and whether the rule ran
// on that screen
void fl_log( uint8_t p ) {
#ifdef SCN_PART
    if ( game_state.current_screen != ( ( p >> 4 ) == 1 ? S2 : S1 ) && ( p & 0x0F ) < 5 )
        lg_badscr++;
    if ( lg_len < sizeof( lg ) )
        lg[ lg_len++ ] = p;
#else
    (void) p;
#endif
}

#if defined( ACT_PART ) || defined( TRK_PART )
static struct flow_rule_action_s ac;
#endif

#ifndef TRK_PART
////////////////////////////////////////////////////////////////////////////////
// targets: state the tests set and read
////////////////////////////////////////////////////////////////////////////////

enum {
    T_GF, T_LF, T_UF, T_EV, T_LIVES, T_HF, T_WNS, T_WX, T_WY,	// game_state, 8 bit
    T_FV20, T_FV21, T_SF1, T_SF2, T_HZS, T_BTS, T_E1S,		// 8 bit, set at run time
    T_CRET, T_LAST,						// outside the checked state
    T_ALIVE, T_KILLED, T_OWNED, T_TIME, T_BEEP,			// 16 bit
    T_XY, T_SSUM,						// hero position; state sum
};
#define T16	T_ALIVE

static uint8_t * const tad[] = {
    &game_state.flags, &game_state.loop_flags, &game_state.user_flags, &game_state.game_events,
    &game_state.hero.health.num_lives, &game_state.hero.flags,
    &game_state.warp_next_screen.num_screen, &game_state.warp_next_screen.hero_x,
    &game_state.warp_next_screen.hero_y,
    &all_flow_vars[ 20 ], &all_flow_vars[ 21 ], NULL, NULL, NULL, NULL, NULL,
    &cc_ret[ 3 ], &act_last,
    (uint8_t *) &game_state.enemies_alive, (uint8_t *) &game_state.enemies_killed,
    (uint8_t *) &game_state.inventory.owned_items, (uint8_t *) &game_state.game_time,
    (uint8_t *) &game_state.beeper_fx,
};

static uint8_t *taddr( uint8_t t ) __z88dk_fastcall {
    struct asset_state_s *s = game_state.current_screen_asset_state_table_ptr;
    struct map_screen_s *sp = game_state.current_screen_ptr;
    switch ( t ) {
        case T_SF1: return &s[ SCREEN_STATE_INDEX ].asset_state;
        case T_SF2: return &all_screen_asset_state_tables[ S2 ].states[ SCREEN_STATE_INDEX ].asset_state;
        case T_HZS: return &s[ sp->hotzone_data.hotzones[ 0 ].state_index ].asset_state;
        case T_BTS: return &s[ sp->btile_data.btiles_pos[ 0 ].state_index ].asset_state;
        case T_E1S: return &s[ sp->enemy_data.enemies[ 0 ].state_index ].asset_state;
    }
    return tad[ t ];
}

// byte sum of one screen's asset states
static uint16_t ssum1( uint8_t scr ) __z88dk_fastcall {
    uint16_t s = 0;
    uint8_t i;
    for ( i = 0; i < all_screen_asset_state_tables[ scr ].num_states; i++ )
        s += all_screen_asset_state_tables[ scr ].states[ i ].asset_state;
    return s;
}

static uint16_t tr( uint8_t t ) __z88dk_fastcall {
    uint8_t *p;
    if ( t == T_XY )
        return XY( game_state.hero.position.x.part.integer, game_state.hero.position.y.part.integer );
    if ( t == T_SSUM )
        return ssum1( game_state.current_screen );
    p = taddr( t );
    return ( t >= T16 ) ? *(uint16_t *) p : *p;
}

static void tw( uint8_t t, uint16_t m, uint16_t v ) __z88dk_callee {
    uint8_t *p;
    if ( t == T_XY ) {
        hero_set_position_x( &game_state.hero, v );
        hero_set_position_y( &game_state.hero, v >> 8 );
        SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
        return;
    }
    if ( t == T_SSUM )
        return;
    p = taddr( t );
    if ( t >= T16 )
        *(uint16_t *) p = ( *(uint16_t *) p & ~m ) | ( v & m );
    else
        *p = ( *p & ~m ) | ( v & m );
}
#endif // ! TRK_PART

#if defined( CHK_PART ) || defined( ACT_PART )
////////////////////////////////////////////////////////////////////////////////
// unit cases: reported one by one through rt
////////////////////////////////////////////////////////////////////////////////

// case names, in RULE_CHECK_* / RULE_ACTION_* order (the tracker actions are
// tested in the tracker variant)
#ifdef CHK_PART
static const char names[] =
    "U-flow-01-\0"
    "GAME_FLAG_IS_SET\0GAME_FLAG_IS_RESET\0LOOP_FLAG_IS_SET\0LOOP_FLAG_IS_RESET\0"
    "USER_FLAG_IS_SET\0USER_FLAG_IS_RESET\0LIVES_EQUAL\0LIVES_MORE_THAN\0LIVES_LESS_THAN\0"
    "ENEMIES_ALIVE_EQUAL\0ENEMIES_ALIVE_MORE_THAN\0ENEMIES_ALIVE_LESS_THAN\0"
    "ENEMIES_KILLED_EQUAL\0ENEMIES_KILLED_MORE_THAN\0ENEMIES_KILLED_LESS_THAN\0"
    "CALL_CUSTOM_FUNCTION\0ITEM_IS_OWNED\0HERO_OVER_HOTZONE\0SCREEN_FLAG_IS_SET\0"
    "SCREEN_FLAG_IS_RESET\0FLOW_VAR_EQUAL\0FLOW_VAR_MORE_THAN\0FLOW_VAR_LESS_THAN\0"
    "GAME_TIME_EQUAL\0GAME_TIME_MORE_THAN\0GAME_TIME_LESS_THAN\0GAME_EVENT_HAPPENED\0"
    "ITEM_IS_NOT_OWNED";
#else
static const char names[] =
    "U-flow-02-\0"
    "SET_USER_FLAG\0RESET_USER_FLAG\0PLAY_SOUND\0INC_LIVES\0CALL_CUSTOM_FUNCTION\0"
    "END_OF_GAME\0WARP_TO_SCREEN\0ENABLE_HOTZONE\0DISABLE_HOTZONE\0ENABLE_BTILE\0"
    "DISABLE_BTILE\0ADD_TO_INVENTORY\0REMOVE_FROM_INVENTORY\0SET_SCREEN_FLAG\0"
    "RESET_SCREEN_FLAG\0FLOW_VAR_STORE\0FLOW_VAR_INC\0FLOW_VAR_ADD\0FLOW_VAR_DEC\0"
    "FLOW_VAR_SUB\0\0\0\0\0HERO_ENABLE_WEAPON\0HERO_DISABLE_WEAPON\0ENABLE_ENEMY\0DISABLE_ENEMY";
#endif

static char idbuf[ 36 ];	// the longest ID, U-flow-01-ENEMIES_KILLED_MORE_THAN
static uint8_t cn;	// check number within the case

// begins the case of function n, with an optional suffix
static void ucase( uint8_t n, const char *sfx ) __z88dk_callee {
    const char *s = names;
    char *d = idbuf;
    while ( *s )
        *d++ = *s++;
    for ( n++; n; n-- )
        while ( *s++ )
            ;
    while ( *s )
        *d++ = *s++;
    if ( sfx )
        while ( *sfx )
            *d++ = *sfx++;
    *d = 0;
    rt_case_begin( idbuf );
    cn = 0;
}

static void uchk( uint16_t got, uint16_t want ) __z88dk_callee {
    rt_check_eq16( got, want, ++cn );
}
#endif

#ifdef CHK_PART
static struct flow_rule_check_s ck;

static uint8_t run_check( uint8_t c, uint16_t d ) __z88dk_callee {
    ck.type = c;
    ck.data.unused = d;
    return ctab[ c ]( &ck );
}

// flag checks: the check is true (set) or false (reset) when the target
// holds the mask, and the reverse when it holds every other bit
struct flag_row { uint8_t set, reset, t; uint16_t m; };
static const struct flag_row flag_rows[] = {
    { RULE_CHECK_GAME_FLAG_IS_SET, RULE_CHECK_GAME_FLAG_IS_RESET, T_GF, 0x01 },
    { RULE_CHECK_GAME_FLAG_IS_SET, RULE_CHECK_GAME_FLAG_IS_RESET, T_GF, 0x80 },
    { RULE_CHECK_LOOP_FLAG_IS_SET, RULE_CHECK_LOOP_FLAG_IS_RESET, T_LF, 0x01 },
    { RULE_CHECK_LOOP_FLAG_IS_SET, RULE_CHECK_LOOP_FLAG_IS_RESET, T_LF, 0x80 },
    { RULE_CHECK_USER_FLAG_IS_SET, RULE_CHECK_USER_FLAG_IS_RESET, T_UF, 0x01 },
    { RULE_CHECK_USER_FLAG_IS_SET, RULE_CHECK_USER_FLAG_IS_RESET, T_UF, 0x80 },
    { RULE_CHECK_SCREEN_FLAG_IS_SET, RULE_CHECK_SCREEN_FLAG_IS_RESET, T_SF1, 0x01 },
    { RULE_CHECK_SCREEN_FLAG_IS_SET, RULE_CHECK_SCREEN_FLAG_IS_RESET, T_SF1, 0x80 },
    { RULE_CHECK_GAME_EVENT_HAPPENED, 0xFF, T_EV, E_HERO_WAS_HIT },
    { RULE_CHECK_GAME_EVENT_HAPPENED, 0xFF, T_EV, E_BULLET_WAS_SHOT },
    { RULE_CHECK_GAME_EVENT_HAPPENED, 0xFF, T_EV, 0x80 },
    { RULE_CHECK_ITEM_IS_OWNED, RULE_CHECK_ITEM_IS_NOT_OWNED, T_OWNED, 0x0001 },
    { RULE_CHECK_ITEM_IS_OWNED, RULE_CHECK_ITEM_IS_NOT_OWNED, T_OWNED, 0x0100 },
    { RULE_CHECK_ITEM_IS_OWNED, RULE_CHECK_ITEM_IS_NOT_OWNED, T_OWNED, 0x8000 },
};
#define NFLAG	( sizeof( flag_rows ) / sizeof( flag_rows[ 0 ] ) )

// comparisons EQUAL, MORE_THAN, LESS_THAN (consecutive numbers) of target
// value d-1, d, d+1 with d
struct cmp_row { uint8_t eq, t; uint16_t d; };
static const struct cmp_row cmp_rows[] = {
    { RULE_CHECK_LIVES_EQUAL, T_LIVES, 5 },
    { RULE_CHECK_LIVES_EQUAL, T_LIVES, 1 },
    { RULE_CHECK_LIVES_EQUAL, T_LIVES, 254 },
    { RULE_CHECK_ENEMIES_ALIVE_EQUAL, T_ALIVE, 300 },
    { RULE_CHECK_ENEMIES_ALIVE_EQUAL, T_ALIVE, 256 },
    { RULE_CHECK_ENEMIES_ALIVE_EQUAL, T_ALIVE, 1 },
    { RULE_CHECK_ENEMIES_ALIVE_EQUAL, T_ALIVE, 0xFFFE },
    { RULE_CHECK_ENEMIES_KILLED_EQUAL, T_KILLED, 300 },
    { RULE_CHECK_ENEMIES_KILLED_EQUAL, T_KILLED, 256 },
    { RULE_CHECK_ENEMIES_KILLED_EQUAL, T_KILLED, 1 },
    { RULE_CHECK_ENEMIES_KILLED_EQUAL, T_KILLED, 0xFFFE },
    { RULE_CHECK_FLOW_VAR_EQUAL, T_FV21, 100 },
    { RULE_CHECK_FLOW_VAR_EQUAL, T_FV21, 1 },
    { RULE_CHECK_FLOW_VAR_EQUAL, T_FV20, 254 },
    { RULE_CHECK_GAME_TIME_EQUAL, T_TIME, 300 },
    { RULE_CHECK_GAME_TIME_EQUAL, T_TIME, 256 },
    { RULE_CHECK_GAME_TIME_EQUAL, T_TIME, 1 },
    { RULE_CHECK_GAME_TIME_EQUAL, T_TIME, 0xFFFE },
};
#define NCMP	( sizeof( cmp_rows ) / sizeof( cmp_rows[ 0 ] ) )
// the value (d-1, d, d+1) for which EQUAL, MORE_THAN, LESS_THAN is true
static const uint8_t cmp_true[ 3 ] = { 1, 2, 0 };

// HERO_OVER_HOTZONE: hero position, HzS state, hotzone index, result. HzS
// (index 0): true over it while active, false while not; away: false. HzN
// (index 1, no state): always active
static const struct { uint16_t xy; uint8_t st, d, want; } hz_rows[] = {
    { HZS_XY, F_HOTZONE_ACTIVE, 0, 1 },
    { HZS_XY, 0, 0, 0 },
    { PARK, F_HOTZONE_ACTIVE, 0, 0 },
    { HZN_XY, F_HOTZONE_ACTIVE, 1, 1 },
    { HZN_XY, F_HOTZONE_ACTIVE, 0, 0 },
    { PARK, F_HOTZONE_ACTIVE, 1, 0 },
};

static void unit_checks( void ) {
    uint8_t c, i, j, r, other;
    uint16_t v, d;
    const struct flag_row *f;
    const struct cmp_row *p;
    struct hotzone_info_s *hz;

    for ( c = 0; c < NCHK; c++ ) {
        ucase( c, NULL );
        for ( f = flag_rows; f < flag_rows + NFLAG; f++ ) {
            if ( f->set != c && f->reset != c )
                continue;
            for ( j = 0; j < 2; j++ ) {
                tw( f->t, 0xFFFF, j ? ~f->m : f->m );
                uchk( run_check( c, f->m ), ( f->set == c ) ^ j );
            }
        }
        for ( p = cmp_rows; p < cmp_rows + NCMP; p++ ) {
            r = c - p->eq;
            if ( r > 2 )
                continue;
            d = p->d;
            // FLOW_VAR_*: { var_id, value }
            v = ( p->t == T_FV20 || p->t == T_FV21 ) ? ( p->t - T_FV20 + 20 ) | ( d << 8 ) : d;
            for ( j = 0; j < 3; j++ ) {
                tw( p->t, 0xFFFF, d - 1 + j );
                uchk( run_check( c, v ), j == cmp_true[ r ] );
            }
        }
        if ( c == RULE_CHECK_CALL_CUSTOM_FUNCTION ) {
            // the function's result, with its parameter (2 or 3)
            for ( j = 0; j < 4; j++ ) {
                r = 2 + ( j & 1 );
                other = 5 - r;
                cc_ret[ r ] = j >> 1;
                cc_ret[ other ] = ! ( j >> 1 );
                v = cc_calls[ other ];
                d = cc_calls[ r ];
                uchk( run_check( c, cc_id | ( r << 8 ) ), j >> 1 );
                uchk( cc_calls[ r ], d + 1 );
                uchk( cc_calls[ other ], v );
            }
        }
        if ( c == RULE_CHECK_HERO_OVER_HOTZONE ) {
            // the indexes are the definition order (Screen01.gdata)
            hz = game_state.current_screen_ptr->hotzone_data.hotzones;
            uchk( XY( hz[ 0 ].position.x.part.integer, hz[ 0 ].position.y.part.integer ), HZS_XY );
            uchk( XY( hz[ 1 ].position.x.part.integer, hz[ 1 ].position.y.part.integer ), HZN_XY );
            uchk( hz[ 1 ].state_index, ASSET_NO_STATE );
            for ( i = 0; i < sizeof( hz_rows ) / sizeof( hz_rows[ 0 ] ); i++ ) {
                tw( T_XY, 0, hz_rows[ i ].xy );
                tw( T_HZS, 0xFF, hz_rows[ i ].st );
                uchk( run_check( c, hz_rows[ i ].d ), hz_rows[ i ].want );
            }
        }
        rt_case_end();
    }
}
#endif // CHK_PART

#ifdef ACT_PART
static void run_action( uint8_t a, uint16_t d ) __z88dk_callee {
    ac.type = a;
    ac.data.unused = d;
    atab[ a ]( &ac );
}

// byte sum of the state an action may change: game_state, flow vars, both
// screens' asset states
static uint16_t wsum( void ) {
    uint16_t s = 0, i;
    for ( i = 0; i < sizeof( game_state ); i++ )
        s += ( (uint8_t *) &game_state )[ i ];
    for ( i = 0; i < NFV; i++ )
        s += all_flow_vars[ i ];
    return s + ssum1( S1 ) + ssum1( S2 );
}

static uint16_t bsum( uint16_t v ) __z88dk_fastcall {
    return ( v & 0xFF ) + ( v >> 8 );
}

// actions: the target holds "before", the action runs with data d, the
// target must hold "after" and nothing else in game_state, the flow vars
// and the screens' asset states may change (except where noted)
#define NOSUM	0x80		// t | NOSUM: other state changes too
struct act_row { uint8_t a, t; uint16_t d, before, after; };
static const struct act_row act_rows[] = {
    { RULE_ACTION_SET_USER_FLAG, T_UF, 0x81, 0x24, 0xA5 },
    { RULE_ACTION_SET_USER_FLAG, T_UF, 0x81, 0xFF, 0xFF },
    { RULE_ACTION_RESET_USER_FLAG, T_UF, 0x81, 0xFF, 0x7E },
    { RULE_ACTION_RESET_USER_FLAG, T_UF, 0x81, 0x24, 0x24 },
    // PLAY_SOUND: the sound is asked for (pointer and loop flag)
    { RULE_ACTION_PLAY_SOUND, T_BEEP | NOSUM, 0x1234, 0, 0x1234 },
    { RULE_ACTION_PLAY_SOUND, T_LF | NOSUM, 0x1234, 0x00, F_LOOP_PLAY_BEEPER_FX },
    { RULE_ACTION_PLAY_SOUND, T_LF | NOSUM, 0x1234, 0xEF, 0xFF },
    { RULE_ACTION_INC_LIVES, T_LIVES, 2, 3, 5 },
    { RULE_ACTION_INC_LIVES, T_LIVES, 1, 0, 1 },
    { RULE_ACTION_INC_LIVES, T_LIVES, 0, 3, 3 },
    // CALL_CUSTOM_FUNCTION: d's low byte is replaced by fl_act's index
    { RULE_ACTION_CALL_CUSTOM_FUNCTION, T_LAST, 0x5A00U, 0, 0x5A },
    { RULE_ACTION_CALL_CUSTOM_FUNCTION, T_LAST, 0xA500U, 0, 0xA5 },
    { RULE_ACTION_END_OF_GAME, T_GF, 0, 0x00, F_GAME_END },
    { RULE_ACTION_END_OF_GAME, T_GF, 0, 0xFD, 0xFF },
    // HzS (index 0): its state; HzN (index 1, no state): no state changes
    { RULE_ACTION_ENABLE_HOTZONE, T_HZS, 0, 0x00, F_HOTZONE_ACTIVE },
    { RULE_ACTION_ENABLE_HOTZONE, T_HZS, 0, 0x80, 0x80 | F_HOTZONE_ACTIVE },
    { RULE_ACTION_ENABLE_HOTZONE, T_SSUM, 1, 0, 0 },
    { RULE_ACTION_DISABLE_HOTZONE, T_HZS, 0, 0x81, 0x80 },
    { RULE_ACTION_DISABLE_HOTZONE, T_HZS, 0, F_HOTZONE_ACTIVE, 0x00 },
    { RULE_ACTION_DISABLE_HOTZONE, T_SSUM, 1, 0, 0 },
    // Deco (btile index 0)
    { RULE_ACTION_ENABLE_BTILE, T_BTS, 0, 0x00, F_BTILE_ACTIVE },
    { RULE_ACTION_DISABLE_BTILE, T_BTS, 0, F_BTILE_ACTIVE, 0x00 },
    { RULE_ACTION_ADD_TO_INVENTORY, T_OWNED, 0x0001, 0x8000, 0x8001 },
    { RULE_ACTION_ADD_TO_INVENTORY, T_OWNED, 0x8000, 0x0000, 0x8000 },
    { RULE_ACTION_ADD_TO_INVENTORY, T_OWNED, 0x0100, 0x0100, 0x0100 },
    { RULE_ACTION_REMOVE_FROM_INVENTORY, T_OWNED, 0x0001, 0x8001, 0x8000 },
    { RULE_ACTION_REMOVE_FROM_INVENTORY, T_OWNED, 0x8000, 0xFFFF, 0x7FFF },
    { RULE_ACTION_REMOVE_FROM_INVENTORY, T_OWNED, 0x0100, 0x0000, 0x0000 },
    // { num_screen, flag }: another screen, and the current one
    { RULE_ACTION_SET_SCREEN_FLAG, T_SF2, S2 | ( 0x81U << 8 ), 0x24, 0xA5 },
    { RULE_ACTION_SET_SCREEN_FLAG, T_SF1, S1 | ( 0x40U << 8 ), 0x00, 0x40 },
    { RULE_ACTION_RESET_SCREEN_FLAG, T_SF2, S2 | ( 0x81U << 8 ), 0xFF, 0x7E },
    { RULE_ACTION_RESET_SCREEN_FLAG, T_SF1, S1 | ( 0x40U << 8 ), 0x41, 0x01 },
    // { var_id, value }; 8-bit values, modulo 256
    { RULE_ACTION_FLOW_VAR_STORE, T_FV20, 20 | ( 77U << 8 ), 1, 77 },
    { RULE_ACTION_FLOW_VAR_STORE, T_FV21, 21 | ( 255U << 8 ), 0, 255 },
    { RULE_ACTION_FLOW_VAR_STORE, T_FV20, 20 | ( 0U << 8 ), 9, 0 },
    { RULE_ACTION_FLOW_VAR_INC, T_FV20, 20, 7, 8 },
    { RULE_ACTION_FLOW_VAR_INC, T_FV21, 21, 255, 0 },
    { RULE_ACTION_FLOW_VAR_ADD, T_FV20, 20 | ( 10U << 8 ), 7, 17 },
    { RULE_ACTION_FLOW_VAR_ADD, T_FV21, 21 | ( 10U << 8 ), 250, 4 },
    { RULE_ACTION_FLOW_VAR_DEC, T_FV20, 20, 7, 6 },
    { RULE_ACTION_FLOW_VAR_DEC, T_FV21, 21, 0, 255 },
    { RULE_ACTION_FLOW_VAR_SUB, T_FV20, 20 | ( 10U << 8 ), 17, 7 },
    { RULE_ACTION_FLOW_VAR_SUB, T_FV21, 21 | ( 10U << 8 ), 5, 251 },
    { RULE_ACTION_HERO_ENABLE_WEAPON, T_HF, 0, 0x00, F_HERO_CAN_SHOOT },
    { RULE_ACTION_HERO_ENABLE_WEAPON, T_HF, 0, 0xF7, 0xFF },
    { RULE_ACTION_HERO_DISABLE_WEAPON, T_HF, 0, 0xFF, 0xF7 },
    { RULE_ACTION_HERO_DISABLE_WEAPON, T_HF, 0, F_HERO_CAN_SHOOT, 0x00 },
    // E1 (enemy index 0): only F_ENEMY_ACTIVE is documented
    { RULE_ACTION_ENABLE_ENEMY, T_E1S | NOSUM, 0, 0x00, F_ENEMY_ACTIVE },
    { RULE_ACTION_DISABLE_ENEMY, T_E1S | NOSUM, 0, F_ENEMY_ACTIVE, 0x00 },
};
#define NACTROWS	( sizeof( act_rows ) / sizeof( act_rows[ 0 ] ) )

// enemies_alive counts the active enemies (Q6i, #174): E1's state (ACTIVE,
// KILLED bits), enemies_alive and F_GAME_ALL_ENEMIES_KILLED before (s0, n0,
// f0) and after (s1, n1, f1) the action
#define EK	F_ENEMY_KILLED
#define AK	F_GAME_ALL_ENEMIES_KILLED
static const struct { uint8_t a, s0, f0, s1, f1; uint16_t n0, n1; } alive_rows[] = {
    { RULE_ACTION_ENABLE_ENEMY, 0, 0, F_ENEMY_ACTIVE, 0, 1, 2 },
    { RULE_ACTION_ENABLE_ENEMY, 0, AK, F_ENEMY_ACTIVE, 0, 0, 1 },		// the flag goes
    { RULE_ACTION_ENABLE_ENEMY, F_ENEMY_ACTIVE, 0, F_ENEMY_ACTIVE, 0, 2, 2 },	// already enabled
    { RULE_ACTION_ENABLE_ENEMY, EK, AK, EK, AK, 0, 0 },			// killed: stays dead
    { RULE_ACTION_DISABLE_ENEMY, F_ENEMY_ACTIVE, 0, 0, 0, 2, 1 },
    { RULE_ACTION_DISABLE_ENEMY, F_ENEMY_ACTIVE, 0, 0, AK, 1, 0 },		// the last one
    { RULE_ACTION_DISABLE_ENEMY, 0, 0, 0, 0, 1, 1 },			// already disabled
    { RULE_ACTION_DISABLE_ENEMY, EK, 0, EK, 0, 1, 1 },			// killed
};
#define NALIVE	( sizeof( alive_rows ) / sizeof( alive_rows[ 0 ] ) )

static void unit_actions( void ) {
    uint8_t a, i, t, n;
    uint16_t d, s0, b, got, m;
    const struct act_row *r;
    struct map_screen_s *sp = game_state.current_screen_ptr;

    for ( a = 0; a < NACT; a++ ) {
        if ( ! atab[ a ] )
            continue;
        ucase( a, NULL );
        n = act_calls;
        for ( r = act_rows; r < act_rows + NACTROWS; r++ ) {
            if ( r->a != a )
                continue;
            t = r->t & ~NOSUM;
            d = r->d;
            if ( a == RULE_ACTION_CALL_CUSTOM_FUNCTION )
                d |= act_id;
            m = ( t == T_E1S ) ? F_ENEMY_ACTIVE : 0xFFFF;
            tw( t, 0xFFFF, r->before );
            b = tr( t );
            s0 = wsum();
            run_action( a, d );
            got = tr( t );
            uchk( got & m, t == T_SSUM ? b : r->after & m );
            if ( ! ( r->t & NOSUM ) )
                uchk( wsum() - s0, t >= T_CRET && t < T16 || t == T_SSUM ? 0 : bsum( got ) - bsum( b ) );
        }
        switch ( a ) {
            case RULE_ACTION_CALL_CUSTOM_FUNCTION:
                uchk( act_calls - n, 2 );	// one call per row
                break;
            case RULE_ACTION_WARP_TO_SCREEN:
                // { num_screen, hero_x, hero_y, flags }: the warp is asked
                // for, to the given position or keeping the hero's
                tw( T_XY, 0, XY( 40, 50 ) );
                for ( i = 0; i < 4; i++ ) {
                    game_state.loop_flags = 0;
                    ac.type = a;
                    ac.data.warp_to_screen.num_screen = S2;
                    ac.data.warp_to_screen.hero_x = 100;
                    ac.data.warp_to_screen.hero_y = 60;
                    ac.data.warp_to_screen.flags = i;
                    atab[ a ]( &ac );
                    uchk( game_state.warp_next_screen.num_screen, S2 );
                    uchk( game_state.warp_next_screen.hero_x, ( i & ACTION_WARP_TO_SCREEN_KEEP_HERO_X ) ? 40 : 100 );
                    uchk( game_state.warp_next_screen.hero_y, ( i & ACTION_WARP_TO_SCREEN_KEEP_HERO_Y ) ? 50 : 60 );
                    uchk( game_state.loop_flags, F_LOOP_WARP_TO_SCREEN );
                }
                break;
            case RULE_ACTION_ENABLE_BTILE:
                // the indexes are the definition order (Screen01.gdata)
                uchk( XY( sp->btile_data.btiles_pos[ 0 ].row, sp->btile_data.btiles_pos[ 0 ].col ), XY( 20, 28 ) );
                break;
            case RULE_ACTION_ENABLE_ENEMY:
                // (its reset position: USER_GAME_INIT runs before the screen is entered)
                uchk( XY( sp->enemy_data.enemies[ 0 ].movement.data.linear.initx, sp->enemy_data.enemies[ 0 ].movement.data.linear.inity ), E1_XY );
                break;
        }
        rt_case_end();

        // behaviours decided after the investigations of Q6 (#172, #174, #175)
        if ( a == RULE_ACTION_INC_LIVES ) {
            // lives saturate at the hero's MAX_LIVES, by default 255: they
            // never wrap (#175, Q6j); a configured MAX_LIVES is
            // U-flow-02-INC_LIVES-maxcfg (tracker variant)
            ucase( a, "-max" );
            tw( T_LIVES, 0xFF, 254 );
            run_action( a, 3 );
            uchk( tr( T_LIVES ), 255 );
            run_action( a, 255 );
            uchk( tr( T_LIVES ), 255 );
            tw( T_LIVES, 0xFF, 250 );
            run_action( a, 5 );
            uchk( tr( T_LIVES ), 255 );
            rt_case_end();
        }
        if ( a == RULE_ACTION_ADD_TO_INVENTORY ) {
            // completing the inventory sets F_GAME_GOT_ALL_ITEMS (Q6g,
            // decided: #172)
            ucase( a, "-all" );
            game_state.inventory.owned_items = 0;
            RESET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS );
            run_action( a, INVENTORY_ITEM_I0 );
            uchk( GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ) ? 1 : 0, 1 );
            rt_case_end();
        }
        // decided (#174): enemies_alive follows ENABLE/DISABLE_ENEMY
        if ( a == RULE_ACTION_ENABLE_ENEMY || a == RULE_ACTION_DISABLE_ENEMY ) {
            ucase( a, "-alive" );
            for ( i = 0; i < NALIVE; i++ ) {
                if ( alive_rows[ i ].a != a )
                    continue;
                tw( T_E1S, 0xFF, alive_rows[ i ].s0 );
                tw( T_GF, AK, alive_rows[ i ].f0 );
                game_state.enemies_alive = alive_rows[ i ].n0;
                run_action( a, 0 );
                uchk( tr( T_E1S ) & ( F_ENEMY_ACTIVE | EK ), alive_rows[ i ].s1 );
                uchk( game_state.enemies_alive, alive_rows[ i ].n1 );
                uchk( tr( T_GF ) & AK, alive_rows[ i ].f1 );
            }
            rt_case_end();
        }
    }
}
#endif // ACT_PART

#ifdef TRK_PART
////////////////////////////////////////////////////////////////////////////////
// tracker actions
////////////////////////////////////////////////////////////////////////////////

uint8_t fl_trk_song;	// the song the guest selects (test.jds)
uint8_t fl_trk_ok;	// U-flow-03-tracker, guest part: 0x1F if right (test.jds)
static uint8_t tstep;

static void unit_tracker( void ) {
    // U-flow-02-TRACKER_PLAY_FX: the effect is asked for (number and loop
    // flag)
    rt_case_begin( "U-flow-02-TRACKER_PLAY_FX" );
    game_state.tracker_fx = 0;
    game_state.loop_flags = 0;
    ac.type = RULE_ACTION_TRACKER_PLAY_FX;
    ac.data.unused = 2;
    do_rule_action_audio_sfx_tracker( &ac );
    rt_check_eq16( game_state.tracker_fx, 2, 1 );
    rt_check_eq16( game_state.loop_flags, F_LOOP_PLAY_TRACKER_FX, 2 );
    rt_case_end();

    // U-flow-02-INC_LIVES-maxcfg: lives saturate at the hero's MAX_LIVES,
    // 9 in this variant (variants/tracker/hero.extra; #175)
    rt_case_begin( "U-flow-02-INC_LIVES-maxcfg" );
    game_state.hero.health.num_lives = 7;
    ac.data.unused = 1;
    do_rule_action_inc_lives( &ac );
    rt_check_eq16( game_state.hero.health.num_lives, 8, 1 );
    do_rule_action_inc_lives( &ac );
    rt_check_eq16( game_state.hero.health.num_lives, 9, 2 );
    do_rule_action_inc_lives( &ac );
    rt_check_eq16( game_state.hero.health.num_lives, 9, 3 );
    game_state.hero.health.num_lives = 8;
    ac.data.unused = 255;
    do_rule_action_inc_lives( &ac );
    rt_check_eq16( game_state.hero.health.num_lives, 9, 4 );
    rt_case_end();

    // TRACKER_MUSIC_STOP, TRACKER_MUSIC_START, TRACKER_SELECT_SONG: their
    // effect is in banked memory; test.jds checks it at each mark and
    // reports the cases
    fl_trk_song = TRACKER_SONG_MENU_SONG;
    rt_mark( 1 );
    do_rule_action_audio_music_stop( &ac );
    rt_mark( 2 );
    do_rule_action_audio_music_start( &ac );
    rt_mark( 3 );
    ac.data.unused = TRACKER_SONG_MENU_SONG;
    do_rule_action_audio_music_select_song( &ac );
    rt_mark( 4 );

    // U-flow-03-tracker: the dispatch table holds each function at its
    // number
    fl_trk_ok = ( rule_action_fn[ RULE_ACTION_TRACKER_SELECT_SONG ] == do_rule_action_audio_music_select_song ) |
        ( rule_action_fn[ RULE_ACTION_TRACKER_MUSIC_STOP ] == do_rule_action_audio_music_stop ) << 1 |
        ( rule_action_fn[ RULE_ACTION_TRACKER_MUSIC_START ] == do_rule_action_audio_music_start ) << 2 |
        ( rule_action_fn[ RULE_ACTION_TRACKER_PLAY_FX ] == do_rule_action_audio_sfx_tracker ) << 3;
}

// U-flow-03-tracker through the rules (52 PLAY_FX 2, 53 stop, 54 start, 55
// select menu_song): iteration i runs rule 52 + i; the next hook checks
// rule 52's effect here, test.jds 53-55's at rt_mark( 53..55 )
static void scn_tracker( void ) {
    if ( tstep == 0 )
        game_state.tracker_fx = 0;
    else if ( tstep == 1 ) {
        if ( game_state.tracker_fx == 2 && ( game_state.loop_flags & F_LOOP_PLAY_TRACKER_FX ) )
            fl_trk_ok |= 0x10;
    } else
        rt_mark( 51 + tstep );
    if ( tstep == 4 ) {
        done = 1;
        rt_done();
        return;
    }
    all_flow_vars[ V_SEL ] = 52 + tstep++;
}
#endif // TRK_PART

#ifdef SCN_PART
////////////////////////////////////////////////////////////////////////////////
// scenario: per-case accounting
////////////////////////////////////////////////////////////////////////////////

enum { C03, C03HEX, C04, C04ORD, C05, C06, C07, NCASES };
static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];

#define ID( c, n )	( (uint8_t) ( (c) * 40 + (n) ) )

static void chk16( uint8_t id, uint16_t got, uint16_t want ) __z88dk_callee {
    uint8_t c;
    if ( got == want )
        return;
    c = id / 40;
    if ( ! acc[ c ].fails ) {
        acc[ c ].check = id % 40;
        acc[ c ].got = got;
        acc[ c ].want = want;
    }
    if ( acc[ c ].fails < 255 )
        acc[ c ].fails++;
}

static void report( uint8_t c, const char *id, const char *skip ) __z88dk_callee {
    uint8_t i;
    rt_case_begin( id );
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
    if ( skip )
        rt_case_skip( skip );
    else
        rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// scenario: steps
////////////////////////////////////////////////////////////////////////////////

// U-flow-03: rule k of Rules.gdata. Checks (k < 31): true with the target
// set to v1 under mask m, false with v2. Actions: target v1 before, v2 after.
static const struct { uint8_t k, t; uint16_t m, v1, v2; } disp[] = {
    { 1, T_GF, 0x80, 0x80, 0 }, { 2, T_GF, 0x80, 0, 0x80 },
    { 3, T_UF, 0x80, 0x80, 0 }, { 4, T_UF, 0x80, 0, 0x80 },
    { 5, T_LIVES, 0xFF, 5, 6 }, { 6, T_LIVES, 0xFF, 6, 5 }, { 7, T_LIVES, 0xFF, 4, 5 },
    { 8, T_ALIVE, 0xFFFF, 300, 300 & 0xFF }, { 9, T_ALIVE, 0xFFFF, 301, 300 },
    { 10, T_ALIVE, 0xFFFF, 299, 300 },
    { 11, T_KILLED, 0xFFFF, 300, 300 & 0xFF }, { 12, T_KILLED, 0xFFFF, 301, 300 },
    { 13, T_KILLED, 0xFFFF, 299, 300 },
    { 14, T_CRET, 0xFF, 1, 0 },
    { 15, T_OWNED, 0xFFFF, INVENTORY_ITEM_I0, (uint16_t) ~INVENTORY_ITEM_I0 },
    { 16, T_XY, 0xFFFF, HZS_XY, PARK },
    { 17, T_SF1, 0x40, 0x40, 0 }, { 18, T_SF1, 0x40, 0, 0x40 },
    { 19, T_FV21, 0xFF, 100, 101 }, { 20, T_FV21, 0xFF, 101, 100 }, { 21, T_FV21, 0xFF, 99, 100 },
    { 22, T_TIME, 0xFFFF, 300, 300 & 0xFF }, { 23, T_TIME, 0xFFFF, 301, 300 },
    { 24, T_TIME, 0xFFFF, 299, 300 },
    { 25, T_OWNED, 0xFFFF, 0, INVENTORY_ITEM_I0 },
    { 31, T_UF, 0xFC, 0x28, 0x68 }, { 32, T_UF, 0xFC, 0x6C, 0x2C },
    { 33, T_LF, F_LOOP_PLAY_BEEPER_FX, 0, F_LOOP_PLAY_BEEPER_FX },
    { 34, T_LAST, 0xFF, 0, 0x5A },
    { 35, T_HZS, 0xFF, F_HOTZONE_ACTIVE, 0 }, { 36, T_HZS, 0xFF, 0, F_HOTZONE_ACTIVE },
    { 37, T_BTS, F_BTILE_ACTIVE, F_BTILE_ACTIVE, 0 }, { 38, T_BTS, F_BTILE_ACTIVE, 0, F_BTILE_ACTIVE },
    { 39, T_OWNED, 0xFFFF, 0, INVENTORY_ITEM_I0 }, { 40, T_OWNED, 0xFFFF, INVENTORY_ITEM_I0, 0 },
    { 41, T_SF2, 0xFF, 0x00, 0x20 }, { 42, T_SF2, 0xFF, 0x21, 0x01 },
    { 43, T_FV20, 0xFF, 1, 77 }, { 44, T_FV20, 0xFF, 77, 78 }, { 45, T_FV20, 0xFF, 78, 88 },
    { 46, T_FV20, 0xFF, 88, 87 }, { 47, T_FV20, 0xFF, 87, 77 },
    { 48, T_HF, F_HERO_CAN_SHOOT, F_HERO_CAN_SHOOT, 0 }, { 49, T_HF, F_HERO_CAN_SHOOT, 0, F_HERO_CAN_SHOOT },
    { 50, T_E1S, F_ENEMY_ACTIVE, F_ENEMY_ACTIVE, 0 }, { 51, T_E1S, F_ENEMY_ACTIVE, 0, F_ENEMY_ACTIVE },
};
#define NDISP	( sizeof( disp ) / sizeof( disp[ 0 ] ) )

enum {
    OP_DISP,	// every rule of disp[]
    OP_RESTORE,	// state back after OP_DISP
    OP_HEX,	// rule 60 (LIVES_EQUAL 0x03)
    OP_SC,	// arg: fl_cc results (bit 0 param 1, bit 1 param 2); rule 200
    OP_LOG,	// arg: rule 201 (actions in order) or 202 (rules in order)
    OP_DUP,	// rule 203 (identical rules)
    OP_WARP,	// arg: user flag 0x01 (to Screen02) or 0x02 (back)
    OP_ITEM,	// grab I0
    OP_CRUMB,	// grab C0
    OP_SHOT,	// shoot down at E2
    OP_HIT,	// hero on E1: hit, then dies
    OP_INJECT,	// every event bit set at the end of an iteration
};
static const uint8_t prog[][ 2 ] = {
    { OP_DISP, 0 }, { OP_RESTORE, 0 }, { OP_HEX, 0 },
    { OP_SC, 0 }, { OP_SC, 1 }, { OP_SC, 2 }, { OP_SC, 3 },
    { OP_LOG, 201 }, { OP_LOG, 202 }, { OP_DUP, 0 },
    { OP_WARP, 0x01 }, { OP_DUP, 0 }, { OP_WARP, 0x02 },
    { OP_ITEM, 0 }, { OP_CRUMB, 0 }, { OP_SHOT, 0 }, { OP_HIT, 0 }, { OP_INJECT, 0 },
};
#define NSTEPS	( sizeof( prog ) / sizeof( prog[ 0 ] ) )

// expected log entries (fl_log) of the steps
static const uint8_t lg_warp1[] = { 0x04, 0x02, 0x11 };	// asked, EXIT 1, ENTER 2
static const uint8_t lg_warp2[] = { 0x14, 0x12, 0x01 };
static const uint8_t lg_201[] = { 0x21, 0x22, 0x23 };
static const uint8_t lg_202[] = { 0x31, 0x32, 0x33 };

static uint8_t step, op, arg, sub, wait, tries, iter;
static uint8_t sel;			// selector for the next iteration
static uint8_t xmark;			// marker expected (0xFF: any, step checks it)
static const uint8_t *pend;		// log entries expected next
static uint8_t pend_case, exp_len;
static uint8_t pv[ NFV ];		// flow vars at the end of the last hook
static uint8_t pcc[ 4 ], pact, prev_screen, seen, n_els, n_elr;

#define DV( v )		( (uint8_t) ( all_flow_vars[ v ] - pv[ v ] ) )
#define TIMEOUT		100

static void park( void ) {
    tw( T_XY, 0, PARK );
}

// every iteration: what the rules did must be what the model says
static void model( void ) {
    uint8_t cur = all_flow_vars[ V_SEL ];	// the selector this iteration ran with
    uint8_t s1 = DV( V_G1 ), s2 = DV( V_G2 );
    uint8_t ev = game_state.game_events;
    uint8_t beep, i;

    // U-flow-04: the GAME_LOOP rules of one screen per iteration, the one
    // the iteration started on (a warp switches screens after them)
    chk16( ID( C04, 1 ), s1 + s2, 1 );
    chk16( ID( C04, 2 ), s1, prev_screen == S1 );
    // the log grows only with what a step expects (ENTER/EXIT rules run
    // only at a screen switch, on the right screen)
    chk16( ID( C04, 3 ), lg_badscr, 0 );
    if ( lg_len != exp_len ) {
        if ( pend && lg_len == exp_len + 3 && lg[ exp_len ] == pend[ 0 ] &&
                lg[ exp_len + 1 ] == pend[ 1 ] && lg[ exp_len + 2 ] == pend[ 2 ] )
            pend = NULL;
        else
            chk16( ID( pend ? pend_case : C04, 4 ), lg[ exp_len ], pend ? pend[ 0 ] : 0 );
        exp_len = lg_len;
    }

    // U-flow-06: a loop flag set by an action is seen by the later rules
    // of the same table, never by the earlier ones
    beep = s1 && cur == 33;
    chk16( ID( C06, 1 ), DV( V_L0 ), 0 );
    chk16( ID( C06, 2 ), DV( V_LS ), beep );
    chk16( ID( C06, 3 ), DV( V_LR ), s1 && ! beep );

    // U-flow-05: each event rule once per iteration with its event; the
    // rule without checks once per iteration with any event
    for ( i = 0; i < 6; i++ )
        chk16( ID( C05, 1 + i ), DV( V_EV + i ), ( ev >> i ) & 1 );
    chk16( ID( C05, 7 ), DV( V_ANY ), ev ? 1 : 0 );
    seen |= ev;
    // U-flow-06 in the events table: PLAY_SOUND on E_ITEM_WAS_GRABBED,
    // then a loop flag rule
    if ( ev & E_ITEM_WAS_GRABBED )
        beep = 1;
    chk16( ID( C06, 4 ), DV( V_ELS ), ev && beep );
    chk16( ID( C06, 5 ), DV( V_ELR ), ev && ! beep );
    n_els += DV( V_ELS );
    n_elr += DV( V_ELR );

    // U-flow-07: checks ANDed with short circuit (rule 200: selector,
    // fl_cc(1), fl_cc(2)); U-flow-03: rules 14 and 34
    chk16( ID( C07, 1 ), cc_calls[ 1 ] - pcc[ 1 ], s1 && cur == 200 );
    chk16( ID( C07, 2 ), cc_calls[ 2 ] - pcc[ 2 ], s1 && cur == 200 && cc_ret[ 1 ] );
    chk16( ID( C03, 1 ), cc_calls[ 3 ] - pcc[ 3 ], s1 && cur == 14 );
    chk16( ID( C03, 2 ), act_calls - pact, s1 && cur == 34 );
    // U-flow-07: two identical rules on Screen01 run twice, the same rule
    // once on Screen02
    chk16( ID( C07, 3 ), DV( V_DUP ), cur == 203 ? ( s1 ? 2 : 0 ) + ( s2 ? 1 : 0 ) : 0 );
    // no check rule fires unless a step expects it
    if ( xmark != 0xFF )
        chk16( ID( C03, 3 ), all_flow_vars[ V_MARK ], xmark );
}

// the end of every hook: the next iteration's selector, and the state the
// model compares with
static void hook_end( void ) {
    uint8_t i;
    all_flow_vars[ V_SEL ] = sel;
    all_flow_vars[ V_MARK ] = 0;
    for ( i = 0; i < NFV; i++ )
        pv[ i ] = all_flow_vars[ i ];
    for ( i = 1; i < 4; i++ )
        pcc[ i ] = cc_calls[ i ];
    pact = act_calls;
    prev_screen = game_state.current_screen;
}

static uint8_t di;	// disp[] row
static uint16_t wv;	// value last written to the target

// OP_DISP: 1 when every row is done. sub 0: set up (checks: true case),
// sub 1: result of the true case (checks), set up the false case; sub 2:
// result of the false case / of the action
static uint8_t run_disp( void ) {
    uint8_t k = disp[ di ].k, t = disp[ di ].t;
    uint16_t m = disp[ di ].m, v = ( sub == 2 ) ? disp[ di ].v2 : disp[ di ].v1, r;

    if ( sub ) {
        if ( k < 31 ) {
            // the rules must have seen the value set: game_time may tick
            // between the hook and the rules (with the host's z88dk, in
            // every iteration: #199 in timer_update_all_timers()), so the
            // value is set again, less what it changed by
            r = tr( t ) & m;
            if ( r != v && tries < 4 ) {
                tries++;
                wv += v - r;
                tw( t, m, wv );
                return 0;
            }
            chk16( ID( C03, 4 ), all_flow_vars[ V_MARK ], sub == 1 ? k : 0 );
        } else
            chk16( ID( C03, 5 ), tr( t ) & m, v & m );
        tries = 0;
        if ( sub == 2 || k >= 31 ) {
            if ( ++di == NDISP ) {
                sel = 0;
                return 1;
            }
            sub = 0;
        }
    }
    k = disp[ di ].k;
    t = disp[ di ].t;
    m = disp[ di ].m;
    if ( sub == 0 ) {
        wv = disp[ di ].v1;
        sub = ( k < 31 ) ? 1 : 2;
    } else {
        wv = disp[ di ].v2;
        sub = 2;
    }
    tw( t, m, wv );
    sel = k;
    return 0;
}

// grab/hit steps: 1 when event mask e has been seen, or after TIMEOUT
static uint8_t wait_ev( uint8_t e ) __z88dk_fastcall {
    if ( ( seen & e ) == e )
        return 1;
    if ( ++wait > TIMEOUT ) {
        chk16( ID( C05, 20 ), seen, e );
        return 1;
    }
    return 0;
}

// one step of prog[]: 1 when it is done
static uint8_t run_step( void ) {
    switch ( op ) {
        case OP_DISP:
            xmark = 0xFF;
            return run_disp();

        case OP_RESTORE:
            game_state.flags &= ~0x80;
            game_state.user_flags = 0;
            game_state.hero.health.num_lives = HERO_NUM_LIVES;
            game_state.enemies_alive = GAME_NUM_TOTAL_ENEMIES;
            game_state.enemies_killed = 0;
            game_state.inventory.owned_items = 0;
            tw( T_SF1, 0x40, 0 );
            park();
            xmark = 0;
            return 1;

        case OP_HEX:
            // lives are HERO_NUM_LIVES (3) after OP_RESTORE
            if ( ! sub ) {
                sel = 60;
                xmark = 0xFF;
                sub = 1;
                return 0;
            }
            chk16( ID( C03HEX, 1 ), all_flow_vars[ V_MARK ], 60 );
            sel = 0;
            xmark = 0;
            return 1;

        case OP_SC:
            if ( ! sub ) {
                cc_ret[ 1 ] = arg & 1;
                cc_ret[ 2 ] = arg >> 1;
                sel = 200;
                xmark = 0xFF;
                sub = 1;
                return 0;
            }
            chk16( ID( C07, 4 ), all_flow_vars[ V_MARK ], arg == 3 ? 200 : 0 );
            sel = 0;
            xmark = 0;
            return 1;

        case OP_LOG:
        case OP_WARP:
            if ( ! sub ) {
                if ( op == OP_LOG ) {
                    sel = arg;
                    pend = arg == 201 ? lg_201 : lg_202;
                    pend_case = C07;
                } else {
                    SET_USER_FLAG( arg );
                    pend = arg == 1 ? lg_warp1 : lg_warp2;
                    pend_case = C04;
                }
                sub = 1;
                wait = 0;
                return 0;
            }
            sel = 0;
            // OP_WARP: the switch, with its EXIT and ENTER rules in the
            // same iteration
            if ( op == OP_WARP && game_state.current_screen != ( arg == 1 ? S2 : S1 ) ) {
                if ( ++wait < 10 )
                    return 0;
                chk16( ID( C04, 5 ), game_state.current_screen, arg == 1 ? S2 : S1 );
            }
            chk16( ID( pend_case, 6 ), pend ? 1 : 0, 0 );
            pend = NULL;
            return 1;

        case OP_DUP:
            if ( ! sub ) {
                sel = 203;
                sub = 1;
                return 0;
            }
            sel = 0;
            return 1;

        case OP_ITEM:
        case OP_CRUMB:
            if ( ! sub ) {
                tw( T_XY, 0, op == OP_ITEM ? ITEM_XY : CRUMB_XY );
                sub = 1;
                wait = 0;
                return 0;
            }
            if ( ! wait_ev( op == OP_ITEM ? E_ITEM_WAS_GRABBED : E_CRUMB_WAS_GRABBED ) )
                return 0;
            park();
            return 1;

        case OP_SHOT:
            if ( ! sub ) {
                game_state.hero.movement.last_direction = MOVE_DOWN;
                fl_keys = K_FIRE;
                sub = 1;
                wait = 0;
                return 0;
            }
            if ( sub == 1 ) {
                if ( ! wait_ev( E_BULLET_WAS_SHOT ) )
                    return 0;
                fl_keys = 0;
                sub = 2;
                wait = 0;
            }
            return wait_ev( E_ENEMY_WAS_HIT );

        case OP_HIT:
            // the hero is put on E1 until it dies (the engine then moves
            // it to the start position)
            if ( wait_ev( E_HERO_WAS_HIT | E_HERO_DIED ) )
                return 1;
            tw( T_XY, 0, E1_XY );
            return 0;

        default:	// OP_INJECT
            if ( ! sub ) {
                sub = 1;
                return 0;
            }
            // the events set at the end of the last iteration were cleared
            chk16( ID( C05, 8 ), game_state.game_events, 0 );
            return 1;
    }
}

static void finish( void ) {
    // every event happened and its rule ran; both loop flag rules of the
    // events table ran
    chk16( ID( C05, 9 ), seen, 0x3F );
    chk16( ID( C06, 6 ), n_els && n_elr, 1 );

    report( C03, "U-flow-03", NULL );
    report( C03HEX, "U-flow-03-hex", NULL );
    report( C04, "U-flow-04", NULL );
    report( C04ORD, "U-flow-04-order", NULL );
    report( C05, "U-flow-05", NULL );
    report( C06, "U-flow-06", NULL );
    report( C07, "U-flow-07", NULL );
    done = 1;
    rt_done();
}
#endif // SCN_PART

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

void fl_user_game_init( void ) {
    uint8_t i;

    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    // USER_GAME_INIT runs once per game: only the first game is tested
    if ( ran_once )
        return;
    ran_once = 1;

    // fl_cc and fl_act in datagen's custom function tables
    cc_id = act_id = 0xFF;
    if ( check_custom_functions[ 0 ] == fl_cc )
        cc_id = 0;
    for ( i = 0; i < 2; i++ )
        if ( action_custom_functions[ i ] == fl_act )
            act_id = i;

#if defined( CHK_PART ) || defined( ACT_PART ) || defined( TRK_PART )
#if defined( CHK_PART )
    unit_checks();
#elif defined( ACT_PART )
    unit_actions();
#else
    unit_tracker();
#endif
    // the unit cases changed the state: back to the initial one
    rt_reset_game();
#else
    // U-flow-03: the dispatch tables hold each function at its number
    // (NULL for the tracker actions, not compiled)
    for ( i = 0; i < NCHK; i++ )
        chk16( ID( C03, 10 ), rule_check_fn[ i ] == ctab[ i ], 1 );
    for ( i = 0; i < NACT; i++ )
        chk16( ID( C03, 11 ), rule_action_fn[ i ] == atab[ i ], 1 );
    chk16( ID( C03, 12 ), cc_id, 0 );
    chk16( ID( C03, 13 ), act_id != 0xFF, 1 );

    lg_len = lg_badscr = 0;
    for ( i = 0; i < 4; i++ )
        cc_calls[ i ] = cc_ret[ i ] = 0;
    act_calls = 0;
    hook_end();
    op = prog[ 0 ][ 0 ];
#endif
}

void fl_user_game_loop( void ) {
    if ( done )
        return;
#if defined( CHK_PART ) || defined( ACT_PART )
    done = 1;
    rt_done();
#elif defined( TRK_PART )
    scn_tracker();
    intrinsic_halt();
#else
    if ( ! iter++ ) {
        // the first iteration: the ENTER_SCREEN rules of the initial screen
        // and its GAME_LOOP rules ran once each
        chk16( ID( C04, 7 ), lg_len, 2 );
        chk16( ID( C04, 8 ), XY( lg[ 0 ], lg[ 1 ] ) == XY( 0x01, 0x03 ) || XY( lg[ 0 ], lg[ 1 ] ) == XY( 0x03, 0x01 ), 1 );
        // ENTER_SCREEN before the first GAME_LOOP (Q6k, fixed by #176)
        chk16( ID( C04ORD, 1 ), lg[ 0 ], 0x01 );
        exp_len = lg_len;
    }
    model();

    if ( run_step() ) {
        if ( ++step == NSTEPS ) {
            finish();
            return;
        }
        op = prog[ step ][ 0 ];
        arg = prog[ step ][ 1 ];
        sub = 0;
    }
    hook_end();
    if ( op == OP_INJECT && sub )
        game_state.game_events = 0x3F;

    // every iteration takes at least one frame
    intrinsic_halt();
#endif
}

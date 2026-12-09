////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "inventory" (doc/testing/TEST-PLAN.md 6.10).
//
// The guest drives every scenario from its USER_GAME_LOOP hook, without
// input: it runs a list of steps, each of which puts the hero on an item or
// crumb (hero_set_position_x/y and a redraw, as the warp code does), waits
// for the grab (or, for a crumb that must not be grabbed, for the grab of a
// control crumb under the hero in the same place), parks the hero on a spot
// clear of everything and checks the screen a few iterations later. Warps
// between the two screens are done by GAME_LOOP flow rules on user flags.
//
// Waits count events, not ticks: the per-frame steps may run twice or not
// at all in a frame (D-54, #199), and the pickup may come one iteration late
// (D-09, before #170). The hook ends with a HALT so that every iteration takes at
// least one frame and the iteration bounds below are bounds in time too.
//
// Every iteration is also checked against the model of what may change:
// the owned mask only in the iteration of an item grab, by exactly that
// item's bit, with E_ITEM_WAS_GRABBED; each crumb type's counter only in
// the step that grabs one of its crumbs, by one, with E_CRUMB_WAS_GRABBED
// and (Pill, Locked) one ACTION_FUNCTION call; F_GAME_GOT_ALL_ITEMS only
// once the inventory is complete (U-inventory-01 for the grabs; from the
// ADD_TO_INVENTORY step on, U-inventory-01-all, SKIP #172). Checks go to
// per-case accumulators, reported through rt at the end. The code is kept
// small: on 128K all of it is home code, which must end below 0xC000.
//
// Expected values come from the game data (game_data/, game_config.extra)
// and the documented semantics (doc/DATAGEN.md ITEM, CRUMB, CRUMB_TYPE,
// INVENTORY_AREA; doc/GAME-EVENTS.md), never from the engine code under
// test. The items' masks are the INVENTORY_ITEM_<NAME> constants, the
// documented way to name an item (DATAGEN.md, CRUMB_TYPE REQUIRED_ITEMS);
// the program checks that they are 16 different single bits.

#include <stdint.h>
#include <stdlib.h>
#include <intrinsic.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/inventory.h"
#include "rage1/crumb.h"
#include "rage1/map.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values (game data)
////////////////////////////////////////////////////////////////////////////////

// 16 items: I00-I13 on Screen01, I14-I15 on Screen02 (game_data/map)
#define NUM_ITEMS	16
#define ALL_ITEMS	0xFFFF
static const uint16_t item_mask[ NUM_ITEMS ] = {
    INVENTORY_ITEM_I00, INVENTORY_ITEM_I01, INVENTORY_ITEM_I02, INVENTORY_ITEM_I03,
    INVENTORY_ITEM_I04, INVENTORY_ITEM_I05, INVENTORY_ITEM_I06, INVENTORY_ITEM_I07,
    INVENTORY_ITEM_I08, INVENTORY_ITEM_I09, INVENTORY_ITEM_I10, INVENTORY_ITEM_I11,
    INVENTORY_ITEM_I12, INVENTORY_ITEM_I13, INVENTORY_ITEM_I14, INVENTORY_ITEM_I15,
};
static const uint8_t item_row[ NUM_ITEMS ] = { 2, 2, 2, 2, 2, 2, 2, 6, 6, 6, 6, 6, 6, 6, 2, 2 };
static const uint8_t item_col[ NUM_ITEMS ] = { 2, 6, 10, 14, 18, 22, 26, 2, 6, 10, 14, 18, 22, 26, 2, 6 };
#define ITEMS_S1	14	// I00-I13 on Screen01, the rest on Screen02

// btiles (game_data/btiles): every pixel row of item Inn's btile is the
// byte 0x81 + nn; items are INK_YELLOW | PAPER_BLACK | BRIGHT
#define ITEM_PIX( k )	( 0x81 + ( k ) )
#define ITEM_ATTR	( 0x06 | 0x00 | 0x40 )
#define PILL_PIX	0x3C
#define PILL_ATTR	( 0x04 | 0x00 | 0x40 )	// INK_GREEN | PAPER_BLACK | BRIGHT
#define CTL_PIX		0x18
#define CTL_ATTR	( 0x07 | 0x00 )		// INK_WHITE | PAPER_BLACK
#define LOCK_PIX	0x7E
#define LOCK_ATTR	( 0x03 | 0x00 | 0x40 )	// INK_MAGENTA | PAPER_BLACK | BRIGHT
// an empty cell: DEFAULT_BG_ATTR (INK_CYAN | PAPER_BLACK), no pixels
#define BG_ATTR		( 0x05 | 0x00 )

// crumbs on Screen01: Pill P1, P2; Locked L with its controls C1 (right of
// it) and C2 (left of it). The hero put at L's cell touches L and C1; put
// one cell to the left, C2 and L (2x2 cells; 3x3 on SP1 before #234).
#define L_ROW		14
#define L_COL		14
#define C2_COL		13

// INVENTORY_AREA (game_config.extra): row 22, cols 6-25
#define INV_ROW		22
#define INV_LEFT	6
#define INV_CELLS	20

// the parking spot: hero start on both screens and warp destination
#define PARK_X		216
#define PARK_Y		144

// bounds, in iterations (each at least one frame)
#define TIMEOUT		100	// a grab that does not come
#define NEG_WAIT	50	// hero kept on a crumb that must stay
#define SETTLE		3	// redraw and screen update after a change
#define REVISIT_WAIT	20	// hero kept on a grabbed asset's cell

////////////////////////////////////////////////////////////////////////////////
// per-case accounting
////////////////////////////////////////////////////////////////////////////////

enum { C01, C01ALL, C02, C03, C04, NCASES };
static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];

// a check: id is ID( case, check number ), check numbers below 50
#define ID( c, n )	( (uint8_t) ( (c) * 50 + (n) ) )

static void chk16( uint8_t id, uint16_t got, uint16_t want ) __z88dk_callee {
    uint8_t c;
    if ( got == want )
        return;
    c = id / 50;
    if ( ! acc[ c ].fails ) {
        acc[ c ].check = id % 50;
        acc[ c ].got = got;
        acc[ c ].want = want;
    }
    if ( acc[ c ].fails < 255 )
        acc[ c ].fails++;
}

static void chk( uint8_t id, uint8_t cond ) __z88dk_callee {
    chk16( id, cond ? 1 : 0, 1 );
}

static void replay( uint8_t c ) {
    uint8_t i;
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
}

static void report( uint8_t c, const char *id ) {
    rt_case_begin( id );
    replay( c );
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// screen
////////////////////////////////////////////////////////////////////////////////

// 1 if the cell shows a 1x1 btile whose 8 pixel rows are all byte b, with
// attribute a (b 0, a BG_ATTR: an empty cell)
static uint8_t cell_is( uint8_t row, uint8_t col, uint8_t b, uint8_t a ) {
    uint8_t l;
    uint8_t *p = (uint8_t *) ( 0x4000 + ( (uint16_t) ( row & 0x18 ) << 8 ) + ( ( row & 7 ) << 5 ) + col );
    if ( *( (uint8_t *) 0x5800 + (uint16_t) row * 32 + col ) != a )
        return 0;
    for ( l = 0; l < 8; l++, p += 0x100 )
        if ( *p != b )
            return 0;
    return 1;
}

#define cell_is_blank( r, c )	cell_is( ( r ), ( c ), 0, BG_ATTR )

// the INVENTORY_AREA shows exactly the items of mask want, each once, and
// blank cells; the order is not documented, so any. Checks: every cell is
// blank or one item not shown before (check n), and the items shown are
// the wanted ones (check n + 1; got/want: bit k for item Ikk).
static void check_inventory_area( uint8_t c, uint16_t want, uint8_t n ) {
    uint8_t i, k, p, bad = 0;
    uint16_t seen = 0, want_k = 0;
    for ( i = INV_LEFT; i < INV_LEFT + INV_CELLS; i++ ) {
        if ( cell_is_blank( INV_ROW, i ) )
            continue;
        p = *(uint8_t *) ( 0x4000 + ( (uint16_t) ( INV_ROW & 0x18 ) << 8 ) + ( ( INV_ROW & 7 ) << 5 ) + i );
        k = p - ITEM_PIX( 0 );
        if ( k >= NUM_ITEMS || ! cell_is( INV_ROW, i, p, ITEM_ATTR ) || ( seen & ( 1 << k ) ) )
            bad++;
        else
            seen |= ( 1 << k );
    }
    for ( k = 0; k < NUM_ITEMS; k++ )
        if ( want & item_mask[ k ] )
            want_k |= ( 1 << k );
    chk16( ID( c, n ), bad, 0 );
    chk16( ID( c, n + 1 ), seen, want_k );
}

////////////////////////////////////////////////////////////////////////////////
// crumbs
////////////////////////////////////////////////////////////////////////////////

// crumb action functions (CRUMB_TYPE ACTION_FUNCTION; the argument type is
// the one of datagen's generated prototype, see TEST-PLAN.md 6.10)
static uint8_t pill_calls, locked_calls;

void inv_pill_action( struct crumb_info_s *c ) {
    (void) c;
    pill_calls++;
}

void inv_locked_action( struct crumb_info_s *c ) {
    (void) c;
    locked_calls++;
}

static uint16_t count( uint8_t t ) __z88dk_fastcall {
    return all_crumb_types[ t ].counter;
}
#define COUNT( t )	count( t )
#define TYPE_CASE( t )	( ( t ) == CRUMB_TYPE_PILL ? C03 : C04 )

// the crumbs of Screen01 (game_data/map/Screen01.gdata): cell, btile byte
// and attribute (game_data/btiles/Crumbs.gdata), type, and the column the
// hero is put at to grab it (C1: at L, so that it touches L too)
enum { CR_P1, CR_P2, CR_L, CR_C1, CR_C2, NCRUMBS };
static const struct crumb_s {
    uint8_t row, col, pix, attr, type, hcol;
} crumb[ NCRUMBS ] = {
    { 10, 2, 0x3C, 0x04 | 0x40, CRUMB_TYPE_PILL, 2 },		// INK_GREEN | BRIGHT
    { 10, 6, 0x3C, 0x04 | 0x40, CRUMB_TYPE_PILL, 6 },
    { L_ROW, L_COL, 0x7E, 0x03 | 0x40, CRUMB_TYPE_LOCKED, L_COL },	// INK_MAGENTA | BRIGHT
    { L_ROW, 15, 0x18, 0x07, CRUMB_TYPE_CTL, L_COL },		// INK_WHITE
    { L_ROW, C2_COL, 0x18, 0x07, CRUMB_TYPE_CTL, C2_COL },
};

static uint8_t exp_crumbs;		// bit n: crumb n grabbed

// each crumb is drawn if not grabbed, blank if grabbed (got: 100 + n)
static void check_crumbs( uint8_t n ) {
    uint8_t i, ok;
    for ( i = 0; i < NCRUMBS; i++ ) {
        if ( exp_crumbs & ( 1 << i ) )
            ok = cell_is_blank( crumb[ i ].row, crumb[ i ].col );
        else
            ok = cell_is( crumb[ i ].row, crumb[ i ].col, crumb[ i ].pix, crumb[ i ].attr );
        chk16( ID( TYPE_CASE( crumb[ i ].type ), n ), ok ? 0 : 100 + i, 0 );
    }
}

////////////////////////////////////////////////////////////////////////////////
// steps
////////////////////////////////////////////////////////////////////////////////

enum {
    OP_ITEM,		// arg: item number; grab it
    OP_CRUMB,		// arg: crumb; grab it
    OP_LOCK_NEG,	// arg: Ctl crumb; it is grabbed, Locked must stay
    OP_WARP,		// arg: user flag (0x01 to Screen02, 0x02 back)
    OP_REVISIT1,	// back on Screen01: everything grabbed stays gone
    OP_REVISIT2,	// back on Screen02: the same
    OP_ADD,		// arg: user flag; I15 dropped, ADD_TO_INVENTORY brings it
};

static const uint8_t prog[][ 2 ] = {
    { OP_LOCK_NEG, CR_C1 },		// nothing owned
    { OP_ITEM, 0 },
    { OP_LOCK_NEG, CR_C2 },		// I00 only
    { OP_ITEM, 1 },
    { OP_CRUMB, CR_L },			// I00 and I01
    { OP_ITEM, 2 }, { OP_ITEM, 3 }, { OP_ITEM, 4 }, { OP_ITEM, 5 },
    { OP_ITEM, 6 }, { OP_ITEM, 7 }, { OP_ITEM, 8 }, { OP_ITEM, 9 },
    { OP_ITEM, 10 }, { OP_ITEM, 11 }, { OP_ITEM, 12 }, { OP_ITEM, 13 },
    { OP_CRUMB, CR_P1 }, { OP_CRUMB, CR_P2 },
    { OP_WARP, 0x01 },
    { OP_ITEM, 14 }, { OP_ITEM, 15 },	// the last one completes the inventory
    { OP_WARP, 0x02 },
    { OP_REVISIT1, 0 },
    { OP_WARP, 0x01 },
    { OP_REVISIT2, 0 },
    { OP_ADD, 0x04 },			// U-inventory-01-all, #172
};
#define NUM_STEPS	( sizeof( prog ) / sizeof( prog[ 0 ] ) )

// cells the hero is kept on in the revisits: P1, I00, L; I14
static const uint8_t revisit[][ 2 ] = { { 10, 2 }, { 2, 2 }, { L_ROW, L_COL }, { 2, 2 } };

enum { PH_SETUP, PH_WAIT, PH_SETTLE };

static uint8_t step, op, arg, phase, wait, sub, done, ran_once;
static const struct crumb_s *cr;	// the step's crumb (OP_CRUMB, OP_LOCK_NEG)
static uint16_t base;			// a counter (or the screen) at the setup

// model
static uint16_t exp_owned;		// items grabbed so far
static uint8_t items_grabbed;		// OP_ITEM steps whose grab came
static uint16_t prev_owned;
static uint16_t prev_count[ CRUMB_NUM_TYPES ];

#define OWNED		( game_state.inventory.owned_items )
#define ALL_FLAG	( GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ) ? 1 : 0 )

static void place_hero_at_cell( uint8_t row, uint8_t col ) {
    hero_set_position_x( &game_state.hero, col * 8 );
    hero_set_position_y( &game_state.hero, row * 8 );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

// U-inventory-01: the items of the current screen are drawn if not grabbed
// and blank if grabbed (got: 100 + the item number), and the
// INVENTORY_AREA shows the items grabbed (checks n, n + 1, n + 2)
static void check_items_on_screen( uint8_t n ) {
    uint8_t k, ok, last;
    k = ( game_state.current_screen == MAP_INITIAL_SCREEN ) ? 0 : ITEMS_S1;
    last = k ? NUM_ITEMS : ITEMS_S1;
    for ( ; k < last; k++ ) {
        if ( exp_owned & item_mask[ k ] )
            ok = cell_is_blank( item_row[ k ], item_col[ k ] );
        else
            ok = cell_is( item_row[ k ], item_col[ k ], ITEM_PIX( k ), ITEM_ATTR );
        chk16( ID( C01, n ), ok ? 0 : 100 + k, 0 );
    }
    check_inventory_area( C01, exp_owned, n + 1 );
}

// the start: nothing owned, nothing grabbed, everything drawn
static void check_start( void ) {
    uint8_t k, j;
    uint16_t any = 0;

    // the 16 item masks are 16 different single bits (so the 16 items fit
    // the owned mask)
    for ( k = 0; k < NUM_ITEMS; k++ ) {
        chk( ID( C02, 1 ), item_mask[ k ] && ! ( item_mask[ k ] & ( item_mask[ k ] - 1 ) ) );
        for ( j = 0; j < k; j++ )
            chk( ID( C02, 2 ), item_mask[ j ] != item_mask[ k ] );
        any |= item_mask[ k ];
    }
    chk16( ID( C02, 3 ), any, ALL_ITEMS );

    chk16( ID( C01, 1 ), OWNED, 0 );
    chk16( ID( C01, 40 ), ALL_FLAG, 0 );
    check_items_on_screen( 2 );
    for ( k = 0; k < CRUMB_NUM_TYPES; k++ )
        chk16( ID( TYPE_CASE( k ), 1 ), COUNT( k ), 0 );
    check_crumbs( 2 );
}

// every iteration: what changed must be what the current step expects
static void check_iteration( void ) {
    uint8_t waiting = ( phase == PH_WAIT );
    uint16_t owned = OWNED;
    uint8_t ev_item = GET_GAME_EVENT( E_ITEM_WAS_GRABBED ) ? 1 : 0;
    uint8_t t, c, changed = 0;
    // the crumb type the step may grab (none: 0xFF)
    uint8_t step_type = ( waiting && ( op == OP_CRUMB || op == OP_LOCK_NEG ) ) ? cr->type : 0xFF;

    // items: the owned mask changes only by the step's grab, by the item's
    // bit, with E_ITEM_WAS_GRABBED; the event never comes without a grab
    if ( op == OP_ADD ) {
        // not a grab: the flow action adds the item (U-inventory-01-all)
        if ( owned != prev_owned )
            chk16( ID( C01ALL, 5 ), owned, ALL_ITEMS );
    } else if ( owned != prev_owned ) {
        if ( op == OP_ITEM && waiting ) {
            chk16( ID( C01, 30 ), owned, prev_owned | item_mask[ arg ] );
            chk( ID( C01, 31 ), ev_item );
        } else
            chk16( ID( C01, 32 ), owned, prev_owned );
    } else
        chk( ID( C01, 33 ), ! ev_item );
    prev_owned = owned;

    // F_GAME_GOT_ALL_ITEMS set exactly when every item is owned
    // (U-inventory-01 while items are only grabbed; from the ADD_TO_INVENTORY
    // step on, U-inventory-01-all)
    if ( op == OP_ADD )
        chk16( ID( C01ALL, 2 ), ALL_FLAG, owned == ALL_ITEMS );
    else
        chk16( ID( C01, 41 ), ALL_FLAG, owned == ALL_ITEMS );

    // crumbs: a type's counter changes only in a step that grabs one of
    // its crumbs, by one
    for ( t = 0; t < CRUMB_NUM_TYPES; t++ ) {
        if ( COUNT( t ) == prev_count[ t ] )
            continue;
        c = TYPE_CASE( t );
        chk16( ID( c, 10 ), t, step_type );
        chk16( ID( c, 11 ), COUNT( t ), prev_count[ t ] + 1 );
        prev_count[ t ] = COUNT( t );
        changed = 1;
    }
    // the ACTION_FUNCTION is called once per grab of its type, and only then
    chk16( ID( C03, 12 ), pill_calls, COUNT( CRUMB_TYPE_PILL ) );
    chk16( ID( C04, 12 ), locked_calls, COUNT( CRUMB_TYPE_LOCKED ) );
    // E_CRUMB_WAS_GRABBED in the iteration of a crumb grab, and only then
    chk16( ID( ( op == OP_CRUMB && arg != CR_L ) ? C03 : C04, 30 ), GET_GAME_EVENT( E_CRUMB_WAS_GRABBED ) ? 1 : 0, changed );
}

static void setup( void ) {
    wait = 0;
    sub = 0;
    switch ( op ) {
        case OP_ITEM:
            place_hero_at_cell( item_row[ arg ], item_col[ arg ] );
            break;
        case OP_CRUMB:
        case OP_LOCK_NEG:
            base = COUNT( cr->type );
            place_hero_at_cell( cr->row, cr->hcol );
            break;
        case OP_ADD:
            // the inventory is made incomplete again (directly: removing
            // an item has no documented effect on the flag), and a
            // GAME_LOOP rule completes it with ADD_TO_INVENTORY
            OWNED &= ~INVENTORY_ITEM_I15;
            RESET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS );
            prev_owned = OWNED;
            // fall through
        case OP_WARP:
            base = game_state.current_screen;
            SET_USER_FLAG( arg );
            break;
        default:	// revisits: the hero is parked by the warp
            break;
    }
}

// the screen of a revisit: everything grabbed on it is still gone
static void revisit_check( void ) {
    check_items_on_screen( 14 );
    if ( op == OP_REVISIT1 )
        check_crumbs( 20 );
}

// PH_WAIT: 1 when the step's event has come (or timed out)
static uint8_t wait_done( void ) {
    uint8_t c;

    if ( op == OP_ITEM ) {
        if ( OWNED & item_mask[ arg ] ) {
            exp_owned |= item_mask[ arg ];
            items_grabbed++;
            // the grab that completes the inventory sets the flag
            if ( exp_owned == ALL_ITEMS )
                chk16( ID( C01, 42 ), ALL_FLAG, 1 );
            return 1;
        }
        if ( ++wait > TIMEOUT ) {
            chk16( ID( C01, 34 ), 200 + arg, 0 );	// never grabbed
            return 1;
        }
        return 0;
    }

    if ( op == OP_CRUMB || ( op == OP_LOCK_NEG && ! sub ) ) {
        // the crumb (or, OP_LOCK_NEG, the control crumb under the hero
        // with Locked, which shows that the tile check ran over Locked)
        if ( COUNT( cr->type ) != base ) {
            exp_crumbs |= ( 1 << arg );
            if ( op == OP_CRUMB )
                return 1;
            sub = 1;
            wait = 0;
        } else if ( ++wait > TIMEOUT ) {
            chk16( ID( TYPE_CASE( cr->type ), 20 ), 200 + arg, 0 );	// never grabbed
            return 1;
        }
        return 0;
    }

    if ( op == OP_LOCK_NEG ) {
        // NEG_WAIT more iterations on Locked: not grabbed without all its
        // required items
        if ( ++wait < NEG_WAIT )
            return 0;
        chk16( ID( C04, 21 ), COUNT( CRUMB_TYPE_LOCKED ), 0 );
        return 1;
    }

    if ( op == OP_WARP || op == OP_ADD ) {
        if ( op == OP_WARP ? game_state.current_screen != base : OWNED == ALL_ITEMS ) {
            // OP_ADD: completing the inventory with ADD_TO_INVENTORY sets
            // the flag too (#172, under investigation)
            if ( op == OP_ADD )
                chk16( ID( C01ALL, 6 ), ALL_FLAG, 1 );
            return 1;
        }
        if ( ++wait > TIMEOUT ) {
            // no warp, or the rule never ran
            chk16( ID( op == OP_WARP ? C01 : C01ALL, 35 ), 200 + arg, 0 );
            return 1;
        }
        return 0;
    }

    // revisits: wait, check the screen, then keep the hero on each
    // grabbed asset's cell for a while
    if ( ++wait < REVISIT_WAIT )
        return 0;
    wait = 0;
    if ( ! sub )
        revisit_check();
    if ( sub < ( op == OP_REVISIT1 ? 3 : 1 ) ) {
        c = sub + ( op == OP_REVISIT1 ? 0 : 3 );
        place_hero_at_cell( revisit[ c ][ 0 ], revisit[ c ][ 1 ] );
        sub++;
        return 0;
    }
    return 1;
}

// PH_SETTLE end: the screen after the step, with the hero parked
static void after_checks( void ) {
    if ( op == OP_ITEM || op == OP_WARP )
        check_items_on_screen( 6 );
    else if ( op == OP_CRUMB || op == OP_LOCK_NEG )
        check_crumbs( 18 );
    else if ( op != OP_ADD )
        revisit_check();
}

////////////////////////////////////////////////////////////////////////////////
// report and hooks
////////////////////////////////////////////////////////////////////////////////

static void report_and_finish( void ) {
    // U-inventory-02: all 16 items grabbed, the whole mask, all shown
    chk16( ID( C02, 4 ), items_grabbed, NUM_ITEMS );
    chk16( ID( C02, 5 ), OWNED, ALL_ITEMS );
    check_inventory_area( C02, ALL_ITEMS, 6 );
    chk16( ID( C01ALL, 4 ), ALL_FLAG, 1 );
    // two Pill grabs, one Locked grab, two Ctl grabs in all
    chk16( ID( C03, 21 ), COUNT( CRUMB_TYPE_PILL ), 2 );
    chk16( ID( C04, 34 ), COUNT( CRUMB_TYPE_LOCKED ), 1 );
    chk16( ID( C04, 35 ), COUNT( CRUMB_TYPE_CTL ), 2 );

    report( C01, "U-inventory-01" );
    // the all-items flag set by ADD_TO_INVENTORY: under investigation (#172)
    rt_case_begin( "U-inventory-01-all" );
    replay( C01ALL );
    rt_case_skip( "#172" );
    report( C02, "U-inventory-02" );
    report( C03, "U-inventory-03" );
    report( C04, "U-inventory-04" );
    done = 1;
    rt_done();
}

static void load_step( void ) {
    op = prog[ step ][ 0 ];
    arg = prog[ step ][ 1 ];
    cr = &crumb[ arg ];	// only used by the crumb steps
    phase = PH_SETUP;
}

void inv_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    // USER_GAME_INIT runs once per game: only the first game is tested
    if ( ran_once )
        return;
    ran_once = 1;
    step = 0;
    load_step();
}

void inv_user_game_loop( void ) {
    static uint8_t started;

    if ( done )
        return;

    // the first iterations draw the screen (F_GAME_START)
    if ( started < SETTLE ) {
        if ( ++started == SETTLE )
            check_start();
        intrinsic_halt();
        return;
    }

    check_iteration();

    if ( phase == PH_SETUP ) {
        setup();
        phase = PH_WAIT;
    } else if ( phase == PH_WAIT ) {
        if ( wait_done() ) {
            hero_set_position_x( &game_state.hero, PARK_X );
            hero_set_position_y( &game_state.hero, PARK_Y );
            SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
            wait = 0;
            phase = PH_SETTLE;
        }
    } else if ( ++wait >= SETTLE ) {
        after_checks();
        if ( ++step < NUM_STEPS )
            load_step();
        else
            report_and_finish();
    }

    // every iteration takes at least one frame
    if ( ! done )
        intrinsic_halt();
}

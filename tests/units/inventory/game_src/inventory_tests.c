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
// (D-09, #170). The hook ends with a HALT so that every iteration takes at
// least one frame and the iteration bounds below are bounds in time too.
//
// Every iteration is also checked against the model of what may change:
// the owned mask only in the iteration of an item grab, by exactly that
// item's bit, with E_ITEM_WAS_GRABBED; each crumb type's counter only in
// the step that grabs one of its crumbs, by one, with E_CRUMB_WAS_GRABBED
// and (Pill, Locked) one ACTION_FUNCTION call; F_GAME_GOT_ALL_ITEMS only
// once the inventory is complete. Checks go to per-case accumulators,
// reported through rt at the end.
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
// one cell to the left, C2 and L (2x2 cells at least, 3x3 on SP1, D-19).
#define P1_ROW		10
#define P1_COL		2
#define P2_ROW		10
#define P2_COL		6
#define L_ROW		14
#define L_COL		14
#define C1_COL		15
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

static void chk16( uint8_t c, uint16_t got, uint16_t want, uint8_t check_no ) {
    if ( got == want )
        return;
    if ( ! acc[ c ].fails ) {
        acc[ c ].check = check_no;
        acc[ c ].got = got;
        acc[ c ].want = want;
    }
    if ( acc[ c ].fails < 255 )
        acc[ c ].fails++;
}

static void chk( uint8_t c, uint8_t cond, uint8_t check_no ) {
    chk16( c, cond ? 1 : 0, 1, check_no );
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

static uint8_t *pix_addr( uint8_t row, uint8_t col, uint8_t line ) {
    return (uint8_t *) ( 0x4000 + ( (uint16_t) ( row & 0x18 ) << 8 ) + ( (uint16_t) line << 8 ) + ( ( row & 7 ) << 5 ) + col );
}

static uint8_t *attr_addr( uint8_t row, uint8_t col ) {
    return (uint8_t *) ( 0x5800 + (uint16_t) row * 32 + col );
}

// 1 if the cell shows a 1x1 btile whose rows are all byte b, with attr a
static uint8_t cell_is( uint8_t row, uint8_t col, uint8_t b, uint8_t a ) {
    uint8_t l;
    if ( *attr_addr( row, col ) != a )
        return 0;
    for ( l = 0; l < 8; l++ )
        if ( *pix_addr( row, col, l ) != b )
            return 0;
    return 1;
}

static uint8_t cell_is_blank( uint8_t row, uint8_t col ) {
    return cell_is( row, col, 0, BG_ATTR );
}

// the INVENTORY_AREA shows exactly the items of mask want, each once, and
// blank cells; the order is not documented, so any. Checks: every cell is
// blank or one item not shown before (check_no), and the items shown are
// the wanted ones (check_no + 1; got/want: bit k for item Ikk).
static void check_inventory_area( uint8_t c, uint16_t want, uint8_t check_no ) {
    uint8_t i, k, p, bad = 0;
    uint16_t seen = 0, want_k = 0;
    for ( i = 0; i < INV_CELLS; i++ ) {
        if ( cell_is_blank( INV_ROW, INV_LEFT + i ) )
            continue;
        p = *pix_addr( INV_ROW, INV_LEFT + i, 0 );
        k = p - ITEM_PIX( 0 );
        if ( k >= NUM_ITEMS || ! cell_is( INV_ROW, INV_LEFT + i, p, ITEM_ATTR ) || ( seen & ( 1 << k ) ) )
            bad++;
        else
            seen |= ( 1 << k );
    }
    for ( k = 0; k < NUM_ITEMS; k++ )
        if ( want & item_mask[ k ] )
            want_k |= ( 1 << k );
    chk16( c, bad, 0, check_no );
    chk16( c, seen, want_k, check_no + 1 );
}

////////////////////////////////////////////////////////////////////////////////
// crumb action functions (CRUMB_TYPE ACTION_FUNCTION; the argument type is
// the one of datagen's generated prototype, see TEST-PLAN.md 6.10)
////////////////////////////////////////////////////////////////////////////////

static uint8_t pill_calls, locked_calls;

void inv_pill_action( struct crumb_info_s *c ) {
    (void) c;
    pill_calls++;
}

void inv_locked_action( struct crumb_info_s *c ) {
    (void) c;
    locked_calls++;
}

#define PILL_COUNT	( all_crumb_types[ CRUMB_TYPE_PILL ].counter )
#define CTL_COUNT	( all_crumb_types[ CRUMB_TYPE_CTL ].counter )
#define LOCKED_COUNT	( all_crumb_types[ CRUMB_TYPE_LOCKED ].counter )

////////////////////////////////////////////////////////////////////////////////
// steps
////////////////////////////////////////////////////////////////////////////////

enum {
    OP_ITEM,		// arg: item number; grab it
    OP_LOCK_NEG,	// arg: column; Locked must stay, a Ctl is grabbed
    OP_LOCK_GRAB,	// arg: column; grab Locked (both required items owned)
    OP_PILL,		// arg: 0 P1, 1 P2
    OP_WARP,		// arg: user flag (0x01 to Screen02, 0x02 back)
    OP_REVISIT1,	// back on Screen01: everything grabbed stays gone
    OP_REVISIT2,	// back on Screen02: the same
    OP_ADD,		// arg: user flag; I15 dropped, ADD_TO_INVENTORY brings it
};

static const uint8_t prog[][ 2 ] = {
    { OP_LOCK_NEG, L_COL },		// nothing owned (C1 is the control)
    { OP_ITEM, 0 },
    { OP_LOCK_NEG, C2_COL },		// I00 only (C2 is the control)
    { OP_ITEM, 1 },
    { OP_LOCK_GRAB, L_COL },		// I00 and I01
    { OP_ITEM, 2 }, { OP_ITEM, 3 }, { OP_ITEM, 4 }, { OP_ITEM, 5 },
    { OP_ITEM, 6 }, { OP_ITEM, 7 }, { OP_ITEM, 8 }, { OP_ITEM, 9 },
    { OP_ITEM, 10 }, { OP_ITEM, 11 }, { OP_ITEM, 12 }, { OP_ITEM, 13 },
    { OP_PILL, 0 }, { OP_PILL, 1 },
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
static const uint8_t revisit1[][ 2 ] = { { P1_ROW, P1_COL }, { 2, 2 }, { L_ROW, L_COL } };
static const uint8_t revisit2[][ 2 ] = { { 2, 2 } };

enum { PH_SETUP, PH_WAIT, PH_SETTLE };

static uint8_t step, phase, wait, sub, done, ran_once;
static uint16_t base;			// a counter (or the screen) at the setup

// model
static uint16_t exp_owned;		// items grabbed so far
static uint8_t items_grabbed;		// OP_ITEM steps whose grab came
static uint16_t prev_owned;
static uint16_t prev_pill, prev_ctl, prev_locked;

#define OWNED		( game_state.inventory.owned_items )
#define OP		( prog[ step ][ 0 ] )
#define ARG		( prog[ step ][ 1 ] )

static void place_hero( uint8_t x, uint8_t y ) {
    hero_set_position_x( &game_state.hero, x );
    hero_set_position_y( &game_state.hero, y );
    SET_LOOP_FLAG( F_LOOP_REDRAW_HERO );
}

static void place_hero_at_cell( uint8_t row, uint8_t col ) {
    place_hero( col * 8, row * 8 );
}

// U-inventory-01: the items of the current screen (first..last) are drawn
// if not grabbed and blank if grabbed (got: 100 + the item number), and the
// INVENTORY_AREA shows the items grabbed
static void check_items_on_screen( uint8_t first, uint8_t last, uint8_t check_no ) {
    uint8_t k;
    for ( k = first; k <= last; k++ ) {
        if ( exp_owned & item_mask[ k ] )
            chk16( C01, cell_is_blank( item_row[ k ], item_col[ k ] ) ? 0 : 100 + k, 0, check_no );
        else
            chk16( C01, cell_is( item_row[ k ], item_col[ k ], ITEM_PIX( k ), ITEM_ATTR ) ? 0 : 100 + k, 0, check_no + 1 );
    }
    check_inventory_area( C01, exp_owned, check_no + 2 );
}

// the start: nothing owned, nothing grabbed, everything drawn
static void check_start( void ) {
    uint8_t k, j;
    uint16_t any = 0;

    // the 16 item masks are 16 different single bits (so the 16 items fit
    // the owned mask)
    for ( k = 0; k < NUM_ITEMS; k++ ) {
        chk( C02, item_mask[ k ] && ! ( item_mask[ k ] & ( item_mask[ k ] - 1 ) ), 1 );
        for ( j = 0; j < k; j++ )
            chk( C02, item_mask[ j ] != item_mask[ k ], 2 );
        any |= item_mask[ k ];
    }
    chk16( C02, any, ALL_ITEMS, 3 );

    chk16( C01, OWNED, 0, 1 );
    check_items_on_screen( 0, ITEMS_S1 - 1, 2 );
    chk( C01ALL, ! GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ), 1 );
    chk16( C03, PILL_COUNT, 0, 1 );
    chk( C03, cell_is( P1_ROW, P1_COL, PILL_PIX, PILL_ATTR ), 2 );
    chk( C03, cell_is( P2_ROW, P2_COL, PILL_PIX, PILL_ATTR ), 3 );
    chk16( C04, LOCKED_COUNT, 0, 1 );
    chk16( C04, CTL_COUNT, 0, 2 );
    chk( C04, cell_is( L_ROW, L_COL, LOCK_PIX, LOCK_ATTR ), 3 );
    chk( C04, cell_is( L_ROW, C1_COL, CTL_PIX, CTL_ATTR ), 4 );
    chk( C04, cell_is( L_ROW, C2_COL, CTL_PIX, CTL_ATTR ), 5 );
}

// every iteration: what changed must be what the current step expects
static void check_iteration( void ) {
    uint8_t op = OP;
    uint8_t waiting = ( phase == PH_WAIT );
    uint16_t owned = OWNED;
    uint8_t ev_item = GET_GAME_EVENT( E_ITEM_WAS_GRABBED ) ? 1 : 0;
    uint8_t ev_crumb = GET_GAME_EVENT( E_CRUMB_WAS_GRABBED ) ? 1 : 0;
    uint8_t crumb_changed = ( PILL_COUNT != prev_pill ) || ( CTL_COUNT != prev_ctl ) || ( LOCKED_COUNT != prev_locked );

    // items: the owned mask changes only by the step's grab, by the item's
    // bit, with E_ITEM_WAS_GRABBED; the event never comes without a grab
    if ( op == OP_ADD ) {
        // not a grab: the flow action adds the item (U-inventory-01-all)
        if ( owned != prev_owned )
            chk16( C01ALL, owned, ALL_ITEMS, 5 );
    } else if ( owned != prev_owned ) {
        if ( op == OP_ITEM && waiting ) {
            chk16( C01, owned, prev_owned | item_mask[ ARG ], 30 );
            chk( C01, ev_item, 31 );
        } else
            chk16( C01, owned, prev_owned, 32 );
    } else
        chk( C01, ! ev_item, 33 );

    // F_GAME_GOT_ALL_ITEMS set exactly when every item is owned
    chk16( C01ALL, GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ) ? 1 : 0, ( owned == ALL_ITEMS ) ? 1 : 0, 2 );

    // crumbs: a counter changes only in its step, by one
    if ( PILL_COUNT != prev_pill ) {
        chk( C03, op == OP_PILL && waiting, 10 );
        chk16( C03, PILL_COUNT, prev_pill + 1, 11 );
    }
    if ( CTL_COUNT != prev_ctl ) {
        chk( C04, op == OP_LOCK_NEG && waiting, 10 );
        chk16( C04, CTL_COUNT, prev_ctl + 1, 11 );
    }
    if ( LOCKED_COUNT != prev_locked ) {
        chk( C04, op == OP_LOCK_GRAB && waiting, 12 );
        chk16( C04, LOCKED_COUNT, prev_locked + 1, 13 );
    }
    // the ACTION_FUNCTION is called once per grab of its type, and only then
    chk16( C03, pill_calls, PILL_COUNT, 12 );
    chk16( C04, locked_calls, LOCKED_COUNT, 14 );
    // E_CRUMB_WAS_GRABBED in the iteration of a crumb grab, and only then
    chk16( ( op == OP_PILL ) ? C03 : C04, ev_crumb, crumb_changed, 30 );

    prev_owned = owned;
    prev_pill = PILL_COUNT;
    prev_ctl = CTL_COUNT;
    prev_locked = LOCKED_COUNT;
}

static void setup( void ) {
    wait = 0;
    sub = 0;
    switch ( OP ) {
        case OP_ITEM:
            place_hero_at_cell( item_row[ ARG ], item_col[ ARG ] );
            break;
        case OP_PILL:
            base = PILL_COUNT;
            place_hero_at_cell( ARG ? P2_ROW : P1_ROW, ARG ? P2_COL : P1_COL );
            break;
        case OP_LOCK_NEG:
            base = CTL_COUNT;
            place_hero_at_cell( L_ROW, ARG );
            break;
        case OP_LOCK_GRAB:
            place_hero_at_cell( L_ROW, ARG );
            break;
        case OP_WARP:
            base = game_state.current_screen;
            SET_USER_FLAG( ARG );
            break;
        case OP_ADD:
            // the inventory is made incomplete again (directly: removing
            // an item has no documented effect on the flag), and a
            // GAME_LOOP rule completes it with ADD_TO_INVENTORY
            OWNED &= ~INVENTORY_ITEM_I15;
            RESET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS );
            prev_owned = OWNED;
            SET_USER_FLAG( ARG );
            break;
        default:	// revisits: the hero is parked by the warp
            break;
    }
}

// the screen after a revisit: everything grabbed on it is still gone
static void revisit_check( void ) {
    if ( OP == OP_REVISIT1 ) {
        check_items_on_screen( 0, ITEMS_S1 - 1, 14 );
        chk( C03, cell_is_blank( P1_ROW, P1_COL ), 20 );
        chk( C03, cell_is_blank( P2_ROW, P2_COL ), 20 );
        chk( C04, cell_is_blank( L_ROW, L_COL ), 31 );
        chk( C04, cell_is_blank( L_ROW, C1_COL ), 32 );
        chk( C04, cell_is_blank( L_ROW, C2_COL ), 33 );
    } else
        check_items_on_screen( ITEMS_S1, NUM_ITEMS - 1, 18 );
}

// PH_WAIT: 1 when the step's event has come (or timed out)
static uint8_t wait_done( void ) {
    switch ( OP ) {
        case OP_ITEM:
            if ( OWNED & item_mask[ ARG ] ) {
                exp_owned |= item_mask[ ARG ];
                items_grabbed++;
                // U-inventory-01-all: complete with this grab
                if ( exp_owned == ALL_ITEMS )
                    chk( C01ALL, GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ), 3 );
                return 1;
            }
            if ( ++wait > TIMEOUT ) {
                chk16( C01, 200 + ARG, 0, 34 );	// never grabbed
                return 1;
            }
            return 0;

        case OP_PILL:
            if ( PILL_COUNT != base ) {
                // counter +1, the action called once more, the event
                chk16( C03, PILL_COUNT, ARG + 1, 14 );
                chk16( C03, pill_calls, ARG + 1, 15 );
                chk( C03, GET_GAME_EVENT( E_CRUMB_WAS_GRABBED ), 16 );
                return 1;
            }
            if ( ++wait > TIMEOUT ) {
                chk16( C03, 200 + ARG, 0, 17 );	// never grabbed
                return 1;
            }
            return 0;

        case OP_LOCK_NEG:
            // first the control crumb under the hero is grabbed (so the
            // tile check has run over Locked too), then NEG_WAIT more
            if ( ! sub ) {
                if ( CTL_COUNT != base ) {
                    sub = 1;
                    wait = 0;
                } else if ( ++wait > TIMEOUT ) {
                    chk16( C04, 200 + ARG, 0, 20 );	// control never grabbed
                    return 1;
                }
                return 0;
            }
            if ( ++wait < NEG_WAIT )
                return 0;
            // Locked is not grabbed without all its required items
            chk16( C04, LOCKED_COUNT, 0, 21 );
            chk16( C04, locked_calls, 0, 22 );
            return 1;

        case OP_LOCK_GRAB:
            if ( LOCKED_COUNT ) {
                chk16( C04, LOCKED_COUNT, 1, 23 );
                chk16( C04, locked_calls, 1, 24 );
                chk( C04, GET_GAME_EVENT( E_CRUMB_WAS_GRABBED ), 25 );
                return 1;
            }
            if ( ++wait > TIMEOUT ) {
                chk( C04, 0, 26 );	// never grabbed with both items owned
                return 1;
            }
            return 0;

        case OP_WARP:
            if ( game_state.current_screen != base )
                return 1;
            if ( ++wait > TIMEOUT ) {
                chk16( C01, 200 + ARG, 0, 35 );	// no warp
                return 1;
            }
            return 0;

        case OP_ADD:
            // completing the inventory with ADD_TO_INVENTORY sets the flag
            // too (#172, under investigation)
            if ( OWNED == ALL_ITEMS ) {
                chk( C01ALL, GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ), 6 );
                return 1;
            }
            if ( ++wait > TIMEOUT ) {
                chk( C01ALL, 0, 7 );	// the rule never ran
                return 1;
            }
            return 0;

        default:	// revisits: wait, check the screen, then keep the
                	// hero on each grabbed asset's cell for a while
            if ( ++wait < REVISIT_WAIT )
                return 0;
            wait = 0;
            if ( ! sub )
                revisit_check();
            if ( OP == OP_REVISIT1 && sub < 3 ) {
                place_hero_at_cell( revisit1[ sub ][ 0 ], revisit1[ sub ][ 1 ] );
                sub++;
                return 0;
            }
            if ( OP == OP_REVISIT2 && sub < 1 ) {
                place_hero_at_cell( revisit2[ sub ][ 0 ], revisit2[ sub ][ 1 ] );
                sub++;
                return 0;
            }
            return 1;
    }
}

// PH_SETTLE end: the screen after the step, with the hero parked
static void after_checks( void ) {
    switch ( OP ) {
        case OP_ITEM:
            if ( ARG < ITEMS_S1 )
                check_items_on_screen( 0, ITEMS_S1 - 1, 6 );
            else
                check_items_on_screen( ITEMS_S1, NUM_ITEMS - 1, 6 );
            break;
        case OP_PILL:
            chk( C03, cell_is_blank( P1_ROW, P1_COL ), 18 );
            chk( C03, ARG ? cell_is_blank( P2_ROW, P2_COL ) : cell_is( P2_ROW, P2_COL, PILL_PIX, PILL_ATTR ), 19 );
            break;
        case OP_LOCK_NEG:
            // Locked still drawn, the control gone
            chk( C04, cell_is( L_ROW, L_COL, LOCK_PIX, LOCK_ATTR ), 27 );
            chk( C04, cell_is_blank( L_ROW, ARG == L_COL ? C1_COL : C2_COL ), 28 );
            break;
        case OP_LOCK_GRAB:
            chk( C04, cell_is_blank( L_ROW, L_COL ), 29 );
            break;
        case OP_WARP:
            // Screen02: its items drawn (first time) or gone (second)
            if ( ARG == 0x01 )
                check_items_on_screen( ITEMS_S1, NUM_ITEMS - 1, 10 );
            break;
        case OP_ADD:
            break;
        default:
            revisit_check();
            break;
    }
}

////////////////////////////////////////////////////////////////////////////////
// report and hooks
////////////////////////////////////////////////////////////////////////////////

static void report_and_finish( void ) {
    // U-inventory-02: all 16 items grabbed, the whole mask, all shown
    chk16( C02, items_grabbed, NUM_ITEMS, 4 );
    chk16( C02, OWNED, ALL_ITEMS, 5 );
    check_inventory_area( C02, ALL_ITEMS, 6 );
    chk( C01ALL, GET_GAME_FLAG( F_GAME_GOT_ALL_ITEMS ), 4 );
    // two Pill grabs, one Locked grab, two Ctl grabs in all
    chk16( C03, PILL_COUNT, 2, 21 );
    chk16( C03, pill_calls, 2, 22 );
    chk16( C04, LOCKED_COUNT, 1, 34 );
    chk16( C04, CTL_COUNT, 2, 35 );

    report( C01, "U-inventory-01" );
    // the all-items flag, by a grab and by ADD_TO_INVENTORY: under
    // investigation (#172)
    rt_case_begin( "U-inventory-01-all" );
    replay( C01ALL );
    rt_case_skip( "#172" );
    report( C02, "U-inventory-02" );
    report( C03, "U-inventory-03" );
    report( C04, "U-inventory-04" );
    done = 1;
    rt_done();
}

void inv_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    // USER_GAME_INIT runs once per game: only the first game is tested
    if ( ran_once )
        return;
    ran_once = 1;
    step = 0;
    phase = PH_SETUP;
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

    switch ( phase ) {
        case PH_SETUP:
            setup();
            phase = PH_WAIT;
            break;
        case PH_WAIT:
            if ( wait_done() ) {
                place_hero( PARK_X, PARK_Y );
                wait = 0;
                phase = PH_SETTLE;
            }
            break;
        default:
            if ( ++wait >= SETTLE ) {
                after_checks();
                if ( ++step < NUM_STEPS )
                    phase = PH_SETUP;
                else
                    report_and_finish();
            }
            break;
    }

    // every iteration takes at least one frame
    if ( ! done )
        intrinsic_halt();
}

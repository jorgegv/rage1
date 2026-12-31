////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
//
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
//
////////////////////////////////////////////////////////////////////////////////

// Tier U program "enemy" (doc/testing/TEST-PLAN.md 6.6): scenario cases.
//
// No input: the enemies of game_data/map/Screen01.gdata move by themselves
// and the USER_GAME_LOOP hook watches them. It runs after move_enemies() in
// every game-loop iteration; the enemy code runs at most once per iteration
// (and per frame), so each iteration sees at most one enemy "tick". Ticks
// are counted with the Clock enemy: its SPEED_DELAY is 0 (256), so its
// movement delay counter goes up by one on every tick.
//
// Phases, in ticks after the game start:
//   A (TICKS_A): every enemy is checked on every tick against a model
//     built from its ENEMY line: position, moves every SPEED_DELAY ticks,
//     animation frames every ANIMATION_DELAY ticks and a pause of
//     SEQUENCE_DELAY ticks between sequence runs, sequence switches; the
//     inactive enemy must not move, change frame or appear on the screen
//   B (TICKS_B): user flag 0x01 makes the flow rule ENABLE_ENEMY Sleeper;
//     Sleeper must then move and be drawn
//   B also checks U-enemy-06 (#313): the hero and 17 enemies, 18 sprites,
//     are drawn (with JSP, all in its sprite registry), more than JSP's
//     default registry of 16
//   C: hero_handle_hit() (a hero death): every enemy must be back at its
//     start; in the next iteration, the first frame of Slow's initial
//     sequence and the enemies' COLOR must be on the screen
//   D (TICKS_D): the models restart from the start positions and run again
// The checks go to per-case accumulators reported through rt at the end.
//
// Expected values come from the ENEMY lines and the documented semantics
// (doc/design/DATAGEN.md), never from the engine's enemy code: delays count enemy
// ticks (the enemy code runs at most once per frame; TEST-PLAN.md 6.6, as
// built), an omitted SEQUENCE_DELAY is 1 and 0 means 256 (DATAGEN.md), and
// XMIN..YMAX bound the sprite's position, which never leaves them.

#include <stdint.h>
#include <stdlib.h>

#include "features.h"

#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "rage1/enemy.h"
#include "rage1/dataset.h"
#include "rage1/interrupts.h"
#include "rage1/sprite.h"

#include "game_data.h"

#include "rt.h"
#include "test_variant.h"

////////////////////////////////////////////////////////////////////////////////
// expected values (game_data/map/Screen01.gdata, sprites/Blob.gdata)
////////////////////////////////////////////////////////////////////////////////

// enemy indexes: the order of the ENEMY lines
enum { E_CLOCK, E_HORIZ, E_BOUNDS, E_DIAG, E_VERT, E_BOUNCEH, E_BOUNCEV, E_GHOST,
       E_SEQH, E_SEQV, E_SLOW, E_DFLT, E_ZERO, E_SLEEPER, E_EXTRA1, E_EXTRA2, E_EXTRA3,
       NUM_ENEMIES };

// the Blob sprite is 8x8
#define EW		8
#define EH		8

// Blob sequences (frame lists)
static const uint8_t seq_walk[]  = { 0, 1, 2, 3 };
static const uint8_t seq_right[] = { 0, 1 };
static const uint8_t seq_left[]  = { 2, 3 };
static const uint8_t seq_idle[]  = { 1, 2 };
#define SEQ(s)	s, sizeof( s )

// Blob frame N is the same byte on its 8 rows
static const uint8_t frame_byte[ 4 ] = { 0x81, 0xC3, 0xE7, 0xFF };

// per-case accumulators
enum { C01, C01B, C02, C03, C03D, C03Z, C04, C05, C05F, C06, C07, NCASES };

#define NONE		0xFF

struct ecfg_s {
    uint8_t initx, inity;
    int8_t dx, dy;
    // movement model: the position runs between lo and hi on each moving
    // axis (XMIN..XMAX / YMIN..YMAX, or the obstacles for BOUNCE=1)
    uint8_t xlo, xhi, ylo, yhi;
    uint8_t speed;			// SPEED_DELAY
    uint8_t mcase;			// case of the movement checks, NONE: no model
    // animation model
    uint8_t adelay;			// ANIMATION_DELAY
    uint16_t sdelay;			// SEQUENCE_DELAY as documented (omitted: 1, 0: 256)
    uint8_t fcase, wcase;		// cases of the frame and the pause checks, NONE: no model
    const uint8_t *iseq;		// INITIAL_SEQUENCE
    uint8_t iseq_len;
};

static const struct ecfg_s ecfg[ NUM_ENEMIES ] = {
    // Clock: the tick counter, no model
    { 24, 96, 1, 0,      16, 48, 96, 96,    0, NONE,   50, 1, NONE, NONE, SEQ( seq_right ) },
    // Horiz
    { 24, 16, 2, 0,      16, 64, 16, 16,    3, C01,    3, 2, C01, C03, SEQ( seq_walk ) },
    // Bounds: no move from the start lands on a bound (17 + 4n, 32 + 3n):
    // the step that would cross one stops at it
    { 17, 32, 4, 3,      16, 60, 24, 46,    1, C01B,   3, 1, NONE, NONE, SEQ( seq_right ) },
    // Diag
    { 120, 60, -1, 2,    100, 140, 40, 90,  3, C01,    2, 7, C01, C03, SEQ( seq_walk ) },
    // Vert
    { 232, 40, 0, -3,    232, 232, 16, 100, 3, C01,    5, 1, C01, C03, SEQ( seq_walk ) },
    // BounceH: obstacles at cols 3 and 10 of row 15: x from 3*8+8 = 32 to
    // 10*8-8 = 72
    { 40, 120, 2, 0,     32, 72, 120, 120,  1, C02,    4, 1, NONE, NONE, SEQ( seq_right ) },
    // BounceV: obstacles at rows 5 and 14 of col 27: y from 5*8+8 = 48 to
    // 14*8-8 = 104
    { 216, 64, 0, -2,    216, 216, 48, 104, 1, C02,    4, 1, NONE, NONE, SEQ( seq_right ) },
    // Ghost: BOUNCE=0, through the obstacle at col 8 (x 64..71)
    { 40, 136, 2, 0,     16, 96, 136, 136,  1, C02,    4, 1, NONE, NONE, SEQ( seq_right ) },
    // SeqH, SeqV: sequence checks (U-enemy-03)
    { 48, 152, 2, 0,     16, 80, 152, 152,  1, C03,    2, 1, NONE, NONE, SEQ( seq_idle ) },
    { 184, 24, 0, 2,     184, 184, 16, 72,  1, C03,    2, 1, NONE, NONE, SEQ( seq_idle ) },
    // Slow, Dflt, Zero: static
    { 32, 80, 0, 0,      32, 32, 80, 80,    1, NONE,   3, 20, C01, C03, SEQ( seq_left ) },
    { 48, 80, 0, 0,      48, 48, 80, 80,    1, NONE,   3, 1, C03D, C03D, SEQ( seq_right ) },
    { 64, 80, 0, 0,      64, 64, 80, 80,    1, NONE,   3, 256, C03Z, C03Z, SEQ( seq_right ) },
    // Sleeper: ACTIVE=0; model from its enabling on (phase B)
    { 104, 168, 2, 0,    104, 200, 168, 168, 1, NONE,  2, 1, NONE, NONE, SEQ( seq_walk ) },
    // Extra1..3: static, no model (U-enemy-06)
    { 152, 24, 0, 0,     152, 152, 24, 24,  1, NONE,   3, 1, NONE, NONE, SEQ( seq_right ) },
    { 152, 40, 0, 0,     152, 152, 40, 40,  1, NONE,   3, 1, NONE, NONE, SEQ( seq_right ) },
    { 152, 56, 0, 0,     152, 152, 56, 56,  1, NONE,   3, 1, NONE, NONE, SEQ( seq_right ) },
};

// COLOR of the static enemies (Spectrum INK values); the background is
// INK_CYAN (common Game.gdata DEFAULT_BG_ATTR)
#define INK_OF_SLOW	6	// INK_YELLOW
#define INK_OF_DFLT	4	// INK_GREEN
#define INK_OF_ZERO	3	// INK_MAGENTA
#define INK_OF_BG	5	// INK_CYAN

// phase lengths, in ticks: phase A must see a whole 256-tick pause of Zero
// (3 + 3 + 256 ticks)
#define TICKS_A		400
#define TICKS_B		40
#define TICKS_D		100

////////////////////////////////////////////////////////////////////////////////
// accounting
////////////////////////////////////////////////////////////////////////////////

static struct {
    uint8_t fails, check;
    uint16_t got, want;
} acc[ NCASES ];

static void chk16( uint8_t c, uint16_t got, uint16_t want, uint8_t check_no ) {
    if ( got == want || c == NONE )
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

static void report( uint8_t c, const char *id ) {
    uint8_t i;
    rt_case_begin( id );
    if ( acc[ c ].fails ) {
        rt_check_eq16( acc[ c ].got, acc[ c ].want, acc[ c ].check );
        for ( i = 1; i < acc[ c ].fails; i++ )
            rt_check( 0, acc[ c ].check );
    }
    rt_case_end();
}

////////////////////////////////////////////////////////////////////////////////
// helpers
////////////////////////////////////////////////////////////////////////////////

#define EN( i )		( game_state.current_screen_ptr->enemy_data.enemies[ i ] )
#define EX( i )		( EN( i ).position.x.part.integer )
#define EY( i )		( EN( i ).position.y.part.integer )
#define ESTATE( i )	( game_state.current_screen_asset_state_table_ptr[ EN( i ).state_index ].asset_state )

// the enemy's current animation sequence has this frame list
static uint8_t seq_is( uint8_t i, const uint8_t *frames, uint8_t n ) {
    struct sprite_graphic_data_s *g = dataset_get_banked_sprite_ptr( EN( i ).num_graphic );
    struct animation_sequence_s *s = &g->sequence_data.sequences[ EN( i ).animation.current.sequence ];
    uint8_t k;
    if ( s->num_frames != n )
        return 0;
    for ( k = 0; k < n; k++ )
        if ( s->frame_numbers[ k ] != frames[ k ] )
            return 0;
    return 1;
}

// screen byte of pixel row y, cell column col
static uint8_t scr_byte( uint8_t y, uint8_t col ) {
    return *(uint8_t *) ( 0x4000 | ( (uint16_t) ( y & 0xC0 ) << 5 ) | ( (uint16_t) ( y & 0x07 ) << 8 ) |
        ( (uint16_t) ( y & 0x38 ) << 2 ) | col );
}

static uint8_t scr_attr( uint8_t row, uint8_t col ) {
    return *(uint8_t *) ( 0x5800 + (uint16_t) row * 32 + col );
}

// OR of the screen bytes of pixel rows y..y+7, cell columns c0..c1
static uint8_t scr_band( uint8_t y, uint8_t c0, uint8_t c1 ) {
    uint8_t r, c, v = 0;
    for ( r = 0; r < 8; r++ )
        for ( c = c0; c <= c1; c++ )
            v |= scr_byte( y + r, c );
    return v;
}

////////////////////////////////////////////////////////////////////////////////
// models
////////////////////////////////////////////////////////////////////////////////

#define S_WAIT		0xFF		// animation: pause between sequence runs

static struct {
    // movement
    uint8_t px, py;			// position seen at the previous tick
    uint8_t mx, my;			// model position
    int8_t mdx, mdy;			// model direction
    uint8_t since;			// ticks since the last move
    uint8_t first;			// no move seen yet
    uint8_t reached;			// bounds reached: 1 xlo, 2 xhi, 4 ylo, 8 yhi
    uint8_t mon;			// movement model on
    // sequences (SeqH, SeqV)
    const uint8_t *eseq;
    uint8_t eseq_len;
    uint8_t switches;
    // animation
    uint8_t cur;			// frame index or S_WAIT
    uint16_t dur;			// ticks in cur
    uint8_t frames_done, waits_done;	// complete frame and pause durations seen
} m[ NUM_ENEMIES ];

static uint8_t prev_clock, prev_frame;
static uint16_t ticks, phase_ticks, frames;

// every model back to the start state (game start, hero death)
static void models_reset( void ) {
    uint8_t i;
    const struct ecfg_s *e;
    for ( i = 0; i < NUM_ENEMIES; i++ ) {
        e = &ecfg[ i ];
        m[ i ].px = m[ i ].mx = e->initx;
        m[ i ].py = m[ i ].my = e->inity;
        m[ i ].mdx = e->dx;
        m[ i ].mdy = e->dy;
        m[ i ].since = 0;
        m[ i ].first = 1;
        m[ i ].eseq = e->iseq;
        m[ i ].eseq_len = e->iseq_len;
        // the reset starts the initial sequence at its first frame, which
        // lasts ANIMATION_DELAY ticks from there
        m[ i ].cur = 0;
        m[ i ].dur = 1;
    }
}

// one tick of the movement model of enemy i, with its checks in case c
static void move_tick( uint8_t i, uint8_t c ) {
    const struct ecfg_s *e = &ecfg[ i ];
    uint8_t x = EX( i ), y = EY( i );

    m[ i ].since++;
    if ( x == m[ i ].px && y == m[ i ].py ) {
        // a move is due every SPEED_DELAY ticks (the first one within)
        if ( m[ i ].since > e->speed )
            chk16( c, m[ i ].since, e->speed, 10 );
        return;
    }

    // a move: SPEED_DELAY ticks after the previous one
    if ( m[ i ].first )
        chk( c, m[ i ].since <= e->speed, 11 );
    else
        chk16( c, m[ i ].since, e->speed, 12 );
    m[ i ].since = 0;
    m[ i ].first = 0;

    // the model: one step on each moving axis; at a bound, the direction
    // reverses before the step; a step that would cross a bound stops at
    // it (the sprite never leaves the rectangle)
    if ( m[ i ].mdx ) {
        if ( ( m[ i ].mdx > 0 && m[ i ].mx >= e->xhi ) || ( m[ i ].mdx < 0 && m[ i ].mx <= e->xlo ) )
            m[ i ].mdx = -m[ i ].mdx;
        m[ i ].mx += m[ i ].mdx;
        if ( m[ i ].mx > e->xhi ) m[ i ].mx = e->xhi;
        if ( m[ i ].mx < e->xlo ) m[ i ].mx = e->xlo;
    }
    if ( m[ i ].mdy ) {
        if ( ( m[ i ].mdy > 0 && m[ i ].my >= e->yhi ) || ( m[ i ].mdy < 0 && m[ i ].my <= e->ylo ) )
            m[ i ].mdy = -m[ i ].mdy;
        m[ i ].my += m[ i ].mdy;
        if ( m[ i ].my > e->yhi ) m[ i ].my = e->yhi;
        if ( m[ i ].my < e->ylo ) m[ i ].my = e->ylo;
    }
    chk16( c, x, m[ i ].mx, 13 );
    chk16( c, y, m[ i ].my, 14 );
    chk16( c, EN( i ).position.xmax, x + EW - 1, 15 );
    chk16( c, EN( i ).position.ymax, y + EH - 1, 16 );
    // resynchronise after a mismatch, so one error is not counted forever
    m[ i ].mx = x;
    m[ i ].my = y;

    if ( m[ i ].mdx && x == e->xlo ) m[ i ].reached |= 1;
    if ( m[ i ].mdx && x == e->xhi ) m[ i ].reached |= 2;
    if ( m[ i ].mdy && y == e->ylo ) m[ i ].reached |= 4;
    if ( m[ i ].mdy && y == e->yhi ) m[ i ].reached |= 8;

    // CHANGE_SEQUENCE_HORIZ / _VERT: on reaching a bound the sequence
    // becomes SEQUENCE_A (Right) for the new direction if it increments the
    // coordinate, SEQUENCE_B (Left) if it decrements it
    if ( i == E_SEQH && ( x == e->xlo || x == e->xhi ) ) {
        m[ i ].eseq = ( x == e->xlo ) ? seq_right : seq_left;
        m[ i ].eseq_len = 2;
        m[ i ].switches++;
    }
    if ( i == E_SEQV && ( y == e->ylo || y == e->yhi ) ) {
        m[ i ].eseq = ( y == e->ylo ) ? seq_right : seq_left;
        m[ i ].eseq_len = 2;
        m[ i ].switches++;
    }

    m[ i ].px = x;
    m[ i ].py = y;
}

// expected duration of an animation state
static uint16_t state_len( uint8_t i, uint8_t s ) {
    return ( s == S_WAIT ) ? ecfg[ i ].sdelay : ecfg[ i ].adelay;
}

// one tick of the animation model of enemy i: frame 0, 1, ... N-1 of the
// sequence for ANIMATION_DELAY ticks each, then a pause of SEQUENCE_DELAY
// ticks, then frame 0 again. The pause is the state in which the engine
// counts the sequence delay (sequence_delay_counter != 0)
static void anim_tick( uint8_t i ) {
    const struct ecfg_s *e = &ecfg[ i ];
    struct animation_data_s *a = &EN( i ).animation;
    uint8_t obs, next;

    obs = a->current.sequence_delay_counter ? S_WAIT : a->current.sequence_counter;
    if ( obs == m[ i ].cur ) {
        if ( ++m[ i ].dur == state_len( i, obs ) + 1 )
            // overdue (reported once per state)
            chk16( obs == S_WAIT ? e->wcase : e->fcase, m[ i ].dur, state_len( i, obs ), 20 );
        return;
    }

    // a state change: the previous state lasted its whole time...
    if ( m[ i ].dur == state_len( i, m[ i ].cur ) ) {
        if ( m[ i ].cur == S_WAIT )
            m[ i ].waits_done++;
        else
            m[ i ].frames_done++;
    } else
        chk16( m[ i ].cur == S_WAIT ? e->wcase : e->fcase, m[ i ].dur, state_len( i, m[ i ].cur ), 21 );

    // ...and the new one is the next in the cycle
    if ( m[ i ].cur == S_WAIT )
        next = 0;
    else if ( m[ i ].cur + 1 == e->iseq_len )
        next = S_WAIT;
    else
        next = m[ i ].cur + 1;
    chk16( e->wcase, obs, next, 22 );

    m[ i ].cur = obs;
    m[ i ].dur = 1;
}

////////////////////////////////////////////////////////////////////////////////
// scenario
////////////////////////////////////////////////////////////////////////////////

enum { ST_START, ST_A, ST_B, ST_FRAME, ST_D, ST_DONE };
static uint8_t state;

#ifdef TEST_VARIANT_onmove
// U-enemy-07 (#524, ENEMY_FRAME_ON_MOVE 1): the screen shows Diag, Horiz (DY
// 0) and Vert (DX 0), which move every 3 ticks and change frame between two
// moves, with the frame that each had at its last move. Runs before observe():
// the screen, m[].px and m[].py are those of the previous iteration, and so is
// the frame saved in om[].frame
#define NUM_ONMOVE	3
static const uint8_t onmove[ NUM_ONMOVE ] = { E_DIAG, E_HORIZ, E_VERT };
static struct {
    uint8_t x, y, frame, want, moves;
} om[ NUM_ONMOVE ];

static void frame_on_move( void ) {
    uint8_t k, i, x, y;
    uint16_t w;
    for ( k = 0; k < NUM_ONMOVE; k++ ) {
        i = onmove[ k ];
        x = m[ i ].px;
        y = m[ i ].py;
        if ( x != om[ k ].x || y != om[ k ].y ) {
            // moved: a new drawing, of the frame at that moment
            w = (uint16_t) frame_byte[ seq_walk[ om[ k ].frame ] ] << ( 8 - ( x & 7 ) );
            om[ k ].want = ( w >> 8 ) | ( w & 0xFF );
            if ( om[ k ].moves < 255 )
                om[ k ].moves++;
        }
        if ( om[ k ].moves > 1 )
            chk16( C07, scr_band( y, x / 8, ( x + 7 ) / 8 ), om[ k ].want, 1 + k );
        om[ k ].x = x;
        om[ k ].y = y;
        om[ k ].frame = EN( i ).animation.current.sequence_counter;
    }
}
#endif

static void report_all( void ) {
#ifdef TEST_VARIANT_onmove
    uint8_t i;
#endif
    report( C01, "U-enemy-01" );
    report( C01B, "U-enemy-01-bounds" );
    report( C02, "U-enemy-02" );
    report( C03, "U-enemy-03" );
    report( C03D, "U-enemy-03-default" );
    report( C03Z, "U-enemy-03-zero" );
    report( C04, "U-enemy-04" );
    report( C05, "U-enemy-05" );
    report( C05F, "U-enemy-05-frame" );
    report( C06, "U-enemy-06" );
#ifdef TEST_VARIANT_onmove
    for ( i = 0; i < NUM_ONMOVE; i++ )
        chk( C07, om[ i ].moves > 20, 10 + i );
    report( C07, "U-enemy-07" );
#endif
}

// end of phase A: every model saw what it must have seen
static void end_of_a( void ) {
    uint8_t i;
    const struct ecfg_s *e;

    for ( i = 0; i < NUM_ENEMIES; i++ ) {
        e = &ecfg[ i ];
        // each moving axis reached both of its bounds
        if ( e->mcase != NONE ) {
            if ( e->dx )
                chk16( e->mcase, m[ i ].reached & 3, 3, 30 );
            if ( e->dy )
                chk16( e->mcase, m[ i ].reached & 12, 12, 31 );
        }
        // several whole frames and a whole pause
        if ( e->fcase != NONE ) {
            chk( e->fcase, m[ i ].frames_done >= 2, 32 );
            chk( e->wcase, m[ i ].waits_done >= 1, 33 );
        }
    }
    // the sequence switched at every bound, both ways
    chk( C03, m[ E_SEQH ].switches >= 2, 34 );
    chk( C03, m[ E_SEQV ].switches >= 2, 35 );

    // the enemy code ran at most once per frame
    chk( C01, ticks <= frames + 1, 36 );

    // Sleeper (ACTIVE=0) was never drawn: its row band is empty (x 104..207)
    chk16( C04, scr_band( ecfg[ E_SLEEPER ].inity, 13, 25 ), 0, 40 );
}

// U-enemy-06, with Sleeper enabled: the hero and all 17 enemies are on the
// screen, 18 sprites: Extra1..3 are drawn and, with JSP, every one of them
// is in the sprite registry (GFX_JSP_MAX_SPRITES = 17 enemies + hero + 1
// bullet = 19 entries, #313; with JSP's default of 16 two would be left out
// and never drawn)
static void many_sprites( void ) {
    uint8_t i;
    for ( i = E_EXTRA1; i <= E_EXTRA3; i++ )
        chk( C06, scr_band( ecfg[ i ].inity, ecfg[ i ].initx / 8, ecfg[ i ].initx / 8 ) != 0, i - E_EXTRA1 + 1 );
#ifdef BUILD_FEATURE_SPRITE_ENGINE_JSP
    for ( i = 0; i < NUM_ENEMIES; i++ )
        chk( C06, EN( i ).sprite->flags.registered, 10 + i );
    chk( C06, hero_sprite->flags.registered, 30 );
    chk16( C06, jsp_sprite_registry_count, NUM_ENEMIES + 1, 31 );
#endif
}

// a hero death: every enemy back at its start (U-enemy-05)
static void death( void ) {
    uint8_t i;
    const struct ecfg_s *e;

    hero_handle_hit();
    for ( i = 0; i < NUM_ENEMIES; i++ ) {
        e = &ecfg[ i ];
        chk16( C05, EX( i ), e->initx, 1 );
        chk16( C05, EY( i ), e->inity, 2 );
        chk16( C05, EN( i ).position.xmax, e->initx + EW - 1, 3 );
        chk16( C05, EN( i ).position.ymax, e->inity + EH - 1, 4 );
        chk16( C05, (uint8_t) EN( i ).movement.data.linear.dx, (uint8_t) e->dx, 5 );
        chk16( C05, (uint8_t) EN( i ).movement.data.linear.dy, (uint8_t) e->dy, 6 );
        chk( C05, seq_is( i, e->iseq, e->iseq_len ), 7 );
        chk16( C05, EN( i ).animation.current.sequence_counter, 0, 8 );
    }
    models_reset();
    m[ E_SLEEPER ].mon = 1;
}

// the iteration after the death: the screen shows what the reset drew
static void after_death( void ) {
    uint8_t r, b, want;

    // Slow (static, at cell row 10, col 4) shows the first frame of its
    // INITIAL_SEQUENCE (Left: frames 2,3), and no frame has changed since
    // (ANIMATION_DELAY 3)
    want = frame_byte[ seq_left[ 0 ] ];
    for ( r = 0; r < 8; r++ ) {
        b = scr_byte( ecfg[ E_SLOW ].inity + r, ecfg[ E_SLOW ].initx / 8 );
        chk16( C05F, ( (uint16_t) r << 8 ) | b, ( (uint16_t) r << 8 ) | want, 1 );
    }

    // COLOR: the INK of each static enemy's cell is its COLOR
    chk16( C05, scr_attr( 10, 4 ) & 7, INK_OF_SLOW, 10 );
    chk16( C05, scr_attr( 10, 6 ) & 7, INK_OF_DFLT, 11 );
    chk16( C05, scr_attr( 10, 8 ) & 7, INK_OF_ZERO, 12 );
    // a cell without a sprite keeps the background INK
    chk16( C05, scr_attr( 10, 10 ) & 7, INK_OF_BG, 13 );
}

static void tick( void ) {
    uint8_t i;
    const struct ecfg_s *e;

    for ( i = 0; i < NUM_ENEMIES; i++ ) {
        e = &ecfg[ i ];
        if ( e->mcase != NONE )
            move_tick( i, e->mcase );
        if ( e->fcase != NONE )
            anim_tick( i );
    }

    // Bounds: the position never leaves XMIN..XMAX, YMIN..YMAX (got: x, y)
    chk16( C01B, ( EX( E_BOUNDS ) >= ecfg[ E_BOUNDS ].xlo && EX( E_BOUNDS ) <= ecfg[ E_BOUNDS ].xhi ) ?
        0 : EX( E_BOUNDS ), 0, 1 );
    chk16( C01B, ( EY( E_BOUNDS ) >= ecfg[ E_BOUNDS ].ylo && EY( E_BOUNDS ) <= ecfg[ E_BOUNDS ].yhi ) ?
        0 : EY( E_BOUNDS ), 0, 2 );

    // SeqH, SeqV: INITIAL_SEQUENCE until the first bound, then the
    // sequence of the direction
    chk( C03, seq_is( E_SEQH, m[ E_SEQH ].eseq, m[ E_SEQH ].eseq_len ), 40 );
    chk( C03, seq_is( E_SEQV, m[ E_SEQV ].eseq, m[ E_SEQV ].eseq_len ), 41 );

    // Sleeper: while inactive, neither moved nor animated; once enabled,
    // it moves as its ENEMY line says
    if ( m[ E_SLEEPER ].mon )
        move_tick( E_SLEEPER, C04 );
    else {
        chk16( C04, EX( E_SLEEPER ), ecfg[ E_SLEEPER ].initx, 1 );
        chk16( C04, EY( E_SLEEPER ), ecfg[ E_SLEEPER ].inity, 2 );
        chk16( C04, EN( E_SLEEPER ).animation.current.sequence_counter, 0, 3 );
    }
}

static void observe( void ) {
    uint8_t i, t, f;

    t = EN( E_CLOCK ).movement.delay_counter - prev_clock;
    prev_clock += t;
    f = current_time.frame - prev_frame;
    prev_frame += f;
    frames += f;

    // at most one tick per iteration
    chk16( C01, t, t ? 1 : 0, 50 );
    if ( ! t ) {
        // no tick, no move (checked in the enemy's own case)
        for ( i = 0; i < NUM_ENEMIES; i++ ) {
            if ( ecfg[ i ].mcase != NONE || i == E_SLEEPER ) {
                chk16( i == E_SLEEPER ? C04 : ecfg[ i ].mcase, EX( i ), m[ i ].px, 51 );
                chk16( i == E_SLEEPER ? C04 : ecfg[ i ].mcase, EY( i ), m[ i ].py, 52 );
            }
        }
        return;
    }
    ticks++;
    phase_ticks++;
    tick();
}

static void run_scenario( void ) {
    switch ( state ) {

        case ST_START:
            // first iteration: the enemies are put at their start at its end
            // (F_GAME_START); the models start from there
            if ( ! GET_GAME_FLAG( F_GAME_START ) )
                return;
            models_reset();
            prev_clock = EN( E_CLOCK ).movement.delay_counter;
            prev_frame = current_time.frame;
            state = ST_A;
            return;

        case ST_A:
#ifdef TEST_VARIANT_onmove
            frame_on_move();
#endif
            observe();
            if ( phase_ticks < TICKS_A )
                return;
            end_of_a();
            // enable Sleeper through the flow rule (next iteration)
            SET_USER_FLAG( 0x01 );
            m[ E_SLEEPER ].mon = 1;
            m[ E_SLEEPER ].since = 0;
            m[ E_SLEEPER ].first = 1;
            phase_ticks = 0;
            state = ST_B;
            return;

        case ST_B:
            observe();
            if ( phase_ticks < TICKS_B )
                return;
            // Sleeper moved and is on the screen
            chk( C04, m[ E_SLEEPER ].px != ecfg[ E_SLEEPER ].initx, 41 );
            chk( C04, scr_band( ecfg[ E_SLEEPER ].inity, 13, 25 ) != 0, 42 );
            many_sprites();
            death();
            state = ST_FRAME;
            return;

        case ST_FRAME:
            after_death();
            observe();
            phase_ticks = 0;
            state = ST_D;
            return;

        case ST_D:
            observe();
            if ( phase_ticks < TICKS_D )
                return;
            state = ST_DONE;
            report_all();
            rt_done();
            return;

        default:
            return;
    }
}

////////////////////////////////////////////////////////////////////////////////
// hooks
////////////////////////////////////////////////////////////////////////////////

void enemy_user_game_init( void ) {
    // random backgrounds must not depend on engine timing (TEST-PLAN.md 3.5)
    srand( 1 );
    state = ST_START;
}

void enemy_user_game_loop( void ) {
    run_scenario();
}

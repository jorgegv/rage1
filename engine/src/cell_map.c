////////////////////////////////////////////////////////////////////////////////
//
// RAGE1 - Retro Adventure Game Engine, release 1
// (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
// 
// This code is published under a GNU GPL license version 3 or later.  See
// LICENSE file in the distribution for details.
// 
////////////////////////////////////////////////////////////////////////////////

#include <stdint.h>
#include <compress/zx0.h>

#include "features.h"

#include "rage1/cell_map.h"

#ifdef BUILD_FEATURE_CELL_MAPS

#include "rage1/btile.h"
#include "rage1/dataset.h"
#include "rage1/game_state.h"
#include "rage1/gfx.h"
#include "rage1/map.h"
#include "rage1/memory.h"

#include "game_data.h"

#ifdef CELL_MAP_RESIDENT

// Without banks the cells are in the program, one after another, and the
// sprite library reads them there.  The grid is unpacked here: the low bytes
// of the numbers, the high ones if there are more than 255 cells, and the
// attributes on the ZX with COLOR MODE=FULL
#if CELL_MAP_NUM_CELLS > 255
    #define CELL_MAP_NUMBER_PLANES	2
#else
    #define CELL_MAP_NUMBER_PLANES	1
#endif
#ifdef BUILD_FEATURE_PLATFORM_CPC_FLAT
    #define CELL_MAP_PLANES	CELL_MAP_NUMBER_PLANES
    #define CELL_MAP_ATTR( p )	0	// the CPC has none
#elif defined( BUILD_FEATURE_GAMEAREA_COLOR_FULL )
    #define CELL_MAP_PLANES	( CELL_MAP_NUMBER_PLANES + 1 )
    #define CELL_MAP_ATTR( p )	GAMEAREA_CELL_ATTR( (p)[ CELL_MAP_NUMBER_PLANES * CELL_MAP_GRID_CELLS - 1 ] )
#else
    #define CELL_MAP_PLANES	CELL_MAP_NUMBER_PLANES
    #define CELL_MAP_ATTR( p )	game_state.default_mono_attr
#endif
static uint8_t cell_map_grid[ CELL_MAP_PLANES * CELL_MAP_GRID_CELLS ];

#define CELL_MAP_GRID		cell_map_grid
#define CELL_MAP_TILE( cell )	( cell_map_cells + ( (cell) - 1 ) * CELL_MAP_CELL_SIZE )

#else

// Low memory, from CELL_MAP_TOP down (doc/design/CELL-MAPS.md): the cells of the
// screen, which the sprite library reads while it is shown; its grid, first the
// low bytes of the numbers, then the high ones, and then the attributes, on the
// ZX with COLOR MODE=FULL; and the table of the cells of the game.  Plain
// numbers, as the asm code uses them too.  CELL_MAP_TOP is the end of the
// dataset buffer: the tables of JSP on the CPC, the heap on the ZX (of size 0
// with JSP).  CELL_MAP_ATTR( p ): the attribute of the cell before p
#ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
    #define CELL_MAP_TOP	JSP_CPC_DATA_START
    #define CELL_MAP_PLANES	2
    #define CELL_MAP_ATTR( p )	0	// the CPC has none
#else
    #define CELL_MAP_TOP	( RAGE1_CONFIG_INT128_IV_TABLE_ADDR - BUILD_MAX_HEAP_SPRITE_USAGE )
    #ifdef BUILD_FEATURE_GAMEAREA_COLOR_FULL
        #define CELL_MAP_PLANES	3
        #define CELL_MAP_ATTR( p )	GAMEAREA_CELL_ATTR( (p)[ 2 * CELL_MAP_GRID_CELLS - 1 ] )
    #else
        #define CELL_MAP_PLANES	2
        #define CELL_MAP_ATTR( p )	game_state.default_mono_attr
    #endif
#endif
#define CELL_MAP_CELLS		( CELL_MAP_TOP - CELL_MAP_MAX_CELLS * CELL_MAP_CELL_SIZE )
#define CELL_MAP_GRID		( CELL_MAP_CELLS - CELL_MAP_PLANES * CELL_MAP_GRID_CELLS )
#define CELL_MAP_TABLE		( CELL_MAP_GRID - CELL_MAP_NUM_CELLS - 1 )
#define CELL_MAP_NUMBER_PLANES	2
#define CELL_MAP_TILE( cell )	( CELL_MAP_CELLS + ( (uint8_t *) CELL_MAP_TABLE )[ (cell) - 1 ] * CELL_MAP_CELL_SIZE )

// a byte of the table: the distance from the previous cell, two flags to draw
// the cell from the stored one, and the mark of the cells of this screen.  With
// the Chain (BUILD_FEATURE_CELL_MAPS_CHAIN) there is no distance: bit 4 is the
// first cell of a segment, bit 0 the next cell of its segment, and the two of
// them the end
#if CELL_MAP_CELL_SIZE == 32
    #define CELL_MAP_DISTANCE	0x3f
    #define CELL_MAP_MIRRORED	0x40
#else
    #define CELL_MAP_DISTANCE	0x1f
    #define CELL_MAP_MIRRORED	0x60
#endif

// state of cell_map_load_cells(), used in its asm code
static uint8_t cell_map_slot;		// number of the next cell in CELL_MAP_CELLS
static uint8_t *cell_map_dest;		// and its address
static struct cell_map_piece_s *cell_map_next_piece;
#ifdef BUILD_FEATURE_CELL_MAPS_CHAIN
static uint8_t cell_map_cell[ CELL_MAP_CELL_SIZE ];	// the last cell decoded
static uint8_t cell_map_left;		// cells of the segment still to copy
#else
static uint16_t cell_map_base;		// .base and .next of the piece in the window
static uint16_t cell_map_limit;
#endif

// Copies the cells of the grid to CELL_MAP_CELLS, and writes the number of each
// one there over its byte of the table.  The cells are in the table in the
// order that they are stored, so each bank is paged once.  The last bank stays
// paged
static void cell_map_load_cells( void ) __naked {
    __asm
    ;; mark the cells of the grid in the table
    ld hl,CELL_MAP_GRID + 0		;; + 0: a value in brackets would be an address
    ld de,CELL_MAP_GRID + CELL_MAP_GRID_CELLS
    ld bc,CELL_MAP_GRID_CELLS
cell_map_mark:
    ld a,(de)
    inc de
    push hl
    ld l,(hl)
    ld h,a
    or l
    jr z,cell_map_no_cell
    push bc
    ld bc,CELL_MAP_TABLE - 1
    add hl,bc
    pop bc
    set 7,(hl)
cell_map_no_cell:
    pop hl
    inc hl
    dec bc
    ld a,b
    or c
    jr nz,cell_map_mark

#ifdef BUILD_FEATURE_CELL_MAPS_CHAIN
    ;; walk the table, a segment each time
    ld hl,CELL_MAP_TABLE + 0
    push hl
cell_map_page_piece:			;; the segment in the table is in the stack
    ld hl,(_cell_map_next_piece)
    ld a,(hl)
    inc hl
    ld e,(hl)
    inc hl
    ld d,(hl)
    inc hl
    ld (_cell_map_next_piece),hl
    push de
    ld l,a
    call _memory_switch_bank
    pop de
    pop hl
cell_map_segment:			;; HL: the segment in the table; DE: in the bank
    bit 0,(hl)
    ret nz
    push hl
    ex de,hl
    ld c,(hl)
    inc hl
    ld b,(hl)
    inc hl
    ld a,b
    or c
    jr z,cell_map_page_piece		;; a length of 0: the end of the piece

    ;; how many cells of this screen it has
    ex (sp),hl
    push hl
    ld e,0
cell_map_count:
    ld a,(hl)
    rlca
    jr nc,cell_map_count_next
    inc e
cell_map_count_next:
    inc hl
    bit 4,(hl)
    jr z,cell_map_count
    ld a,e
    pop de
    ex (sp),hl				;; the next segment in the table
    push hl
    add hl,bc
    ex (sp),hl				;; and in the bank
    or a
    jp z,cell_map_segment_end

    ;; the first cell is whole
    ld (_cell_map_left),a
    push de
    ld de,_cell_map_cell + 0
    ld bc,CELL_MAP_CELL_SIZE
    ldir
    pop de
    ex de,hl
cell_map_walk:				;; HL: the byte of the table; DE: the next cell in the bank
    bit 0,(hl)
    jr z,cell_map_decoded

    ;; for each 8 bytes of the cell, a byte with the ones that change (bit 7
    ;; the first), and these.  The bit after them stops the loop
    push hl
    ex de,hl
    ld de,_cell_map_cell + 0
    ld bc,CELL_MAP_CELL_SIZE / 8 * 256 + 255	;; C: LDI takes it from BC
cell_map_decode:
    ld a,(hl)
    inc hl
    scf
    adc a,a
cell_map_decode_byte:
    jr nc,cell_map_decode_same
    ldi
    add a,a
    jr nz,cell_map_decode_byte
    jr cell_map_decode_next
cell_map_decode_same:
    inc de
    add a,a
    jr nz,cell_map_decode_byte
cell_map_decode_next:
    djnz cell_map_decode
    ex de,hl
    pop hl

cell_map_decoded:
    ld c,(hl)
    bit 7,c
    jr z,cell_map_skip
    ld a,(_cell_map_slot)
    ld (hl),a
    inc a
    ld (_cell_map_slot),a
    push hl
    push de
    ld hl,_cell_map_cell + 0
#else
    ;; walk the table.  HL: its byte; DE: offset of the cell
    ld (_cell_map_limit),bc		;; 0: the first cell needs the first piece
    ld hl,CELL_MAP_TABLE + 0
    ld de,-CELL_MAP_CELL_SIZE
cell_map_walk:
    ld a,(hl)
    or a
    ret z
    ld c,a
    and CELL_MAP_DISTANCE
    add a,e
    ld e,a
    jr nc,cell_map_same_page
    inc d
cell_map_same_page:
    bit 7,c
    jp z,cell_map_skip

    ld a,(_cell_map_slot)
    ld (hl),a
    inc a
    ld (_cell_map_slot),a
    push hl
    push de
    ;; page the piece that has the cell
cell_map_check_piece:
    ld hl,(_cell_map_limit)
    scf
    sbc hl,de
    jr nc,cell_map_copy			;; offset < limit
    push bc
    push de
    ld hl,(_cell_map_next_piece)
    ld a,(hl)
    inc hl
    ld de,_cell_map_base
    ldi
    ldi
    ld de,_cell_map_limit
    ldi
    ldi
    ld (_cell_map_next_piece),hl
    ld l,a
    call _memory_switch_bank
    pop de
    pop bc
    jr cell_map_check_piece

cell_map_copy:
    ld hl,(_cell_map_base)
    add hl,de
#endif
    ld de,(_cell_map_dest)
    ld a,c
    and CELL_MAP_MIRRORED
    jr nz,cell_map_mirror
    ld bc,CELL_MAP_CELL_SIZE
    ldir
    jr cell_map_copied

    ;; a cell upside down or mirrored: C has the bits of the position to
    ;; change (7: the line; 8: the column), and bit 7 for mirrored bytes
cell_map_mirror:
    ld bc,0x0007
#if CELL_MAP_CELL_SIZE < 32
    bit 6,a
    jr nz,cell_map_upside_down
    ld c,b
cell_map_upside_down:
    bit 5,a
    jr z,cell_map_mirror_byte
#if CELL_MAP_CELL_SIZE == 16
    set 3,c
#endif
    set 7,c
#endif
cell_map_mirror_byte:
    push hl
    ld a,b
    xor c
    and CELL_MAP_CELL_SIZE - 1
    add a,l
    ld l,a
    jr nc,cell_map_mirror_read
    inc h
cell_map_mirror_read:
    ld a,(hl)
#if CELL_MAP_CELL_SIZE < 32
    bit 7,c
    jr z,cell_map_mirror_store
    ld h,1
cell_map_mirror_bit:
    rra
    rl h
    jr nc,cell_map_mirror_bit
    ld a,h
#if CELL_MAP_CELL_SIZE == 16
    ;; mode 1: a byte has 4 pixels, a bit of each one in each half
    rrca
    rrca
    rrca
    rrca
#endif
cell_map_mirror_store:
#endif
    ld (de),a
    inc de
    pop hl
    inc b
    ld a,b
    cp CELL_MAP_CELL_SIZE
    jr nz,cell_map_mirror_byte

cell_map_copied:
    ld (_cell_map_dest),de
    pop de
    pop hl
#ifdef BUILD_FEATURE_CELL_MAPS_CHAIN
    ld a,(_cell_map_left)
    dec a
    ld (_cell_map_left),a
    jr z,cell_map_segment_end
cell_map_skip:
    inc hl
    jp cell_map_walk
cell_map_segment_end:
    pop de
    pop hl
    jp cell_map_segment
#else
cell_map_skip:
    inc hl
    jp cell_map_walk
#endif
    __endasm;
}

#ifdef BUILD_FEATURE_USER_CELLS_LOADED
// for the function of the game (cell_map.h)
uint8_t *cell_map_loaded_cells( void ) {
    return (uint8_t *) CELL_MAP_CELLS;
}

uint16_t cell_map_num_loaded_cells( void ) {
    // not cell_map_slot: with 256 cells it is 0
    return ( cell_map_dest - (uint8_t *) CELL_MAP_CELLS ) / CELL_MAP_CELL_SIZE;
}

uint8_t *cell_map_loaded_cell_at( uint8_t row, uint8_t col ) {
    uint8_t *p = (uint8_t *) CELL_MAP_GRID + row * GAME_AREA_WIDTH + col;
    uint16_t cell = p[ 0 ] | ( p[ CELL_MAP_GRID_CELLS ] << 8 );
    return cell ? (uint8_t *) CELL_MAP_TILE( cell ) : 0;
}
#endif // BUILD_FEATURE_USER_CELLS_LOADED

#endif // CELL_MAP_RESIDENT

// Interrupts are on all the time, as in dataset_activate(): the interrupt and
// this code are always there, and the music pages the bank back
void cell_map_draw( uint8_t screen_num ) __z88dk_fastcall {
    static uint8_t r, c, nr, nc;	// static: faster in this loop
    static uint8_t *rowp;
#ifndef CELL_MAP_RESIDENT
    uint8_t previous_memory_bank, i;
#endif
    uint8_t *p;
    uint16_t cell;
#ifdef CELL_MAP_RESIDENT

    dzx0_standard( cell_map_grids[ screen_num ], CELL_MAP_GRID );
#else
    struct dataset_info_s *d;

    // the grids are after the packed dataset, the one of its first screen the
    // last, each one with its size after it
    d = &dataset_info[ screen_dataset_map[ screen_num ].dataset_num ];
    previous_memory_bank = memory_switch_bank( d->bank_num );
    p = (uint8_t *) ( DATASET_LOAD_BASE + d->offset + d->size );
    i = screen_dataset_map[ screen_num ].dataset_local_screen_num;
    do {
        p -= 2;
        p -= *(uint16_t *) p;
    } while ( i-- );
    dzx0_standard( p, (void *) CELL_MAP_GRID );

    memory_switch_bank( cell_map_table.bank_num );
    dzx0_standard( cell_map_table.address, (void *) CELL_MAP_TABLE );

    cell_map_slot = 0;
    cell_map_dest = (uint8_t *) CELL_MAP_CELLS;
    cell_map_next_piece = cell_map_pieces;
    cell_map_load_cells();
    memory_switch_bank( previous_memory_bank );

    // the game may change the cells before they are drawn
    run_game_function_user_cells_loaded();
#endif

    p = (uint8_t *) CELL_MAP_GRID;
    r = game_area.row;
    nr = game_area.height;
    do {
        rowp = TILE_TYPE_ROW_PTR( r );
        c = game_area.col;
        nc = game_area.width;
        do {
#if CELL_MAP_NUMBER_PLANES == 2
            cell = p[ 0 ] | ( p[ CELL_MAP_GRID_CELLS ] << 8 );
#else
            cell = p[ 0 ];
#endif
            ++p;
            if ( cell ) {
                gfx_tile_put( r, c, CELL_MAP_ATTR( p ), (gfx_tile_id_t) CELL_MAP_TILE( cell ) );
                SET_TILE_TYPE_IN_ROW( rowp, c, TT_OBSTACLE );
            }
            ++c;
        } while ( --nc );
        ++r;
    } while ( --nr );
}

#endif // BUILD_FEATURE_CELL_MAPS

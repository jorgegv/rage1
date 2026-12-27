# Cell maps (CPC 6128)

An option of the CPC 6128 build (#530): the scenery of each screen is stored as a
packed grid of cell numbers, and each different cell of the game is stored once.
The BTILEs and the placements stay in the GDATA files as always, and the screens
look the same: only what is stored changes. It is off by default, and without it
every build is the same as before, byte for byte.

## When to use it

It is for a game with many screens, drawn from many different cells, that does not
fit in the banks. #530 has the figures of one: it pays with dense screens cut from a
full drawing, not with screens made of a few objects that repeat, that are smaller as
BTILEs.

To turn it on, in the `GAME_CONFIG` of the game:

```
SCREEN_STORE	CELLMAP
```

`SCREEN_STORE BTILE`, the default, stores the BTILEs and their placements as always.
`CELLMAP` is only for `PLATFORM cpc6128`, and an error on the others: a game that is also
for another platform has it in the `GAME_CONFIG` of its `cpc6128/` overlay.

It does not need the block of [SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md), as it
does that job for all the cells it stores. Both can be on, and then the block is
for the BTILEs that stay.

## What goes in the grid

The placements of a screen that are `OBSTACLE`, always active (no state) and not
animated. They are drawn in datagen, in their order, on a grid as big as the game
area. Every cell that they cover is in the grid, the blank ones too, since a blank
cell is an obstacle and hides what is under it: "no cell" is another number, 0.

The rest stays as it was, and is drawn on top of the grid: the other types, the
placements with state or animation, items and crumbs. To give the same picture, two
kinds of plain obstacle stay also as BTILEs:

- one that is over an earlier placement that stays, because the grid is drawn
  before both;
- one named in an `ENABLE_BTILE` or `DISABLE_BTILE` of a rule of its screen.

The rules keep the place of a placement in the list of its screen, so datagen numbers
again the ones that stay, and changes the rules. A rule can be shared by
several screens, and the new number may be another in each one: then it stops being
shared. A `BACKGROUND` is drawn first, as always, and shows where the grid has no
cell. A game's own code that uses `btile_data.btiles_pos` of a screen finds there only
the ones that stay.

## What is stored, and where

| What | Where | Packed |
|---|---|---|
| The cells: each one once, overlapped as in [BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md) | what the datasets and codesets leave free in the banks, in as many pieces as needed | no: they are read one by one |
| The table of cells: one byte for each cell, in the order of their addresses | with the first piece of the cells | with ZX0 |
| A grid for each screen: for each cell of the game area a number of 2 bytes, first all the low bytes, then all the high ones | after the packed dataset of the screen, as part of it | with ZX0, each one alone |

**The table.** The cells are numbered from 1 in the order of their addresses, so the
table needs no addresses: each byte has the distance from the previous cell, 0 to
the size of a cell. The spare bits say if the cell is another one upside down
(bit 6) or mirrored (bit 5): only one of the four is stored. In `CPC_MODE 0` the
distance needs bit 5, and only bit 6 is used. A byte 0 is the end.

**The numbers.** Grids pack better if their high bytes repeat, so the numbers go in
groups of 256: first the 255 cells that most screens use (with a high byte of 0), then
the others by the first screen that uses them, dataset by dataset. The cells overlap
only within their group.

**The pieces.** The cells of a game can be more than a bank: with 4 colours, 16 bytes
each. They are one long string of bytes, and `banktool.pl` cuts it anywhere to fill the
free space of the banks, the largest first, bank 4 (after the engine's code) included. At
each cut the next bytes, one less than a cell, are repeated, so every cell is whole in the
piece where it starts. This way no bank has to be free, and the space that the datasets
leave is not lost. The program has 5 bytes for each piece.

**The grid of a screen** is found from the end of its dataset, whose bank, offset and
size the program already has: each packed grid has its size after it, and they are in
reverse order. There is no table of grids.

Other forms were measured, with the 56 screens of Cesare in 4 colours (1,451
cells, 93 in a screen on average, 166 at most), in bytes:

| Form | Cells | Table | Grids | Total |
|---|---|---|---|---|
| Not overlapped, no table | 23,216 | 0 | 16,871 | 40,087 |
| Overlapped, the grid has the addresses | 19,607 | 0 | 27,499 | 47,106 |
| Overlapped, a grid of 1 byte and a list of the cells of each screen | 19,607 | 0 | 21,098 | 40,705 |
| Overlapped, in groups of 256 | 20,312 | 716 | 16,835 | 37,863 |
| The same, mirrored cells stored once | 15,005 | 932 | 17,073 | 33,010 |

The last one is the one used. How much the mirrored cells save depends on the game:
Cesare has many BTILEs with `PNG_HMIRROR` or `PNG_VMIRROR`.

## Drawing a screen

The sprite library keeps the address of the cell of each position, and reads it at
each redraw, so the cells of the screen shown must be in memory that is always there.
`cell_map_draw()` (`engine/src/cell_map.c`), called by `map_draw_screen()` between the
background and the BTILEs:

1. pages the bank of the dataset of the screen and unpacks its grid;
2. pages the bank of the table and unpacks it;
3. marks in the table (bit 7) each cell that is in the grid;
4. walks the table, adding the distances. Each marked cell is copied to the next free place
   of low memory, mirrored if needed, and its byte in the table becomes the number of
   that place. The cells are walked in the order of their addresses, so each bank
   is paged once;
5. pages the base memory again and puts the cells in the screen, as obstacles.

The low memory, below the tables of JSP, from the top down:

| What | Bytes | Needed |
|---|---|---|
| The cells of the screen | the most in one screen, 256 at most, by the size of a cell | while the screen is shown |
| The grid | 2 for each cell of the game area | while it is drawn |
| The table | 1 for each cell of the game, and 1 | while it is drawn |

The dataset buffer gets smaller by that, and the build checks that the largest dataset
fits. The datasets are much smaller too, as they lose most of their BTILEs. The size is
worked out by datagen (`CELL_MAP_LOW_SIZE` in `game_data.h`).

**Interrupts and music.** They are on all the time. The program and the interrupt are at
`0x8000` or above, always there, and the music pages bank 4 and then the
bank that was there, as it already did while a dataset is unpacked. Nothing is drawn
while a bank is paged: the walk only writes to low memory.

**What it costs.** About 550 bytes of the program, the low memory above, and time: drawing
the screen takes longer, but its dataset is smaller and is unpacked in less. Measured in
five rooms of Cesare (`CPC_MODE 1_MONO`), in milliseconds:

| | Without | With |
|---|---|---|
| Unpack the dataset, when it changes | 228-285 | 38-110 |
| Draw the screen | 135-212 | 272-365 |

So a screen of the same dataset takes some 0.15 seconds more to show, and one of another
dataset the same or less than before.

The 56 rooms of that version of the game, in bytes of the banks 4-7: 42,067 of datasets
without cell maps, with a shared block of 2,047; 26,792 of datasets and grids and 7,791 of
cells with them.

## For the ZX 128

It is not made. What would change: the cells would need their attributes (the CPC has
none); low memory is another place, `0x5B00`; and the banks are paged at `0xC000`, so
the code would have to be below it.

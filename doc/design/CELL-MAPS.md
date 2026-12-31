# Cell maps

How `SCREEN_STORE CELLMAP` works, for whoever works on the engine (#530). For the
author of a game, that has to choose, there is [SCREEN-STORE.md](SCREEN-STORE.md).

An option of all the platforms: the scenery of each screen is stored as a
packed grid of cell numbers, and each different cell of the game is stored once.
The BTILEs and the placements stay in the GDATA files as always, and the screens
look the same: only what is stored changes. It is off by default, and without it
every build is the same as before, byte for byte.

It is `SCREEN_STORE CELLMAP` in the `GAME_CONFIG` of the game, or of the overlay of one
platform. `SCREEN_STORE BTILE`, the default, stores the BTILEs and their placements as
always.

There are two forms of it. In the banked builds, `cpc6128` and `zx128`, the cells are in
the banks and those of one screen are copied to low memory: this is what "What is stored"
and "Drawing a screen" explain, with the CPC's sizes, and "On the ZX Spectrum 128" has the
differences. In the others, `zx48` and `cpc464`, all is in the program
(`CELL_MAP_RESIDENT` in the code) and it is much simpler: see "On the ZX Spectrum 48" and
"On the CPC 464".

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

## What is stored, and where, with banks

| What | Where | Packed |
|---|---|---|
| The cells: each one once, packed as [below](#how-the-cells-are-packed) says | what the datasets and codesets leave free in the banks, in as many pieces as needed | not with ZX0: they are read one by one |
| The table of cells: one byte for each cell, in the order that they are stored | with the first piece of the cells | with ZX0 |
| A grid for each screen: for each cell of the game area a number of 2 bytes, first all the low bytes, then all the high ones | after the packed dataset of the screen, as part of it | with ZX0, each one alone |

**The table.** The cells are numbered from 1 in the order that they are stored, so the
table needs no addresses: each byte has the distance from the previous cell, 0 to
the size of a cell (with the Chain it is another thing, below). The spare bits say if the cell is another one upside down
(bit 6) or mirrored (bit 5): only one of the four is stored. In `CPC_MODE 0` the
distance needs bit 5, and only bit 6 is used. A byte 0 is the end.

**The numbers.** Grids pack better if their high bytes repeat, so the numbers go in
groups of 256: first the 255 cells that most screens use (with a high byte of 0), then
the others by the first screen that uses them, dataset by dataset. The cells are packed
only with those of their group.

**The pieces.** The cells of a game can be more than a bank: with 4 colours, 16 bytes
each. They are one long string of bytes, and `banktool.pl` cuts it anywhere to fill the
free space of the banks, the largest first, bank 4 (after the engine's code) included. At
each cut the next bytes, one less than a cell, are repeated, so every cell is whole in the
piece where it starts. This way no bank has to be free, and the space that the datasets
leave is not lost. The program has 5 bytes for each piece. With the Chain the string is cut
only between two segments, and there are 3 bytes for each piece.

**The grid of a screen** is found from the end of its dataset, whose bank, offset and
size the program already has: each packed grid has its size after it, and they are in
reverse order. There is no table of grids.

Other forms were measured, with the 56 screens of Cesare in 4 colours (1,451
cells, 93 in a screen on average, 166 at most), in bytes:

| Form                                                                | Cells  | Table | Grids  | Total  |
|---------------------------------------------------------------------|--------|-------|--------|--------|
| Not overlapped, no table                                            | 23,216 | 0     | 16,871 | 40,087 |
| Overlapped, the grid has the addresses                              | 19,607 | 0     | 27,499 | 47,106 |
| Overlapped, a grid of 1 byte and a list of the cells of each screen | 19,607 | 0     | 21,098 | 40,705 |
| Overlapped, in groups of 256                                        | 20,312 | 716   | 16,835 | 37,863 |
| The same, mirrored cells stored once                                | 15,005 | 932   | 17,073 | 33,010 |

The last one is the one used, with better ways to pack the cells now. How much the
mirrored cells save depends on the game: Cesare has many BTILEs with `PNG_HMIRROR` or
`PNG_VMIRROR`.

## How the cells are packed

Datagen packs them in three ways, and the build uses the smallest one and says it:
**Jigsaw** and the **Greedy**, that overlap the cells, and the **Chain**, that stores of
each cell only what is not the same as in the one before.
[BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md) explains the three. Here is what they do with
the cells of the grids, that is more than with those of a dataset: whoever reads them can
turn them, so a cell can be stored in any of its forms (as it is, upside down, mirrored
and both; in `CPC_MODE 0` only the first two), the one that packs best.

**Jigsaw** stores each cell in its first form. **The Greedy** chooses the form of a cell
the first time that it overlaps another one.

**The Chain** puts in each group the cells in an order where each one is like the one
before in some form, and cuts them in segments. A segment is

| Bytes                    | What                                                                                                                                                  |
|--------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------|
| 2                        | how many bytes come after                                                                                                                             |
| a cell                   | the first cell, whole                                                                                                                                 |
| 1, and those that change | for each 8 bytes of each other cell: a bit for each byte, the first one in bit 7, that says if it changes, and the new values of the ones that change |

and a byte of the table, that has no distances, has in the low bits: `0x10` for the first
cell of a segment, `0x01` for the next cell of it, nothing for one more number of the same
cell (another form of it), and the two bits for the end. The high bits are the forms, as
always.

To draw a screen, the walk counts the marked cells of each segment, from the table alone.
Without any it jumps to the next one. If there are some, it copies the first cell to a
buffer in the program, changes there the bytes of the next cells, one after another, and
copies each marked cell from the buffer; after the last marked one it jumps too. When
`banktool.pl` cuts the string, a length of 0 says that the next segment is in the next bank.

- **The buffer** is of one cell and in the program, as the music can page another bank
  at any moment. It changes nothing about the interrupts, the stack or the pages.
- **The groups of numbers stay.** Without them the cells would take less, some 700 bytes in
  Cesare, but its grids would take 6,400 more. The order inside a group does not matter: the
  grids change by 10 bytes at most.
- **The segments** are a compromise that datagen makes, with no option for the author: one
  segment is the smallest, but then each screen decodes all of its cells. Datagen cuts where
  the sum of the bytes and of the cells that the screens decode is the least (a cell more in
  every screen counts as a quarter of its size), with 32 cells at most, so little space is
  lost at the end of a bank. The figures are below.
- **All a segment can be turned** and it takes the same bytes, so each one is stored in
  the form that leaves the fewest cells to mirror, which is the slowest thing of the walk.

The segments, measured with the 56 screens of Cesare: the bytes of the cells, without
their table, and the milliseconds to walk the table and decode, on average and
in the slowest screen, worked out from the instructions (with the Greedy, the
walk alone is 33 and 32):

| Segments                      | 4 colours, 16 bytes |          | ZX 128, 8 bytes |         |
|-------------------------------|---------------------|----------|-----------------|---------|
|                               | Bytes               | ms       | Bytes           | ms      |
| One                           | 10,919              | 183, 231 | 5,968           | 94, 143 |
| Of 32 cells                   | 11,149              | 83, 122  | 6,064           | 59, 97  |
| Of 16 cells                   | 11,345              | 71, 97   | 6,176           | 54, 75  |
| Of 8 cells                    | 11,767              | 64, 83   | 6,403           | 50, 69  |
| Cut where it pays, 32 at most | 11,163              | 62, 95   | 6,116           | 48, 74  |

Measured in the machine, drawing a screen, average of the 56 rooms in milliseconds:

|                                                           | Greedy | Chain |
|-----------------------------------------------------------|--------|-------|
| CPC 6128, 4 colours                                       | 390    | 395   |
| ZX 128, with the unpacking of the dataset when it changes | 539    | 545   |

The difference is smaller than the one worked out above, probably because the segments are
stored in the form that leaves fewer cells to mirror.

The mask is of bytes and not of rows of pixels: with a bit for each row of 2 bytes, the
4 colours take 2,200 bytes more.

**The choice.** The bytes of each one are those of the cells and of the packed table; the
grids are not counted, as they take the same. The code of the Chain is 56 bytes and the
buffer, and is in the program only if the Chain is selected: it has to win by more than
that. The bytes that are lost at the end of each bank (with the Chain, less than a
segment) are not known yet when datagen chooses, and are not counted.

| Cesare, bytes of cells and table | Jigsaw | Greedy | Chain  |
|----------------------------------|--------|--------|--------|
| 4 colours                        | 15,732 | 14,191 | 11,809 |
| ZX 128                           | 7,777  | 7,131  | 6,759  |

## Drawing a screen, with banks

The sprite library keeps the address of the cell of each position, and reads it at
each redraw, so the cells of the screen shown must be in memory that is always there.
`cell_map_draw()` (`engine/src/cell_map.c`), called by `map_draw_screen()` between the
background and the BTILEs:

1. pages the bank of the dataset of the screen and unpacks its grid;
2. pages the bank of the table and unpacks it;
3. marks in the table (bit 7) each cell that is in the grid;
4. walks the table, adding the distances, or decoding the segments of the Chain. Each marked
   cell is copied to the next free place of low memory, mirrored if needed, and its byte
   in the table becomes the number of that place. The cells are walked in the order that
   they are stored, so each bank is paged once;
5. pages the base memory again. If the game has a `GAME_FUNCTION TYPE=USER_CELLS_LOADED`, it is
   called here, and can change the cells copied ([COLOUR-THEMES.md](COLOUR-THEMES.md));
6. puts the cells in the screen, as obstacles.

The low memory, below the tables of JSP, from the top down:

| What                    | Bytes                                                      | Needed                    |
|-------------------------|------------------------------------------------------------|---------------------------|
| The cells of the screen | the most in one screen, 256 at most, by the size of a cell | while the screen is shown |
| The grid                | 2 for each cell of the game area                           | while it is drawn         |
| The table               | 1 for each cell of the game, and 1                         | while it is drawn         |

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

|                                     | Without | With    |
|-------------------------------------|---------|---------|
| Unpack the dataset, when it changes | 228-285 | 38-110  |
| Draw the screen                     | 135-212 | 272-365 |

So a screen of the same dataset takes some 0.15 seconds more to show, and one of another
dataset the same or less than before.

The 56 rooms of that version of the game, in bytes of the banks 4-7: 42,067 of datasets
without cell maps, with a shared block of 2,047; 26,792 of datasets and grids and 7,791 of
cells with them.

## On the ZX Spectrum 128

The same files, table, pieces and walk, with both sprite libraries. What is different:

**The attributes.** With `COLOR MODE=MONO` there are none to store: the cells are drawn
with `game_state.default_mono_attr`, as the BTILEs are. With `MODE=FULL` each grid has a
third plane, after the two of the numbers: the attribute of each cell of the game area.
Where there is no cell, it repeats the one before, that packs best. The other way is to
number the cells by drawing and attribute, with the attributes in a packed list for the
game. Both measured, in bytes (cells, table and grids; Cesare is a MONO game, and its
figures are with the colours of a mock-up in 4 inks):

| Game             | Screens | Cells | A plane in each grid | Cells by drawing and attribute                  |
|------------------|---------|-------|----------------------|-------------------------------------------------|
| Cesare, coloured | 56      | 1,434 | 26,453               | 25,704 and what the table grows (1,671 numbers) |
| `mapgen`         | 7       | 34    | 687                  | 642                                             |
| `tutorial`       | 4       | 40    | 620                  | 570                                             |
| `default`        | 3       | 27    | 584                  | 469                                             |

The second is smaller, by 3% in the only big game and some 100 bytes in the small ones,
but it is not the one used: in low memory it takes a byte more for each number of the
game and not for each cell of the game area (some 1,300 bytes more in Cesare), a cell in
two colours is there twice and counts twice for the 256 of a screen, and a cell at
distance 0 with no flags, that it needs, is the end of the table.

**The memory.** The banks are paged at `0xC000`; the program, the stack, the interrupt
and the tables that banktool writes are below, and the build checks it
(`lowmemcheck`). The cells, the grid and the table are at the end of the dataset
buffer, that starts at `0x5B00`: below the heap with SP1, and below the IM 2 vector table
with JSP, that has no heap. That memory is contended, as the dataset buffer always was.
The sprite library's data are in bank 0 above `0xC000`, not paged during the walk, but
nothing is drawn then.

**The measured game.** Cesare for the ZX 128 with SP1, `MODE=MONO`, 56 screens, in bytes:

|                                                 | `BTILE` | `CELLMAP` |
|-------------------------------------------------|---------|-----------|
| Datasets, packed (with their grids)             | 52,166  | 27,295    |
| Cells and table                                 | 0       | 6,759     |
| Largest dataset, unpacked                       | 10,086  | 2,557     |
| Low memory of the cells, the grid and the table | 0       | 3,963     |
| Code                                            | 12,010  | 12,616    |
| Free in banks 1, 3, 4, 6 and 7                  | 2,208   | 20,320    |
| Free in low memory                              | 1,003   | 3,455     |

The vector table is at `0x8C00` in the first one, as the largest dataset needs it, and at
`0x8000` in the second. Entering a room takes, on average, 485 ms and 531 if its dataset
is the one that was there (25 rooms), and 558 and 557 if not (31 rooms).

**Loaders.** The cells are in the `bank_<n>.bin` files with the datasets, so the tape and
the +3 loaders do not change.

## On the ZX Spectrum 48

There are no banks, and no dataset is packed: the placements, the BTILEs and their
pointers are in memory all the time. So here a grid saves more, and most of the work above
is not needed. The cells are in the program, one after another, and the sprite library
reads them where they are: no table, no copy, no limit of cells in a screen. This is why
no cell is overlapped, nor stored as another one mirrored. A grid is packed with ZX0
and goes in the program too, with a table of the address of each one, and is unpacked to a
buffer of the program: a byte for each cell of the game area, another one if the game has
more than 255 cells, and another one with `MODE=FULL`.

The build says what all this takes:

```
  cell maps: 272 bytes of cells and 376 of packed grids in the program, and 1260 to unpack one
```

See "All the figures" in [SCREEN-STORE.md](SCREEN-STORE.md#all-the-figures): `mapgen` wins
1,030 bytes and all the others lose, 544 to 1,714.

The buffer, the unpacker of ZX0 and the code are about 1,700 bytes that do not depend on
the number of screens, so a few screens of repeated objects lose and many full ones win. As
an estimate, not built: the scenery of 6 screens of Cesare (its dataset 1) takes 11,221
bytes, and 4,837 as cell maps, before those 1,700.

## On the CPC 464

The one of the ZX 48, without attributes: the cells have the size of the `CPC_MODE`, 8, 16
or 32 bytes, and the buffer has one byte for each cell of the game area, or two if the
game has more than 255 cells. With less to add (some 950 bytes) it wins in `mapgen` 1,743
bytes and in `tutorial` 66, and loses 975 in `default`; the table is in
[SCREEN-STORE.md](SCREEN-STORE.md#all-the-figures).

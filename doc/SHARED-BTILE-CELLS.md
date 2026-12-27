# BTile cells shared by the datasets (CPC 6128 and ZX Spectrum 128K)

An option of the CPC 6128 build (#516) and of the ZX Spectrum 128K one: the BTile
cells that several datasets use are stored once, in a block of RAM that is always
there, and not once in each dataset. The datasets get smaller, so more screens
fit in the memory banks. It is off by default, and drawing takes the same time
with it.

The text explains it on the CPC 6128. The idea, the choice of the cells and the
advice about grouping the screens are the same on the ZX 128K, but the settings, the
place of the block and how it gets there are not: see
[On the ZX Spectrum 128K](#on-the-zx-spectrum-128k).

The first half of this document is for the author of a game: what problem it
solves, how to turn it on, and when it pays. The second half, from "How datagen
builds the block", is for whoever works on the engine.

## The problem

A BTile is a rectangle of cells of 8x8 pixels. On a banked machine the BTiles
are stored in the datasets: each dataset has the BTiles of its own screens,
complete, because only one dataset is in memory at a time, unpacked in the
dataset buffer. If screens of three datasets use a BTile, its cells are in the
three.

Inside a dataset datagen already stores each different cell once
([BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md)). Between datasets it does not.
For example, a game has a wall made of this brick, 8 bytes in a mode of one bit
per pixel:

```
########   0xFF
#.......   0x80
#.......   0x80
#.......   0x80
########   0xFF
....#...   0x08
....#...   0x08
....#...   0x08
```

If screens of datasets 0, 1 and 2 have that wall, the same 8 bytes are stored
three times, however many walls each dataset has:

```
bank 5: dataset 0  [ ... FF 80 80 80 FF 08 08 08 ... ]
        dataset 1  [ ... FF 80 80 80 FF 08 08 08 ... ]
bank 6: dataset 2  [ ... FF 80 80 80 FF 08 08 08 ... ]
```

ZX0 does not solve this. It packs a repeated sequence as a reference to an
earlier copy in the data it has already unpacked, and each dataset is packed on
its own, because it must be possible to unpack any of them without the others.
When dataset 2 is unpacked, the brick of dataset 0 is not there to refer to, so
the first brick of every dataset is paid for again.

With the block, the brick is in low RAM all the time the game runs, and the
three datasets only have its address:

```
low RAM:           [ ... FF 80 80 80 FF 08 08 08 ... ]   at 0x0128, say
bank 5: dataset 0  [ ... pointer to 0x0128 ... ]
        dataset 1  [ ... pointer to 0x0128 ... ]
bank 6: dataset 2  [ ... pointer to 0x0128 ... ]
```

The pointers are not new: a BTile has always been a table of pointers to its
cells. Only the address in them changes.

## Turning it on

The settings are in `memory_map.cpc-banked` of the engine configuration. Do not
edit the engine's file: put them in the `rage1-config.yml` of the game, beside its
`game_data/` ([USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), "Changing the engine
configuration for one game"). Give the block a size, and move the dataset buffer
up to leave room for it:

```
memory_map:
  cpc-banked:
    banked_dataset_base:        0x0900      # the engine's: 0x0100
    shared_btile_cells_size:    2048        # the engine's: 0
```

The engine's `shared_btile_cells_base`, `0x0100`, is right for almost any game.
Then build as always. Nothing changes in the game's data or code, nor in its
builds for other machines, which do not read these settings. But from then on
all its builds need a RAGE1 with this option: an older one stops at the keys it
does not know. The block is at most `shared_btile_cells_size` bytes, and if no
cell is in two datasets there is none.

### Choosing the address and the size

Start with the values above, and look at the `shared BTile cells` line of the
build, described below. If the block is not full, lower the size to what it uses,
and the buffer with it. If it is full, there are probably more cells to share: try
a bigger one while the largest dataset fits. The limits:

- **`shared_btile_cells_base`**: leave it at `0x0100`, right above the stack.
  The build accepts from `0x0100` to `0x0200` (see "The checks of the build").
- **`shared_btile_cells_size`**: the block and the dataset buffer share the RAM
  from `0x0100` up to the tables of JSP, the sprite library: 12,211 bytes in
  `CPC_MODE` `1_MONO` and `1` ([CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md) has the
  other modes). So the most it can be is that room less the largest dataset,
  unpacked. The largest dataset gets smaller too, by the cells it no longer
  stores.
- **`banked_dataset_base`**: `shared_btile_cells_base` plus the size, or higher.

A cell takes 8 bytes in `CPC_MODE` `1_MONO` and `2`, 16 in `1` and `1_IMASK`
and 32 in `0` and `0_IMASK`: 2,048 bytes hold 256, 128 or 64 cells, and some
more because they overlap (see "How datagen builds the block").

### Seeing what you gain

The build prints, for each dataset, its size and the most it can have:

```
-- dataset_0.bin uncompressed: 8406 bytes (max 10163)
-- dataset_0.zx0 compressed: 5135 bytes
```

and, at the end, the use of the low RAM and the end of `GAME`, the disc file
with the program:

```
  low memory: stack $0040-$00FF (192 bytes), dataset buffer $0900-$2F15 (largest dataset 9750 bytes), 413 bytes free, JSP tables $30B3-$3FFF
  shared BTile cells: $0100-$08FE (2047 bytes of 2048)
  GAME: $0200-$4E0B (the program: 30188 bytes, 17006 packed)
```

`2047 bytes of 2048` is what the block has and what it can have: with a few
bytes left, less than a cell, it is full. If the line
`shared BTile cells` is not there, there is no block: the size is still 0, the
game has only one dataset, no cell is in two datasets, or the build is not for
the CPC 6128. The configuration that the build used is
`build/generated/rage1-config.yml`; it is not there if the build did not find a
`rage1-config.yml` in the game.

The gain is the difference in the `compressed` sizes: note them down before you
turn it on, or run `make mem` before and after, and compare the `FREE` line of
each bank. With the block, `make mem` has one more row in its low memory table,
`sharedcells`.
Look at the total: one dataset can end a few bytes larger, packed, although all
of them together are smaller.

### What it costs, and when it does not pay

It costs low RAM, which only the dataset buffer can use, and as many bytes more
in `GAME`, where the block is not packed. It takes no memory of the program or
of the banks, and no time while the game runs. The gain is only room in the
banks: the program does not get smaller.

Leave it off if:

- **The datasets fit in the banks.** There is nothing to win.
- **The game has one dataset**, or its datasets have few cells in common: for
  example stages with a tileset each.
- **The largest dataset needs the whole buffer**, and moving screens to another
  dataset does not solve it.
- **What fills the banks is something else.** Only the cells of BTiles go to
  the block. The tables of pointers and attributes of the BTiles, the sprites,
  the screens and the rules stay in each dataset, and music and codesets (the
  game's code that is in the banks) do not change.

## On the ZX Spectrum 128K

The keys are the same, in `memory_map.zx128`. This is a game with JSP and a
block of up to 2,048 bytes:

```
memory_map:
  zx128:
    shared_btile_cells_base:    0xE040
    shared_btile_cells_size:    2048        # the engine's: 0
```

### Where it goes

Between the end of the program and the data of the sprite library, so the base is
the start of that data less the size:

| Sprite library | Its data start at | Base for 2,048 bytes |
|---|---|---|
| JSP | `0xE840` | `0xE040` (the engine's value) |
| SP1 | `0xD1ED` | `0xC9ED` |

```
0x5B00  dataset buffer
0x8000  vector table, stack, jump of the interrupt
0x8184  the program
...     free
0xE040  block of shared cells: 2,048 bytes
0xE840  JSP's tables
0xFFFF
```

So here the block takes memory from the program, and not from the datasets. A game
with JSP has 5,715 bytes more there than one with SP1, less what JSP's code is
bigger. With SP1 there is usually little left: the block works the same, but look at
`FREE` in `make mem` first.

### Seeing it

The build prints the room that is left for the program, and the block:

```
  OK: the main binary ends at $D433, 3085 bytes free below the shared BTile cells at $E040
  shared BTile cells: $E040-$E10B (204 bytes of 2048)
```

`make mem` has the row `sharedcells`, and one dataset more than the game has: it is
the block, which is stored packed in a bank as if it were a dataset, numbered after
the last one. So the gain in the banks is what the datasets lose less the packed
block. It takes no other room in the tape or the program, but for the few bytes
that copy it.

The banks are filled by trying orders of the datasets until one fits. With one
more dataset, a build whose datasets do not fit takes longer to say so.

### How it gets there

`init_datasets()` (`engine/src/dataset.c`) does it once, when the program starts:

1. It activates the dataset of the block, as any other: it is unpacked to the
   dataset buffer.
2. It copies it from the buffer to its address.
3. It activates dataset 0, as always.

It goes through the buffer because the packed block and its final place can be in
the same addresses: the banks are paged in at `0xC000`, over bank 0. That is why
the block cannot be bigger than the largest dataset allowed.

The SUBs run before the program starts, so they can use the memory of the block
(an intro, for example). What must not touch it is the program, once it has
started: a game that uses for itself the free memory above the program has to
count the block out.

### Why it can be in bank 0

With JSP, and with SP1 if the block is above `0xC000`, the block is in bank 0,
which is not there while another bank is paged in at `0xC000`. The cells are read
only by the sprite library: the engine passes it the pointers of a BTile, and
never looks at the bytes. And the library needs bank 0 anyway each time it draws,
because its own data are there, above the block. So the rule is the one that
there was already: nothing draws while another bank is paged in
([CODESET-DESIGN.md](CODESET-DESIGN.md), "Library code, home code and memory above
0xC000"). If a game follows it, the block is safe. Code of a codeset that reads
by itself the bytes of a cell would not find those of the block.

### The checks of the build

The place is checked right after the program is linked, with the whole size,
also if the block turns out smaller:

| Message | What to do |
|---|---|
| `the main binary ends at $<address>, <n> bytes into the shared BTile cells at $<base>: reduce the program size` | make the program or the block smaller, and with a smaller block raise its base. It is also the message for a base that is below the program |
| `the shared BTile cells, <size> bytes at $<base>, end <n> bytes into <library> data at $<address>: lower their address or their size` | the base is not right for this size, or for this sprite library |
| `** ERROR: the shared BTile cells (<size> bytes) go through the dataset buffer, which has <n> bytes: ...` | lower the size (this one comes before, when the datasets are packed) |

## Measured gains

### Cesare, a game of 56 screens

A port of a ZX 128K game in `CPC_MODE 1_MONO`, built four times: with the screens
grouped as in the ZX version or grouped again for the CPC, and without the block
or with one of 2,048 bytes. Nothing else changes. Sizes in bytes:

| Datasets | Block | All, unpacked | All, packed | Largest, unpacked | Fits in the banks |
|---|---|---|---|---|---|
| 10, as on the ZX | no | 87,458 | 52,278 | 10,338 | no |
| 10, as on the ZX | 2,048 | 78,327 | 44,294 | 9,342 | yes |
| 9, grouped again | no | 83,169 | 48,224 | 10,827 | no |
| 9, grouped again | 2,048 | 76,115 | 42,020 | 9,750 | yes |

With its original groups the game gets 7,984 bytes of the banks for 2,048 bytes
of low RAM, 15 % of its datasets, and that is what makes it fit. Without the block
the build stops with `There is no dataset layout possible with the available memory
banks`, the bytes that do not fit, and the other `SCREEN_STORE`
([SCREEN-STORE.md](SCREEN-STORE.md)).

The block is full in both cases, and leaves the dataset buffer 821 and 413
bytes over the largest dataset. In the new groups it has 302 cells, 46 more than
would fit without overlapping them, and they are used like this:

| Cells | 81 | 106 | 52 | 19 | 35 | 8 | 1 |
|---|---|---|---|---|---|---|---|
| Datasets that use each | 2 | 3 | 4 | 5 | 6 | 7 | 8 |

The one in 8 datasets is the empty cell, 8 bytes at 0. `GAME` ends at `0x4E0B`,
12,788 bytes below its limit.

### Cesare on the ZX 128K

The same game built for the ZX 128K with JSP (a trial, the released one uses
SP1), with its 10 datasets, without the block and with one of up to 5,712 bytes, in which
all the cells that two datasets share fit:

| Block | Datasets, unpacked | Datasets, packed | Block, packed | Largest, unpacked |
|---|---|---|---|---|
| no | 85,010 | 52,166 | | 10,086 |
| 4,293 used | 71,181 | 40,135 | 3,788 | 8,426 |

The banks get 8,243 bytes for 4,293 bytes above the program, where nothing else was.
The largest dataset is 1,660 bytes smaller, so the dataset buffer can be too, and the
program can start lower.

### The test games of RAGE1

Two games of three datasets each, in `CPC_MODE 1_IMASK` (cells of 16 bytes), with
a size of 2,048:

| Game | Block | All, unpacked | All, packed | Largest, unpacked |
|---|---|---|---|---|
| `games/default_jsp` | no | 4,546 | 2,566 | 1,932 |
| `games/default_jsp` | 404 used | 3,476 | 1,897 | 1,531 |
| `games/monochrome` | no | 4,427 | 2,413 | 1,968 |
| `games/monochrome` | 418 used | 3,335 | 1,740 | 1,557 |

They save about 27 % of their datasets, but only 669 and 673 bytes, and they
fitted already: they are examples of games that do not need it. They also show a
block that is not full. For `games/default_jsp`, `shared_btile_cells_size: 404` and
`banked_dataset_base: 0x0294` give the same with 1,644 bytes more for the buffer.

## Grouping the screens

How the screens are grouped in datasets (`DATASET` in each screen) changes the
gain, and the block changes which grouping is best.

- Without the block, the rule of [DATASET-TIPS.md](DATASET-TIPS.md) is the
  only tool: put together the screens that share the most tiles, so that their
  cells are stored once.
- With it, a cell that many datasets use costs nothing more in any of them. What
  still counts is the rest: the cells that did not enter the block. Screens
  that share those should be together.
- So first group the screens well, and then turn the block on. The block takes
  the cells in more datasets first, that is, the ones no grouping can bring
  together: a wall, a floor, an empty cell.

The figures of Cesare show both effects. Grouping its screens again saves 4,054
bytes, and the block 7,984; the two together 10,258, less than the sum, because
part of what each one saves is the same. The new groups were searched with
the block on, by a script of the game that looks for the groups and for the
cells of the block together; without the block, other groups could be better.

`tools/dsopt.pl` groups screens by the tiles they share, and does not know about
the block.

## How datagen builds the block

`shared_btile_cells()` in `lib/RAGE/Datagen/Btiles.pm`, called with the base and
the size of `datagen.pl -S <base>,<size>`, which `make data-cpc6128` and `make data`
(ZX) pass from the configuration:

1. It takes the BTiles of every dataset, with all their frames, and compiles
   their cells to bytes. The home dataset, the assets that are in
   the program and so always in memory, does not count. Two cells are the same if
   their bytes are, so in a mode with colours the same drawing in other colours
   is another cell.
2. It drops the cells that only one dataset uses. In the block they would save
   room in the bank, but at the price of low RAM that a repeated cell uses
   better.
3. It sorts the rest: first those in the most datasets; between them, those that
   appear the most times in the BTiles; between those, by their bytes, so that
   the same data always gives the same block.
4. It takes cells from the top while they fit in the size. They are not put one
   after another, but overlapped: if one ends with the bytes another one starts
   with, those bytes are stored once. The order in the block is the one that
   shares the most, with the greedy of
   [BTILE-DATA-DEDUPE.md](BTILE-DATA-DEDUPE.md), the same that the cells of a
   dataset have. So it starts with the cells that fit without that, 256 of 8
   bytes in 2,048, and adds the next one, overlapping all of them again, until
   the block would be longer than the size.
5. It writes the block to `build/generated/shared_btile_cells.bin`. If there are
   no cells it writes no file.

For example, four cells in 22 bytes, and not 32:

```
the cells, from the top:  A  00 00 00 00 00 00 00 00
                          B  00 00 00 FF FF 00 00 00
                          C  FF 80 80 80 FF 08 08 08
                          D  08 08 08 FF 00 00 00 00

the block:  FF 80 80 80 FF 08 08 08 FF 00 00 00 00 00 00 00 00 FF FF 00 00 00
          C FF 80 80 80 FF 08 08 08
          D                08 08 08 FF 00 00 00 00
          A                            00 00 00 00 00 00 00 00
          B                                           00 00 00 FF FF 00 00 00
```

The address of a cell is then the base plus its position in the block. It can be
any byte, not only a multiple of the cell size.
`generate_btiles()` uses it when it writes the BTiles of a dataset. The cells of
the block are left out of the dataset's array, and their pointers are numbers
instead of places in that array. In `build/generated/datasets/dataset_<n>.src/main.c`:

```
uint8_t *btile_Wall_frame_0_tiles[ 2 ] = {
	(uint8_t *) 0x0128,
	&all_dataset_btile_data[ 40 ]
};
```

The first cell is in the block and the second in the dataset. A dataset whose
cells are all in the block has no array. The duplicates inside a dataset are
removed as before, among the cells that are left.

### Drawing does not change

`btile_draw_frame()` (`engine/src/btile.c`) passes each pointer of the table to
the sprite library, as before, and the library reads the 8, 16 or 32 bytes
there. It does not know where they are, and the block is in RAM that is always
mapped, like the dataset buffer. No engine code was changed for this: in the
running game there is only different data. (On the ZX 128K there is the copy of the
block, when the program starts.)

### One BTile, byte by byte

BTile 65 of dataset 0 of Cesare, 2 columns by 3 rows, in `CPC_MODE 1_MONO`. The
addresses are those of the dataset when it is unpacked at `0x0900`:

```
0x0900  the dataset: 155 BTiles, table at 0x1AF9
        9B 00  F9 1A ...

0x1BFD  BTile 65 (0x1AF9 + 65 * 4): 3 rows, 2 columns, pointers at 0x148D
        03 02  8D 14

0x148D  its pointers, a row at a time
        E7 0A  05 08     0x0AE7  0x0805
        D1 11  22 08     0x11D1  0x0822
        56 0C  A9 0F     0x0C56  0x0FA9

0x0AE7  in the dataset              0x0805  in the block
        80 CD 33 86 88 90 E0 01             E2 83 81 C0 61 77 DE 83
```

A pointer below `0x0900` is to the block, and one above to the dataset, but
nobody looks at that: the two are addresses of 8 bytes. Dataset 5 has the same
`0x0805` in its pointers, and not the 8 bytes.

Of the 12,011 pointers in the nine datasets, 8,977 are to the block, 75 %.

The pointer goes further than the dataset. To put a tile, JSP does not copy its
pixels: it keeps the pointer in its table of the background (BTT, two bytes for each
cell of the screen). It reads the 8 bytes when it paints the cell, and again each
time a sprite moves over it and the background has to be under the sprite. So
the cells have to be readable at any moment of the game, and not only while the
screen is drawn. That is why they cannot stay in a bank, and why the block is in
RAM that is always there.

## The memory map

Low RAM without the block and with one of 2,048 bytes, in `CPC_MODE` `1_MONO`
and `1`:

```
        without                              with
0x0040  stack, down from 0x0100              stack, down from 0x0100
0x0100  dataset buffer, and free RAM:        block of shared cells: 2,048 bytes
        12,211 bytes
0x0900                                       dataset buffer, and free RAM:
                                             10,163 bytes
0x30B3  JSP's tables                         JSP's tables
0x4000  the screen, and the banks            the screen, and the banks
0x8000  the program                          the program
```

Nothing writes in the block once the game has started. The datasets are unpacked
above it, and the stack is below it.

The block cannot start below `0x0100`: the sprite library takes a pointer below
`0x0100` as the number of a tile (#412). The dataset buffer has the same limit.

## The boot, step by step

The block travels inside `GAME`, so there is no file for it. In memory, when
AMSDOS has loaded it at `boot_org` (`0x0200`), it is:

```
0x0200  the code of the boot stage (engine/loader-cpc-banked/boot.asm)
        the block (boot_shared), not packed
        14 bytes of code that copy it (boot_copy_shared)
        the program, packed (boot_payload)
...     it must end at or below 0x8000
```

1. The boot stage loads the banks, `GAME.B<n>`, and the SUBs (single use blobs,
   code of the game that runs once at boot) if there are any, with the firmware
   on.
2. It switches the interrupts, the firmware and the ROMs off, puts the stack
   below `0x0200`, and runs the SUBs.
3. It unpacks the program to `0x8000`.
4. It clears `0x4000-0x7FFF` and shows it as the screen, and leaves a handler
   that does nothing at the interrupt vector.
5. It jumps to `boot_copy_shared`, which copies the block to
   `shared_btile_cells_base` with an `ldir` and jumps to the program at
   `0x8000`.

The copy is the last step because it writes over the boot stage itself. The
block goes to `0x0100-0x08FF`, where the stack of step 2 and the code of the boot
stage are. It is safe for three reasons:

- `ldir` copies upwards, from the first byte to the last, and the destination
  is below the source. A byte is always read before something is written on it.
  The build makes sure of it with a stricter rule, that the block does not start
  above `boot_org`: its place in `GAME` is later, after the code.
- The copying code is right after the block, so it is above the last byte that
  the copy writes.
- The interrupts are off and the copy does not use the stack. The program sets
  its own when it starts.

So the copy needs no code in another place, such as the RAM of the stack at
`0x0040-0x00FF`. The order inside `GAME` is what makes this possible: the block
is before the packed program, and not at the end, also to keep it below `0x4000`,
where step 4 would clear it.

### Why it is not packed

There is little to win. The block of Cesare, 2,047 bytes, takes 1,846 packed: 201
bytes less in `GAME`, which has 12,788 to spare, and about a second of tape. And
it could not be the last step any more: the unpacker is in the code of the boot
stage, where the block goes, and it uses the stack. It would have to be copied
to another place first.

### Disc, tape, loading screen and SUBs

- **Disc**: the block is in `GAME`.
- **Tape** (`game.cdt`): its `GAME` is another build of the boot stage, which
  does not restart the firmware. It has the block too.
- **Loading screen**: `GAME` is then the stage that shows the picture, and the
  boot stage, with the block, is the file `MAIN`. It is the same build as the
  one of the tape.
- **SUBs**: they are loaded and run before the program is unpacked, so they
  must not touch `GAME`. The block makes `GAME` longer, so there is less room
  for them: check their `LOAD_ADDRESS` if the build complains. A SUB with
  an `ORG_ADDRESS` other than its `LOAD_ADDRESS` is swapped with what is there
  while it runs: it may be over the packed program, but not over the block. See
  [SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md).

## The checks of the build

If the size is not 0, the build checks the settings after datagen and before it
compiles anything. The message is

```
the shared BTile cells, <size> bytes at <base> (memory_map.cpc-banked.shared_btile_cells_base and _size): the block <problem>
```

and the problem, one of:

| Problem | What to do |
|---|---|
| `starts below 0x0100 or stack_top <address>` | the block would be on the stack, or where the sprite library cannot read a cell: raise `shared_btile_cells_base` |
| `starts above boot_org <address>` | the copy could write over what it has not read yet: lower `shared_btile_cells_base` |
| `ends above banked_dataset_base <address>` | the datasets would be unpacked over the block: raise `banked_dataset_base` or lower the size |

It checks with the whole size, also if the block turns out smaller.

The checks that were there before count the block too:

| Message | Meaning |
|---|---|
| `** ERROR: dataset_<n>.bin (<size>b) > DATASET_MAXSIZE (<max>b): <n> bytes too many: ...` | the dataset does not fit in what is left of the buffer: make the block smaller, or move screens to another dataset |
| `** ERROR: <file>, the boot stage and the packed program, ends at $<address>, past crt_org_code $8000, where it unpacks the program` | `GAME` with the block is too long: make the block, or the program, smaller. The file is `boot.bin` (disc) or `boot_nr.bin` (tape, and `MAIN` of a loading screen) |
| `SINGLE_USE_BLOB: SUB '<name>' loaded at <range> overlaps the boot stage GAME at <range>` | raise its `LOAD_ADDRESS` |
| `SINGLE_USE_BLOB: SUB '<name>' run at <range> overlaps the boot stage GAME at <range>` (`code` instead of `GAME` if it is swapped) | raise its `ORG_ADDRESS` |

## Limits

- **Only on the CPC 6128 and the ZX 128K.** On the CPC 464 and the ZX 48K there
  is a single dataset, always in memory, and nothing to share: `datagen.pl` ignores
  `-S` there.
- Only the BTiles of the datasets share cells, not those of home, nor the
  sprites.
- One block for the whole game, always in memory. It cannot change from one
  stage to another.

## Tests

`tests/tools/T-datagen-31.t` (the choice of the cells and the pointers),
`tests/tools/T-loader-05.t` (the boot stage run in a Z80 simulator, and the
checks of the build), `tests/tools/T-mem-01.t` (`make mem`) and the tier C case
`C-default_jsp-cpc6128-tileblock` (a game that runs with the block in a CPC
emulator), and `tests/tools/T-config-03.t` (the block turned on by the
`rage1-config.yml` of a game). On the ZX 128K, `tests/tools/T-loader-06.t` (the
block as a dataset, and the checks), `tests/tools/T-make-05.t` (its place) and the
tier I cases `I-default_jsp-tileblock` and `I-default-tileblock` (three screens
of a game with the block, with JSP and with SP1, are those of the game without it,
and no cell is read with another bank paged in); see [TEST-PLAN.md](testing/TEST-PLAN.md).

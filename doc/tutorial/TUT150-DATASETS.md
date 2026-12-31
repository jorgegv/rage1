_[Versión en español](es/TUT150-DATASETS.md)_

# Using extra memory banks for game data

In [chapter 13](TUT130-BUILD128.md) we built our game for the 128K
Spectrum, and the build asked us for something new: a `DATASET` for every
screen.  We gave all four screens the same one, dataset 0, without asking
too many questions.  In this chapter we see what a dataset is, where it
lives in the 128K memory, and why the final game splits its screens into
two datasets.

## Where the game data goes

On the 48K Spectrum everything is in one place: the main program, from
`0x5F00` up, holds the engine code, our own code and all the game data
(screens, BTiles, sprites, rules...).
The more screens our game has, the less room is left.

The 128K Spectrum has 80 KB more RAM, in five extra 16 KB banks, but the
Z80 cannot see it all at once: only one bank at a time, paged in at
`0xC000-0xFFFF`.  And RAGE1 needs that address range for itself: the end of
the main program and the sprite library's data (JSP's tables, at
`0xE840-0xFFFF`) are there.  So the extra banks cannot hold data that the
game uses directly: whatever we put there must be copied to the normal
memory before it can be used.

This is what a **dataset** is: a group of screens, with all that they need,
which the build compiles, compresses and stores in one of the extra banks.
During the game, RAGE1 keeps one dataset unpacked in a buffer in low
memory, from `0x5B00` up: the Spectrum's printer buffer and, from
`0x5C00`, the BASIC system variables and program area, which a RAGE1 game,
never going back to BASIC, can take for itself.  When Marcos goes into a
screen of another dataset, the engine pages in its bank, unpacks the
dataset into the buffer, and pages bank 0 in again.  Going into a screen of
the dataset that is already unpacked costs nothing.

The full memory maps, with all the addresses, are in
[MEMORY-MAP.md](../design/MEMORY-MAP.md); the design of datasets is in
[BANKING-DESIGN.md](../design/BANKING-DESIGN.md).

## What goes into a dataset

`datagen`, the RAGE1 tool that turns our `.gdata` files into C code, puts
in each dataset:

- its screens, with everything placed on them: the BTiles (also the
  background one), the enemies, the items, the hotzones and the screen's
  flow rules;
- the BTiles and the sprites that those screens use.

Some things are needed everywhere, so they always stay in the main program
(the *home* dataset): the hero's sprite and his bullet's, the BTiles of the
inventory items and of the lives, the rules of the game events, and any
BTile with `DATASET home` in its definition (see `BTILE` in
[DATAGEN.md](../design/DATAGEN.md)), e.g. for a menu screen that draws BTiles.

A BTile or a sprite that screens of two datasets use is stored in both.
And our toys are in two places: in the home dataset, because they are
inventory items, and in dataset 0, because the bedroom shows them in their
places on the floor (the dotted outlines) when Marcos brings them back.

What happens in a screen is not lost when its dataset is unpacked again:
which toys Marcos has taken, which places on the bedroom floor are
full, which enemies he has killed... the engine keeps that state in the main program,
not in the dataset.

## Splitting the screens

This is the final `zx128/game_data/patches/map/datasets.gdata`:

```
// the 128K stage: on 128K every screen goes in a numbered dataset, which is
// kept compressed in a memory bank and unpacked when Marcos enters one of
// its screens
PATCH_SCREEN NAME=Bedroom
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=Hallway
	DATASET		0
END_SCREEN

PATCH_SCREEN NAME=LivingRoom
	DATASET		1
END_SCREEN

PATCH_SCREEN NAME=Garden
	DATASET		1
END_SCREEN
```

Besides the comment at the top, the only change from chapter 13 is the `1`
of `LivingRoom` and `Garden`.
I grouped the screens as Marcos walks: the bedroom and the hallway, at the
top of the map, in dataset 0; the living room and the garden, at the
bottom, in dataset 1.  So the dataset only changes when Marcos goes through
the door between the hallway and the living room.

Why bother, if all four screens fitted in dataset 0?  Because the buffer
has a limit, and a real game reaches it soon.  Let's look at the numbers.

## Checking the sizes

Let's build the game for the 128K again:

```
make build PLATFORM=zx128
```

Among the build messages there are now two datasets, each compiled,
measured and compressed:

```
Compiling DATASET build/generated/datasets/dataset_0.bin ...
Compiling DATASET build/generated/datasets/dataset_1.bin ...
-- dataset_0.bin uncompressed size: 1948 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1118 bytes
-- dataset_1.bin uncompressed size: 2025 bytes
Compressing DATASET build/generated/datasets/dataset_1.bin ...
-- dataset_1.zx0 compressed size: 873 bytes
```

and, a bit later, where everything went:

```
Bank layout:
  Bank 1: DS-0(1118b) - DS-1(873b) - TOTAL: 1991 bytes
  Bank 3: TOTAL: 0 bytes
  Bank 4: RAGE1_RESERVED(10093b) - TOTAL: 10093 bytes
  Bank 6: CS-0(20b) - TOTAL: 20 bytes
  Bank 7: TOTAL: 0 bytes
```

Both compressed datasets fit in bank 1, with plenty of room to spare.
Bank 4 belongs to RAGE1 (the parts of the engine that run from a bank, and
the music of [chapter 14](TUT140-MUSIC128.md)), and bank 6 holds a codeset,
which we will see in [chapter 16](TUT160-CODESETS.md).

`make mem` shows the whole picture:

```
    MEMORY AND BANK USAGE REPORT

BANKS 5,2,0 [Screen + Lowmem]

  SECTION       START  END     SIZE
  screen        $4000  $5aff   6912
  databuf       $5b00  $7fff   9472
  intstk        $8000  $8183    388
  startup       $8184  $8516    915
  data          $8517  $9690   4473
  bss           $9690  $983a    426
  code          $983a  $ca96  12892
  smc           $ca97  $cd4b    692
  jspbss        $cd4c  $cfc5    633
  jspdata       $e840  $ffff   6080

  TOTAL                       42885
  FREE                         6267

BANK 4 [RAGE1 code/dataset]

  SECTION                      SIZE
  rage1_code                  10093

  TOTAL                       10093
  FREE                         6291

BANK 1 [codeset/dataset]

  DATASET              SIZE   CSIZE
  dataset_0            1948    1118
  dataset_1            2025     873

  Max. allowed dataset size: 9472

  TOTAL                        1991
  FREE                        14393

BANK 6 [codeset/dataset]

  SECTION                      SIZE
  codeset_0                      20

  TOTAL                          20
  FREE                        16364
```

Compare the main program with the 48K build of the same game: its `data`
section (the initialised data, where `datagen` puts the game data) is
4,473 bytes here, and 7,912 bytes on the 48K, where it also holds the
screens.  On the 128K they have moved to bank 1.

The line to look at is `databuf`: the buffer where the datasets are
unpacked, from `0x5B00` up, and its size is also the `Max. allowed dataset
size`.  Our game uses JSP, so the buffer has all the memory below `0x8000`.
In a game that uses SP1 its top is the heap, which SP1 needs for the sprites
on the screen, and the buffer is smaller.  Every
dataset, *uncompressed*, must fit in the buffer: if one does not, the build
stops with

```
** ERROR: dataset_N.bin size (<size> bytes) is greater than <max> bytes: <n> bytes too many: move screens to another dataset or try SCREEN_STORE CELLMAP (doc/design/SCREEN-STORE.md)
```

`SCREEN_STORE` is the way the screens are stored.  Our game uses the default,
and so does this tutorial; [SCREEN-STORE.md](../design/SCREEN-STORE.md) explains the other
one, for games with many full screens.

Now compare with a single dataset.  Chapter 13 showed one, 3660 bytes
(1708 compressed), but that was before the music: since [chapter
14](TUT140-MUSIC128.md) the garden also has a rule that plays a sound
effect, and that rule goes in the garden's dataset.  So, to compare like
with like, I built the finished game again with all four screens in
dataset 0.  The build said:

```
-- dataset_0.bin uncompressed size: 3673 bytes
Compressing DATASET build/generated/datasets/dataset_0.bin ...
-- dataset_0.zx0 compressed size: 1718 bytes
```

Two things stand out:

- The two datasets together (1948 + 2025 = 3973 bytes, 1991 compressed)
  are *bigger* than the single one (3673 bytes, 1718 compressed).  This is
  the price of splitting: the walls, the floor and the ghost are used by
  screens of both datasets, so each dataset has its own copy.

- But each of them is much smaller than the single one, and the buffer
  only has to hold one at a time.  That is the point: the buffer has room
  for 9,472 bytes, so with screens like ours (some 900 bytes each) a
  single dataset would be full at about ten screens.  With datasets, the
  limit is no longer the buffer but the banks, which hold the datasets
  compressed: 16 KB each, in banks 1, 3 and 7, and then whatever is left
  in banks 6 and 4.

## Choosing the datasets

So how do we choose which screens go together?  A few rules of thumb:

- **Group the screens that the hero visits together.**  Moving between two
  screens of the same dataset is free; going into a screen of another
  dataset means unpacking it, which takes a moment.  A dataset per area of
  the map (the house, the garden, the caves...) works well, and the
  doors between areas are the only places where datasets change.

- **Group the screens that share BTiles and sprites.**  Each dataset has
  its own copy of what its screens use, so screens that share graphics
  waste less space when they are together.

- **Keep every dataset below the limit** that `make mem` shows, with some
  room to spare for the screens you have not drawn yet.

[DATASET-TIPS.md](../design/DATASET-TIPS.md) has more tips, and RAGE1 also has a
tool, `tools/dsopt.pl`, which groups the screens by the BTiles they share.

Our game now changes dataset when Marcos goes from the hallway down to the
living room.  This is the garden, from dataset 1, on the 128K (Marcos has
picked up the ball and the truck on his way):

![The garden, in dataset 1, on the 128K Spectrum](img/150-garden128.png)

On the 48K Spectrum and the CPC 464 none of this applies: there are no
memory banks, all the screens are in the main program, and the `DATASET`
lines (which are only in the `zx128/` subtree of our game) are not even
read.  The CPC 6128 does have memory banks, and RAGE1 uses datasets there
too (see [CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md)).

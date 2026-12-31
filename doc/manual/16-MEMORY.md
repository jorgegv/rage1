# Memory

[Manual](README.md) · previous: [Drawing the map with MAPGEN](15-MAPGEN.md) · next: [The Amstrad CPC](17-CPC.md)

A game has to fit in the memory of the machine, and with enough screens it will not. This
chapter says what to do then, where each part of your game goes, and which directives move
or shrink it. If your game builds and has room, you need nothing of this yet.

## In short

- `make mem`, after a successful build, says what takes the memory and how much is free.
- On the machines with 128K, the screens go in **datasets**: write `DATASET <n>` in each
  screen, and put together the screens that use the same graphics.
- If the graphics do not fit, try `SCREEN_STORE CELLMAP`. It is one line.
- If the code does not fit, move your own functions to a **codeset**.

Sections: [My game does not fit](#my-game-does-not-fit) ·
[What is in memory](#what-is-in-memory) · [Reading `make mem`](#reading-make-mem) ·
[Datasets](#datasets) · [Codesets](#codesets) · [BINARY_DATA](#binary_data-files-inside-the-game) ·
[SCREEN_STORE](#screen_store-how-the-screens-are-stored) ·
[SHARED_BTILE_CELLS](#shared_btile_cells-cells-that-several-datasets-use) ·
[SINGLE_USE_BLOB](#single_use_blob-code-that-runs-once) ·
[Changing the memory layout](#changing-the-memory-layout) ·
[Making a game smaller](#making-a-game-smaller)

## My game does not fit

The build stops with an error, and most of the messages say by how many bytes. Find yours
here. `N`, `X`, `Y` and `$....` stand for the numbers.

**A dataset is too big**

| Message | What to do |
|---|---|
| `dataset_N.bin size (X bytes) is greater than Y bytes: N bytes too many: move screens to another dataset or try SCREEN_STORE CELLMAP` | That dataset is too big for the buffer where it is unpacked. Give some of its screens another number in `DATASET`. If that is not enough, try [`SCREEN_STORE CELLMAP`](#screen_store-how-the-screens-are-stored) |
| `dataset_N.bin (Xb) > DATASET_MAXSIZE (Yb): N bytes too many: ...` | The same, on the CPC 6128 |
| `... (the cell maps take N of the buffer): move screens to another dataset or try SCREEN_STORE BTILE` | The same, in a game with `CELLMAP`. Moving screens costs very little there. Look too at the screen with the most different cells: it decides those `N` bytes |
| `... (the shared BTile cells take N of the buffer: their SIZE can be lower)` | The same. Lower the `SIZE` of [`SHARED_BTILE_CELLS`](#shared_btile_cells-cells-that-several-datasets-use), or move screens |
| `the shared BTile cells (N bytes) go through the dataset buffer, which has N bytes: lower the SIZE of SHARED_BTILE_CELLS` | Lower that `SIZE` |

**The memory banks are full**

| Message | What to do |
|---|---|
| `There is no dataset layout possible with the available memory banks: the datasets have N bytes packed, N more than what is free (N)` | All the datasets together are too big. Put together the screens that share graphics, try `SCREEN_STORE CELLMAP`, or `SHARED_BTILE_CELLS` |
| `...: the largest dataset has N bytes packed, N more than the largest free space (N)` | Split that dataset in two |
| `...: the datasets have N bytes packed and there are N free, but no order of them fits in the pieces: make the datasets smaller` | There is room, but in pieces that are too small. Split the largest datasets |
| `...: there are no datasets, as no screen has a DATASET` | Write `DATASET <n>` in the screens |
| `the cell maps (N bytes of cells and N of their table) do not fit in what is left of the banks (N bytes): N bytes too many` | Repeat more cells in your graphics, or try `SCREEN_STORE BTILE` |
| `codeset_N.bin size is greater than 16384 bytes`, `codeset_N.bin > 16384b`, or `codeset codeset_N.bin is too big (N)` | A [codeset](#codesets) is one bank at most. Take something out of it, or use another codeset (CPC 6128) |
| `banked_code.bin size is greater than 16384 bytes` | The bank of RAGE1's own code is full, and what you put there is the music. See the packed songs in [Sound and music](13-SOUND.md) |

**The program is too big**

| Message | What to do |
|---|---|
| `the main binary ends at $...., N bytes into SP1 data at $....: reduce the program size` (also `into JSP data`, `into the stack` or `into the IM 2 vector table`) | ZX: the program is too long. On the ZX 48 the screens are part of it. See [Making a game smaller](#making-a-game-smaller) |
| `... or lower the SIZE of SHARED_BTILE_CELLS`, or `N bytes into the shared BTile cells` | ZX 128: the block of shared cells takes memory from the program. Lower its `SIZE` |
| `... or try SCREEN_STORE CELLMAP` | ZX 48: the other way to store the screens may be smaller. Measure it |
| `... or try SCREEN_STORE BTILE` | Your game uses `CELLMAP`, whose own code takes some memory of the program. Try without it |
| `these symbols must be below $C000, and the highest starts N bytes over it: reduce the program size` | ZX 128: the part of the program that must be always visible is too long. Move functions and `BINARY_DATA` to a codeset, and take out of `home` the BTILEs that need not be there |
| `the loaded image ends at $...., past load_limit $A6FC: N bytes too many` | CPC 464: code and data are too long to be loaded. The screens are part of them |
| `the program ends at $...., inside JSP's tables, which start at $....: N bytes too many` | CPC 464: code, data and variables are too long. In `CPC_MODE 2` those tables are twice as big |
| `the program ends at $....., past 0xFFFF, N bytes over` | CPC 6128: the same. Move functions to a codeset |
| `..., the boot stage and the packed program, ends at $...., past crt_org_code $8000` | CPC 6128: the program does not fit packed, while it is loaded. The same remedies |

**Other limits**

| Message | What to do |
|---|---|
| `Screen '...': the grid of its cell map has N different cells, and the most is 256` | `CELLMAP` on a machine with banks. Repeat more in that screen, or use `SCREEN_STORE BTILE` |
| `the ASM loader does not fit below the main binary` | ZX: too many [SUBs](#single_use_blob-code-that-runs-once). On the ZX 48 the most is 9 |

If you change a `rage1-config.yml`, its messages are in
[Changing the memory layout](#changing-the-memory-layout).

## What is in memory

Memory is a row of bytes, each with a number, its **address**. The processor of these
machines, the Z80, can only name 65,536 addresses (64K), from `0x0000` to `0xFFFF`. The
addresses are written here in hexadecimal, with `0x` or `$` before them.

A 128K machine has twice that memory, but the processor still sees 64K. So the memory is cut
in pieces of 16K, the **banks**, and a part of the 64K works as a **window**: the program
chooses which bank is seen through it. Think of a desk with one drawer open at a time. What
is in the other drawers is not lost, but you cannot read it until you open them.

This has two consequences for you:

- Things that are needed all the time must be in the memory that is always visible. RAGE1
  calls that place **home**.
- Things that are needed now and then can wait in a bank: screens (**datasets**) and code
  that is called rarely (**codesets**). RAGE1 opens and closes the drawers for you.

| `PLATFORM` | Memory | Where the screens are |
|---|---|---|
| `zx48` | 48K, no banks | in the program |
| `zx128` | 128K, with banks | packed in the banks, one dataset unpacked at a time |
| `cpc464` | 64K, no banks | in the program |
| `cpc6128` | 128K, with banks | packed in the banks, one dataset unpacked at a time |

The maps below have the sizes that you get if you change nothing. The exact ones are in
[MEMORY-MAP.md](../design/MEMORY-MAP.md) and [CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md).

### ZX 48

```
0x0000  +--------------------------------------+
        | ROM of the machine                   |
0x4000  +--------------------------------------+
        | the picture                          |   6,912 bytes
0x5B00  +--------------------------------------+
        | used while the game loads            |
0x5F00  +--------------------------------------+
        | YOUR GAME: code, graphics, screens,  |  28,928 bytes with SP1
        | music, rules, variables              |  34,560 bytes with JSP
        +--------------------------------------+
        | interrupts and stack                 |
        +--------------------------------------+
        | tables of the sprite library         |  11,795 bytes SP1, 6,080 JSP
0xFFFF  +--------------------------------------+
```

SP1 and JSP are the two sprite libraries. You choose one with `GFX_BACKEND`, in
[The game configuration](04-GAME-CONFIG.md). The **stack** is a small area where the
processor notes where to return after each function.

### ZX 128

```
0x0000  +--------------------------------------+
        | ROM of the machine                   |
0x4000  +--------------------------------------+
        | the picture                          |   6,912 bytes
0x5B00  +--------------------------------------+
        | dataset buffer: the dataset that is  |   9,472 bytes; with SP1, less what
        | in use, unpacked                     |   the sprites take
0x8000  +--------------------------------------+
        | interrupts and stack                 |     388 bytes
0x8184  +--------------------------------------+
        | THE PROGRAM: code, home graphics,    |  20,585 bytes with SP1
        | rules of the game, variables         |  26,300 bytes with JSP
0xC000  |- - - - - - the window starts - - - - |        banks seen here:
        | the end of the program, and the      |  <---  1, 3, 7: datasets
        | tables of the sprite library         |        6: codeset 0, then datasets
0xFFFF  +--------------------------------------+        4: RAGE1's code and music,
                                                            then datasets
```

The window is over the last 16K. While another bank is in it, the end of the program is
hidden. That is why the build asks for some symbols to be "below `$C000`".

### CPC 464

```
0x0040  +--------------------------------------+
        | stack                                |     192 bytes
0x0100  +--------------------------------------+
        | YOUR GAME: code, graphics, screens,  |  up to 42,492 bytes loaded
        | music, rules, variables              |  (40,806 in CPC_MODE 2)
0xB0B3  +--------------------------------------+  this address depends on CPC_MODE
        | tables of the sprite library         |   3,917 bytes in modes 1 and 1_MONO
0xC000  +--------------------------------------+
        | the picture                          |  16,384 bytes
0xFFFF  +--------------------------------------+
```

Code and data can only be loaded below `0xA6FC`, the `load_limit` of the messages. From
there up to the tables there is only room for variables.

### CPC 6128

```
0x0040  +--------------------------------------+
        | stack                                |     192 bytes
0x0100  +--------------------------------------+
        | dataset buffer                       |  12,211 bytes in modes 1 and 1_MONO
0x30B3  +--------------------------------------+  this address depends on CPC_MODE
        | tables of the sprite library         |   3,917 bytes in modes 1 and 1_MONO
0x4000  +--------------------------------------+        banks seen here:
        | the picture, and also the window     |  <---  5, 6, 7: datasets and codesets
        | of the banks                         |        4: RAGE1's code and music,
        |                                      |           then datasets
0x8000  +--------------------------------------+
        | THE PROGRAM: code, home graphics,    |  32,768 bytes
        | rules of the game, variables         |
0xFFFF  +--------------------------------------+
```

The window hides the memory of the picture from the program, not from the monitor: you see
nothing strange, but the code of a codeset cannot write on the screen.

The dataset buffer changes with `CPC_MODE`, because the tables do: 11,955 bytes in
`1_IMASK`, 14,285 in `0`, 14,029 in `0_IMASK` and 8,038 in `2`.

## Reading `make mem`

Run it after a build that finished well, in the same directory:

```
make build target_game=games/default
make mem
```

It is about the last build. This is `games/default` for the ZX 128:

```
BANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]

  SECTION       START  END     SIZE
  screen        $4000  $5aff   6912
  databuf       $5b00  $7903   7684
  heap          $7904  $7fff   1788
  intstk        $8000  $8183    388
  startup       $8184  $8489    774
  data          $848a  $8dd7   2381
  bss           $8dd7  $9166    911
  code          $9166  $c90c  14246
  sp1data       $d1ed  $ffff  11795

  TOTAL                       46881
  FREE                         2271

BANK 1 [codeset/dataset]

  DATASET              SIZE   CSIZE
  dataset_0            1565     986
  dataset_1             676     443
  dataset_2            1354     811

  Max. allowed dataset size: 7684

  TOTAL                        2240
  FREE                        14144
```

(It goes on with bank 4, RAGE1's own code, and bank 6, the codeset.)

| Row | What it is |
|---|---|
| `databuf` | the buffer where one dataset is unpacked |
| `heap` | memory for the sprites of SP1. JSP has none |
| `intstk` | interrupts and stack |
| `startup`, `code` | the code: RAGE1's, the libraries' and yours |
| `data` | what has a value from the start: home graphics, tables, rules, texts |
| `bss` | variables, which start at zero |
| `sp1data`, `jspdata` | tables of the sprite library |
| `cellmap` | only with `SCREEN_STORE CELLMAP`: the cells of the current screen |
| `sharedcells` | only with `SHARED_BTILE_CELLS`: the shared block |

How to read it:

1. **`FREE` of the first block** is what the program can still grow: 2,271 bytes here. On the
   ZX 48 it is the only `FREE` there is.
2. **`SIZE` of a dataset** is what it takes unpacked. It must not be greater than `Max.
   allowed dataset size`. Here the largest has 1,565 bytes of 7,684, so it can take many
   more screens.
3. **`CSIZE`** is what the dataset takes packed, in the bank. The `FREE` of each bank says
   how much more fits. On the ZX 128 an empty bank is not in the report: count 16,384 bytes
   for it.

On the CPC 464, `PROGRAM (loaded image)` is what is loaded and `FREE` what is left. On the
CPC 6128 there is a block for the program, one for the low memory, with a line `Largest
dataset: N bytes; max. allowed: N bytes`, and one for each bank, also the empty ones. There
the `SIZE` of a dataset is the packed one, with the other at its right.

Other two commands help to find what is big:

| Command | What it gives |
|---|---|
| `./tools/dsinfo.sh` | after a build for the ZX 128, what takes the memory inside each dataset |
| `make mem_obj` | the size of each compiled file |

## Datasets

A **dataset** is a group of screens, with all that they need: their BTILEs, the sprites of
their enemies, and their rules. Datasets are stored packed in the banks. When the hero goes
into a screen, RAGE1 unpacks its dataset in the buffer, if it is not there yet.

You make the groups. `DATASET` is a line of the `SCREEN`, with a number from 0:

```
BEGIN_SCREEN
	NAME	Cave01
	DATASET	0
	...
END_SCREEN
```

| Argument | Needed? | What it is |
|---|---|---|
| `DATASET <n>` in a `SCREEN` | yes on the `zx128` and the `cpc6128` | the number of the dataset. The default, `home`, is only good for the machines without banks |

On the `zx48` and the `cpc464` there are no datasets: all the screens are in the program,
and the numbers are ignored. So you can write them always, and build the same game for all
the machines. To give the numbers in one platform only, use a patch, for example in
`zx128/game_data/patches/map/datasets.gdata`, as `games/tutorial` does:

```
PATCH_SCREEN NAME=Bedroom
	DATASET	0
END_SCREEN
```

If you draw your map with MAPGEN, the number can be in its screens file: see
[Drawing the map with MAPGEN](15-MAPGEN.md).

### What is in home

Some things are needed in any screen, so they are in the program and not in a dataset: the
sprites of the hero and of the bullets, the BTILEs of the items, of the crumbs and of the
lives, and the rules of the game events. You do nothing for that.

You do have to say it for a BTILE that **your own code** draws, as the border of a menu,
because the build cannot see it. Write `DATASET home` in the BTILE:

```
BEGIN_BTILE
	NAME	BorderCorner
	DATASET	home
	...
END_BTILE
```

| `DATASET` in a `BTILE` | What it does |
|---|---|
| no line (the usual) | the BTILE goes in the datasets of the screens that use it |
| `DATASET home` | it goes also in home, so it can be drawn at any time. `home` in lower case |
| `DATASET <n>` | it goes also in dataset `n`: for a function that draws it only in screens of `n` |

See `Borders.gdata` in `games/default/game_data/btiles`. Each BTILE in home takes memory
from the program, which is what runs out first: put there only those that need it.

### How to share out the screens

A dataset has two sizes, and each has its limit:

| Limit | ZX 128 | CPC 6128 |
|---|---|---|
| each dataset, **unpacked**, must fit in the buffer | 9,472 bytes with JSP; less with SP1 (`databuf` in `make mem`) | 8,038 to 14,285 bytes, by `CPC_MODE` |
| all of them, **packed**, must fit in the banks | banks 1, 3, 7 and what is free in 6 and 4: some 69,000 bytes at most | banks 5, 6 and 7, less the codesets, and what is free in 4: some 60,000 bytes at most, without music |

A BTILE is stored once in a dataset, even if 10 of its screens use it. But if two datasets
use it, it is stored in both. From this come all the advice:

- **Put together the screens that use the same BTILEs.** It is what counts most.
- **Repeat BTILEs.** A new screen made with the pieces of the others takes very little.
- **If the game has stages, give each one its own set of graphics**, and draw its screens
  only with that set. One stage, one dataset (or two).
- **Do not make them as big as the buffer.** Leave room for the next enemy or rule. Many
  middle-sized datasets fit in the banks better than a few big ones.
- **Do not make one for each screen either.** What they share is then stored many times, and
  each door unpacks another dataset. Going to a screen of the same dataset unpacks nothing.

The numbers need not follow the order of the map. What the player changed in a screen, as
the items that were taken, is kept in the program, so nothing is lost when a dataset goes.

### Grouping them with a tool

`tools/dsopt.pl` makes the groups for you: it puts together the screens that share the most
BTILEs. It reads the report that MAPGEN writes with `--generate-btile-report <file>`. In
RAGE1's directory:

```
./tools/dsopt.pl -p -n 5 btile-report.txt
```

| Argument | Needed? | What it is |
|---|---|---|
| `-n <screens>` | no | the most screens in each dataset. 5 by default |
| `-p` | no | writes the `PATCH_SCREEN` lines, to save in a `.gdata` file of `patches/`. Without it you get a list to read |
| the files | yes | one or more reports of MAPGEN |

It counts BTILEs, not bytes: build and look at `make mem` after using it.

## Codesets

A **codeset** is a group of your own C or assembler functions that is stored in a bank, and
not in the program. RAGE1 opens the bank, calls the function and closes it again. Use one
when the program is full, for code that does not run all the time: counting the score at the
end, preparing a new game, the logic of a puzzle.

To put a function in codeset 0:

1. Write it in a file in `game_src/codeset_0/`. All the files of that directory go in it.
2. Declare it with `CODESET=0` in the `GAME_CONFIG`.

```
GAME_FUNCTION	TYPE=USER_GAME_INIT NAME=count_game CODESET=0
```

This is `game_src/codeset_0/stats.c` of `games/tutorial`, which counts the games played:

```c
#include "features.h"
#include "rage1/codeset.h"
#include "rage1/game_state.h"

extern struct codeset_assets_s all_codeset_assets;

void count_game( void ) {
    all_codeset_assets.game_state->custom_data[ 0 ]++;
}
```

| `CODESET` | What it means |
|---|---|
| no argument, or `CODESET=home` | the function is in the program |
| `CODESET=<n>` | it is in codeset `n`. `zx128`: only 0. `cpc6128`: 0, 1 or 2 |

`GAME_FUNCTION`, the `CRUMB_TYPE` with an action function, and `BINARY_DATA` take `CODESET`.
Use the numbers in order, from 0, with no gaps: the build stops if there is one. All the types of functions are in
[Your own code](12-GAME-FUNCTIONS.md).

To call one yourself from the program, declare it with `TYPE=CUSTOM`. The build makes a macro
with its name in capitals, and the file that uses it needs this `#include`:

```
GAME_FUNCTION	TYPE=CUSTOM NAME=add_score CODESET=0
```

```c
#include "game_data.h"

void bonus( void ) {
    CALL_CODESET_FUNCTION_ADD_SCORE();
}
```

On the `zx48` and the `cpc464` there are no codesets: the build puts those files in the
program and the same call works. Two files with the same name in `game_src` and in
`game_src/codeset_0` stop that build.

### What a codeset can and cannot do

The functions have no arguments and return nothing (`void f( void )`). Only that of a crumb
gets one, as in the program: see [Items and crumbs](10-ITEMS.md). They work through
`all_codeset_assets`, which RAGE1 fills:

| Field | What it has |
|---|---|
| `game_state` | the state of the game: the current screen, the flags, your `custom_data` |
| `home_assets` | the graphics and tables of home |
| `banked_assets` | those of the dataset that is in the buffer |

To pass values, use `custom_data`: bytes of your own, that you ask for with `CUSTOM_STATE_DATA
SIZE=<bytes>` in the `GAME_CONFIG`. Here the program leaves the points in byte 0, and the
codeset adds them in byte 1:

```c
// game_src/codeset_0/score.c
void add_score( void ) {
    struct game_state_s *gs = all_codeset_assets.game_state;

    gs->custom_data[ 1 ] += gs->custom_data[ 0 ];
}
```

A codeset is a small program apart, so there are things that it **cannot** do:

- Call by name a function or use a variable of the program (yours or RAGE1's). The build
  stops with `undefined symbol: _name`. Only the builds for 128K see it.
- Draw: no functions of the sprite library, nor those that print or draw BTILEs.
- `malloc()`.
- Share the state of a library function with the program. `rand()` in a codeset has its own
  seed.
- Write on the screen, on the CPC 6128: the bank is over it.
- Have a function of `TYPE=USER_CELLS_LOADED`.
- Be larger than 16,384 bytes, code and data.

Menus and intros draw, so they stay in the program. An intro may also be a
[SUB](#single_use_blob-code-that-runs-once). The details are in
[CODESET-DESIGN.md](../design/CODESET-DESIGN.md).

## BINARY_DATA: files inside the game

`BINARY_DATA` puts a file, or a piece of it, in the game, as an array of bytes that your code
can use: a picture, a table, the data of a level. You can write as many lines as you need, in
the `GAME_CONFIG`.

```
BINARY_DATA	FILE=game_data/png/loading_screen.scr SYMBOL=picture COMPRESS=1 CODESET=0
```

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | the file, with its path from the directory of the game: it starts with `game_data/` |
| `SYMBOL` | yes | the name of the array in C |
| `OFFSET` | no | the first byte to take, from 0. Only together with `SIZE` |
| `SIZE` | no | how many bytes to take. Only together with `OFFSET` |
| `COMPRESS` | no | `1` stores the data packed with ZX0, and your code unpacks them. `0`, as they are. Default `0` |
| `CODESET` | no | the codeset where the data go, or `home`, the default |

Notes:

- `OFFSET` and `SIZE` go together. With only one of them the whole file is taken, and nothing
  warns you.
- Write them in decimal: `OFFSET=6144`. A number with `0x` is taken as 0.
- Data in a codeset can only be used by the functions of **that** codeset.
- Data in `home` take memory from the program, and on the ZX 128 must be below `0xC000`.

To take the 32 colours of the first row of a ZX picture, which has them from byte 6,144:

```
BINARY_DATA	FILE=game_data/png/loading_screen.scr OFFSET=6144 SIZE=32 SYMBOL=level_table
```

### Using the data from C

For data in home, include `game_data.h`, which declares the array:

```c
#include "game_data.h"

uint8_t first_value( void ) {
    return level_table[ 0 ];
}
```

In a codeset, declare it yourself. If the data are packed, `dzx0_standard()` unpacks them
where you say. This function, in `game_src/codeset_0/`, shows the picture of the first example
on the ZX, whose screen is at `0x4000`:

```c
#include <stdint.h>
#include <compress/zx0.h>

extern uint8_t picture[];

void show_picture( void ) {
    dzx0_standard( picture, (void *) 0x4000 );
}
```

Declare it with `GAME_FUNCTION TYPE=CUSTOM NAME=show_picture CODESET=0`, and in your menu write
`CALL_CODESET_FUNCTION_SHOW_PICTURE();`, with the `#include` line as in
[the example above](#codesets). The sprite library does not know that the screen changed: clear it
with `gfx_clear_rect()` before you draw with RAGE1 again.

The 6,912 bytes of a ZX picture usually take 2,000 to 5,000 packed. Take care that the place
where you unpack has room for all: nothing checks it. `games/blobs` has a working example.

## SCREEN_STORE: how the screens are stored

You draw a screen with BTILEs. There are two ways to store the result, and you choose one in
the `GAME_CONFIG`:

```
SCREEN_STORE	CELLMAP
```

| Value | What it stores |
|---|---|
| `BTILE` (the default) | each BTILE once in each dataset, and for each screen the list of what is placed and where |
| `CELLMAP` | each different cell once **in the whole game**, and for each screen a packed grid that says which cell is in each place |

A **cell** is a square of 8x8 pixels. A wall made of one brick, repeated, is short to say with
`BTILE`. A screen that is one big drawing is shorter with `CELLMAP`.

Nothing else changes: the same BTILEs, screens and rules, the same picture and the same speed.
You can go from one to the other at any time, and use a different one on each machine, with a
patch such as `cpc6128/game_data/patches/game_config/screen_store.gdata`:

```
PATCH_GAME_CONFIG
	SCREEN_STORE	CELLMAP
END_GAME_CONFIG
```

### Which one to choose

| Your game | Start with |
|---|---|
| fits, and has room | the one it has: there is nothing to win |
| is for the ZX 48 or the CPC 464, with a few screens | `BTILE` |
| has screens made of a few pieces, repeated many times | `BTILE` |
| has most of the scenery animated, or changed by rules | `BTILE` |
| has more than 256 different cells in one screen, on the ZX 128 or the CPC 6128 | `BTILE` |
| has many screens, full of different pieces | `CELLMAP` |
| has screens cut from a drawing, or one big BTILE for each screen | `CELLMAP` |
| is drawn with many BTILEs of 1x1 or 1x3 cells, as those of MAPGEN | `CELLMAP` |
| has datasets that share many BTILEs, and no good way to group the screens | `CELLMAP` |

`CELLMAP` has a fixed cost, so with a few screens it can be worse:

| | It takes from the program | And also |
|---|---|---|
| ZX 48 | some 1,700 bytes | |
| CPC 464 | some 950 bytes | |
| ZX 128, CPC 6128 | some 550 bytes | the cells of the fullest screen, from the dataset buffer |

These are real figures, in bytes:

| Game | What | `BTILE` | `CELLMAP` |
|---|---|---|---|
| a game of 56 full screens, ZX 128 | packed, in the banks (less is better) | 52,166 | 34,054 |
| `games/mapgen`, 7 screens, ZX 128 | packed, in the banks (less is better) | 1,688 | 1,249 |
| `games/mapgen`, 7 screens, ZX 48 | free (more is better) | 6,220 | 7,250 |
| `games/default_jsp`, 3 screens, ZX 48 | free (more is better) | 1,874 | 196 |

### Measuring both

Near the limit, do not guess: build both and compare.

```
make build target_game=games/mygame
make mem > with-btile.txt
```

Add `SCREEN_STORE CELLMAP`, do the same with another file name, and look at:

- on a machine without banks, `FREE`. The larger one wins;
- on a machine with banks, the sum of what is used in them (the `CSIZE` of the datasets, and
  `cells` with `CELLMAP`): the smaller one wins. Then the `FREE` of the program, which is a
  little less with `CELLMAP`, and the largest dataset against the largest allowed.

### Drawing screens that pack well

With both ways:

- **Repeat cells.** One pixel of difference is a new cell, 8 bytes or more.
- **Draw on the grid of 8x8.** The same tree 4 pixels to the right has no cell in common with
  the first one. Turn on the 8x8 grid of your drawing program.
- **Leave empty what is empty.** The empty cell is stored once.

With `BTILE`:

- Use a few pieces, many times. Each placement takes only 6 bytes.
- Avoid BTILEs as big as the screen, and walls made of BTILEs of one cell.
- A mirrored piece is another piece, with its own cells.

With `CELLMAP`:

- How you cut the drawing does not matter. How many different cells the game has, does.
- On the ZX 128 and the CPC 6128 a mirrored or upside down cell costs almost nothing (in
  `CPC_MODE 0`, only upside down).
- Only the `OBSTACLE`s that are always there and do not move go in the grid. `DECORATION`,
  `HARMFUL`, items, crumbs, animated BTILEs and those with `CAN_CHANGE_STATE=1` or used in a
  rule are stored as with `BTILE`. Use them only where they are needed.
- Many small datasets are better than a few big ones.

### Limits of CELLMAP

- 256 different cells in one screen, on the ZX 128 and the CPC 6128.
- `ENABLE_BTILE` and `DISABLE_BTILE` cannot be in the rules of the game events, only in those
  of the screens.
- On the ZX with colour, the attributes of the BTILEs must be written as `INK_x | PAPER_x |
  BRIGHT` or as a number.
- If your C code reads the list of BTILEs of a screen, it finds there only the ones that are
  not in the grid.

[SCREEN-STORE.md](../design/SCREEN-STORE.md) has the pictures, all the figures, and what to
try, in order, when a game does not fit.

## SHARED_BTILE_CELLS: cells that several datasets use

With `SCREEN_STORE BTILE`, a cell that is in five datasets is stored five times. This line
stores the most repeated ones only once, in a block that is always in memory:

```
SHARED_BTILE_CELLS	ENABLED=1 SIZE=2048
```

| Argument | Needed? | What it is |
|---|---|---|
| `ENABLED` | yes | `1` makes the block, `0` does not |
| `SIZE` | no | the most bytes for the block, from 1 to 16384, in decimal or with `0x` or `$`. Default 2048 |

It goes in the `GAME_CONFIG`, and it is for the ZX 128 and the CPC 6128: the others ignore it.
If there are several lines, the last one counts, whole.

You win memory in the banks, and you pay with memory that is always in use:

| | The block is taken from |
|---|---|
| ZX 128 | the program |
| CPC 6128 | the dataset buffer, so the largest dataset has to be smaller |

**Choosing `SIZE`.** Start with 2048 and look for this line in the build:

```
shared BTile cells: $E040-$E10B (204 bytes of 2048)
```

If the block is not full, as here, lower `SIZE` to what it uses: on the ZX 128 the build
keeps the whole `SIZE` free. If it is full, more may help, while there is room. A cell takes
8 bytes on the ZX and in `CPC_MODE` `1_MONO` and `2`, 16 in `1` and `1_IMASK`, and 32 in `0`
and `0_IMASK`.

**Seeing what you win.** Run `make mem` with and without it, and compare what the datasets
take packed in the banks. In a game of 56 screens for the CPC 6128 it went from 48,224 to
42,020 bytes, with a block of 2,047.

**When it does not pay:** the banks have room; there is only one dataset; the datasets have
little in common; the program (ZX 128) or the buffer (CPC 6128) is what is full; or the game
uses `SCREEN_STORE CELLMAP`, which already stores each cell once. More in
[SHARED-BTILE-CELLS.md](../design/SHARED-BTILE-CELLS.md).

## SINGLE_USE_BLOB: code that runs once

Some big areas of memory, as the tables of the sprite library, are empty until the game
starts. A **SUB** (Single Use Blob) is a small program that is loaded there with the game,
runs once before it, and is then overwritten. It is good for an intro, the credits or a short
demo: it takes nothing from the memory of the game.

![The SUB of games/sub_bufs_cpc on the CPC 464](img/16-sub-cpc464.png)

This is the line of `games/sub_bufs_48`, for the ZX 48:

```
SINGLE_USE_BLOB	NAME=sp1buf LOAD_ADDRESS=0xD1ED
```

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | its name: letters, digits and `_`. Each SUB has a different one |
| `LOAD_ADDRESS` | yes | where it is loaded |
| `ORG_ADDRESS` | no | where it must be to run. Default: `LOAD_ADDRESS` |
| `RUN_ADDRESS` | no | where it starts. Default: `ORG_ADDRESS` |
| `COMPRESS` | no | `1` stores it packed with ZX0, and it is unpacked at `ORG_ADDRESS`, that must be another than `LOAD_ADDRESS`. Default `0`. Only for `zx128` and `cpc6128` |

The addresses can be decimal, or hexadecimal with `0x` or `$`.

- Write these lines in the file `game_config/Game.gdata` itself. The build looks for them
  only there: not in other files, and not in a patch.
- The SUBs are all loaded first, and then run in the order of the lines.
- If `ORG_ADDRESS` is not `LOAD_ADDRESS`, and it is not packed, the SUB is swapped with what
  is at `ORG_ADDRESS`, runs, and is swapped back. Nothing is lost.

### Writing one

The SUB is a complete program, that uses nothing of RAGE1 nor of your game. It is in
`game_src/sub_<name>/`, so `game_src/sub_sp1buf/` for the line above, with its own `Makefile`.
Copy the directory of a demo game and change it. It has three files:

- `main.asm`, the start. It must be the first one of the binary:

```asm
	org __ORG

extern _main

	di
	call _main
	ret
```

- `main.c`, your program, with a `void main( void )` that returns when it ends.
- `Makefile`, which must have a target `sub_bin` that makes the file `sub.bin`. `ORG` must
  be the `ORG_ADDRESS` of the line:

```make
ORG = 0xD1ED

sub_bin:
	zcc +zx -zorg=$(ORG) -Ca -D__ORG=$(ORG) -m --c-code-in-asm --no-crt -o sub.bin main.asm main.c
```

On the ZX a SUB runs with the interrupts disabled. It must not enable them: the ROM would
write its variables over what was loaded. Use little stack: there are between 80 and 250
bytes. So no large local arrays: make them `static`.

`make sub_tap` in the directory of the SUB makes a `.tap` with it alone, to try it.

### Where it can go

| Platform | Places | Notes |
|---|---|---|
| `zx48` | the tables of the sprite library: `0xD1ED`-`0xFFFF` with SP1, `0xE840`-`0xFFFF` with JSP | `LOAD_ADDRESS` must be `0xC000` or higher |
| `zx128` | the same, and the dataset buffer, `0x5B00`-`0x7FFF` | the memory of the dataset buffer is a little slower. A tune for the beeper sounds wrong there: load it there and run it higher, with `ORG_ADDRESS` |
| `cpc464` | `0x1400`-`0xA67B` | it runs where it is loaded: no `ORG_ADDRESS`, no `COMPRESS` |
| `cpc6128` | loaded from the end of the file `GAME` up to `0xA6FB`, or in `0xC000`-`0xFFFF`; run at `0x0200` or higher | |

The build checks that the SUBs are not over one another, nor over the program or the loader,
and says which one is.

`games/sub_bufs_128` has the three ways to run one on the ZX 128:

```
SINGLE_USE_BLOB	NAME=dsbuf1 LOAD_ADDRESS=0x5B00
SINGLE_USE_BLOB	NAME=dsbuf2 LOAD_ADDRESS=0x6000 ORG_ADDRESS=0xD200
SINGLE_USE_BLOB	NAME=dsbuf3 LOAD_ADDRESS=0x6500 ORG_ADDRESS=0xD200 COMPRESS=1
```

The first one runs where it is. The second is swapped to `0xD200` to run there. The third is
unpacked at `0xD200`.

### On the CPC

The SUBs of a CPC game are other programs, at other addresses, so they go in the overlay of
the machine: a complete `cpc6128/game_data/game_config/Game.gdata`, and the code in
`cpc6128/game_src/sub_<name>/`. `games/sub_bufs_128` does that:

```
SINGLE_USE_BLOB	NAME=lowmem LOAD_ADDRESS=0x9000 ORG_ADDRESS=0x1400
SINGLE_USE_BLOB	NAME=codebuf LOAD_ADDRESS=0xA000 ORG_ADDRESS=0x8000 COMPRESS=1
SINGLE_USE_BLOB	NAME=window LOAD_ADDRESS=0x6000
```

![The three SUBs of games/sub_bufs_128 on the CPC 6128, one after another](img/16-subs-cpc6128.png)

| | CPC 464 | CPC 6128 |
|---|---|---|
| The firmware (the routines of the machine's ROM) | can be called. Leave the interrupts enabled | is off: write your own routines, and leave the interrupts disabled |
| `COMPRESS=1`, `ORG_ADDRESS` | no | yes |
| With a `LOADING_SCREEN` | no: the build stops | yes |

On the CPC 464 keep the stack and the alternate registers of the Z80 as they were.
`games/sub_bufs_cpc` is the example, in assembler. The rest is in
[SINGLE-USE-BLOBS.md](../design/SINGLE-USE-BLOBS.md).

## Changing the memory layout

On the ZX 128 you can move the border between the dataset buffer and the program. Move it up
if a dataset does not fit in the buffer and the program has room; what one wins, the other
loses. Try the other things of this chapter first.

Write a file `rage1-config.yml` in the directory of the game, beside `game_data/`, with
**only** the values that change:

```yaml
interrupts:
  zx128:
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
```

This gives 12,544 bytes to the datasets (with SP1, also for the sprites) and leaves 17,501
for the program with SP1. The four values go together:

| Value | What it is | Rule |
|---|---|---|
| `iv_table_addr` | the table of interrupts: the end of the buffer | a multiple of 256, not below `0x8000` |
| `isr_vector_byte` | the byte of the next address | the high byte of the table, plus 1 or more |
| `isr_vector_address` | where the interrupt jumps | that byte, twice: `0x8D` gives `0x8D8D` |
| `base_code_address` | where the program starts | `isr_vector_address` plus 3 |

The stack is between the table and `isr_vector_address`: leave 128 bytes or more. If the
values do not match, the build stops and gives the right ones.

The same file can say which banks are for datasets and which for codesets, for example to have
two codesets on the ZX 128. It is for all the platforms of the game. See
[MEMORY-MAP.md](../design/MEMORY-MAP.md) and
[MEMORY-BUILD-TIPS.md](../design/MEMORY-BUILD-TIPS.md).

## Making a game smaller

From the most useful down. Do one thing at a time, and look at `make mem` after it.

1. **Build it for a machine with banks**, `zx128` or `cpc6128`. A game for the ZX 48 has some
   29,000 bytes for all, with SP1; the ZX 128 has more than 60,000 only for packed screens.
2. **Try the other `SCREEN_STORE`.** One line and one build.
3. **Regroup the datasets**, so that each graphic is in as few as possible.
4. **Repeat graphics**, and draw them on the 8x8 grid. Look for pieces that are nearly equal
   and make them one.
5. **On the ZX, use JSP instead of SP1** (`GFX_BACKEND JSP`). Its tables leave some 5,600
   bytes more for the program, though its code is larger. See
   [The game configuration](04-GAME-CONFIG.md).
6. **Use `SHARED_BTILE_CELLS`** if the banks are full and the datasets have much in common.
7. **Move your code to a codeset**, and big `BINARY_DATA` with it, if what is full is the
   program.
8. **Take BTILEs out of `home`**: leave `DATASET home` only in those that your code draws.
9. **Use fewer frames** in the sprites, or the same sprite for several enemies.
10. **Use one colour**, `COLOR MODE=MONO`: the colours of the cells are not stored. See
    [Colour](14-COLOUR.md).
11. **Take out what you do not use.** RAGE1 only compiles the features that the game data use:
    a game with no bullets has no code for bullets.
12. **Shorten the font** with `CUSTOM_CHARSET` and its `RANGE`: only the letters that you
    print.
13. **Pack the music**, or use shorter songs. See [Sound and music](13-SOUND.md).
14. **Put the intro in a [SUB](#single_use_blob-code-that-runs-once)**, and pack your
    `BINARY_DATA` with `COMPRESS=1`.
15. **Build without `RAGE1_DEBUG=1`**: it adds code to the game.

On the CPC, also (see [The Amstrad CPC](17-CPC.md)):

- `CPC_MODE 1_IMASK` or `0_IMASK` take half the bytes for the sprites, and `1_MONO` half the
  bytes for the cells of mode `1`.
- `CPC_FAST_SPRITES 1` takes some 1,600 to 2,300 bytes. Do not use it if you need them.
- `CPC_ROM_FONT 0`, if your game has its own font, gives back 760 to 3,040 bytes, by mode.

If your own C code is what is big, [OPTIMIZATIONS.md](../design/OPTIMIZATIONS.md) says how to
write it so that it compiles to less.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `screen 'X' has no numeric DATASET ('home'): on 128K every SCREEN needs DATASET <n>` | a screen without `DATASET`, on the `zx128`. The `cpc6128` needs it too, but the build does not warn | write `DATASET <n>` in it |
| `has DATASET 'HOME': DATASET must be a number or 'home'` | capitals | `home` in lower case, or a number |
| A BTILE that your code draws comes out as garbage in some screens | it is only in the dataset of its screens | write `DATASET home` in that BTILE, in lower case: `HOME` there gives no error and does nothing |
| `invalid CODESET '1', it must be 'home' or in range 0..0` | the ZX 128 has only codeset 0 | use `CODESET=0` |
| `undefined symbol: _name`, only for the 128K machines | a function of a codeset uses something of the program | pass it in `custom_data`, or leave the function in the program |
| `CODESET: codeset 2 is used but codeset 1 is not...` | the numbers of the codesets have a gap | use them in order, from 0 |
| `symbol '...' linked into a bank: ... must not be used from a CODESET or banked code` | a codeset uses the sprite library | draw from the program |
| `BINARY_DATA` takes the whole file, or the wrong bytes | only one of `OFFSET` and `SIZE`, or a number with `0x` | write both, in decimal |
| `Error: could not read N bytes from ..., offset N` | `OFFSET` plus `SIZE` is past the end of the file | correct them |
| `SCREEN_STORE must be BTILE or CELLMAP` | another word | correct it |
| `SCREEN_STORE CELLMAP: a rule of the game events has ENABLE_BTILE or DISABLE_BTILE` | with `CELLMAP` they are only for the rules of the screens | put the rule in its screens, or use `BTILE` |
| `SHARED_BTILE_CELLS: ... SIZE must be a number of bytes from 1 to 16384` | `SIZE=0`, or `SIZE=2K` | write the bytes; to turn it off, `ENABLED=0` |
| `LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games` | a SUB in the dataset buffer, on the ZX 48 | load it at `0xC000` or higher |
| `LOAD_ADDRESS and ORG_ADDRESS can't be the same if COMPRESS=1` | it cannot be unpacked over itself | give another `ORG_ADDRESS` |
| `SUB 'a' LOAD_ADDRESS overlaps with SUB 'b'` | two SUBs in the same place | move one |
| The SUB is not in the game, and there is no error | its line is in a patch or in another file | write it in `game_config/Game.gdata` |
| The SUB hangs the machine | its `ORG` is not its `ORG_ADDRESS`, it enables the interrupts (ZX), or uses too much stack | see [Writing one](#writing-one) |
| The CPC stops with a red border | the stack is full | use fewer local variables, above all arrays: make them `static` |
| `'memory_map.cpc-banked.shared_btile_cells_size' is not in this file any more` | an old `rage1-config.yml` | take that line out, and write `SHARED_BTILE_CELLS` in the `GAME_CONFIG` |

## See also

- Demo games: `games/default` (datasets, home BTILEs), `games/tutorial` (a patch for the
  datasets, a codeset), `games/blobs` (`BINARY_DATA`), `games/sub_bufs_48`,
  `games/sub_bufs_128` and `games/sub_bufs_cpc` (SUBs).
- Chapters: [BTiles](05-BTILES.md), [Screens](07-SCREENS.md),
  [Your own code](12-GAME-FUNCTIONS.md), [Building, running and debugging](18-BUILDING.md).
- Design documents: [MEMORY-MAP.md](../design/MEMORY-MAP.md),
  [CPC-MEMORY-MAP.md](../design/CPC-MEMORY-MAP.md),
  [SCREEN-STORE.md](../design/SCREEN-STORE.md),
  [SHARED-BTILE-CELLS.md](../design/SHARED-BTILE-CELLS.md),
  [DATASET-TIPS.md](../design/DATASET-TIPS.md), [CODESET-TIPS.md](../design/CODESET-TIPS.md),
  [CODESET-DESIGN.md](../design/CODESET-DESIGN.md),
  [SINGLE-USE-BLOBS.md](../design/SINGLE-USE-BLOBS.md).

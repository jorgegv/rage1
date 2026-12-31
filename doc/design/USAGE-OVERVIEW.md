# How to build a game with RAGE1

If you are making a game, start with the [manual](../manual/README.md): this document has the
details of the build.

## General view

The goal of this engine is to describe your game by creating data files
under `game_data` directory, and some glue or specific code under
`game_src`.

After that you will run the tools: DATAGEN tool to generate he game data,
FLOWGEN tool to compile the game script; and finally compile the whole game.

If you use the standard file and directory structure, the Makefile is
already set to do this, and you can build your full game with just a `make
build` command.

Files under `engine` directory are the engine source files and are not
intended to be modified if you are creating a game (unless you want to
contribute to the engine, of course!)

There is a minimal test game included with the engine, which is intended for
testing all engine features.  I recommend to go through the files under
`game_data` directory and understand the main components.  If in doubt,
check the game source and data, it's pretty well explained (I think :-).

Finally, the engine has the possibility of compiling for 48K or 128K
Spectrum models, with just a configuration setting `zx_target` (see
[DATAGEN.md](DATAGEN.md) and [BANKING-DESIGN.md](BANKING-DESIGN.md) for the
details about how to configure it and the different memory layouts and
possibilities in 48/128 modes.

A game that uses JSP (`GFX_BACKEND JSP`) can also be built for the
Amstrad CPC 464 and CPC 6128: a game made for one declares `PLATFORM
cpc464` or `PLATFORM cpc6128`, a ZX game needs a `cpc464/game_data/` or
`cpc6128/game_data/` overlay. See "Building for the Amstrad CPC" below.

## New game creation

You can create a new fully working game from the template game with a single
command, after cloning the library repository:

```
make new-game target=<path-to-new-game-dir>
```

The `path-to-new-game-dir` must not exist, or it must be empty but for a
`.git` directory (e.g. a new `git init` or a clone of an empty repository).
The template game's `game_data` and `game_src` directories are copied there,
and the game gets:

- its own copy of RAGE1 in its `rage1` directory: a git submodule of the game
  if the game directory is a git repository, or a plain clone of RAGE1
  otherwise (`RAGE1REPO=<url>` selects another repository to clone);

- a `Makefile` with just these two lines:

  ```
  RAGE1DIR ?= rage1
  include $(RAGE1DIR)/Makefile.game
  ```

  The build rules live in RAGE1's `Makefile.game`, so they are versioned with
  the engine. If you want to add new targets or rules, add them to a
  `Makefile.custom` file in your game directory (optional): it is included
  automatically.

When this command is finished, run `make build` in the new game directory to
build it: the game (`game-zx48.tap`; the file's name says the platform, and
`BIN_TARGET` in the game config chooses the kinds of file to make: see
[BIN-TARGETS.md](BIN-TARGETS.md)) and `build.log` are left there. `make run`
runs the game in JNext (`make run-fuse` in FUSE; a CPC game in Caprice32, see
[Running in Caprice32](#running-in-caprice32)), `make debug` starts it in FUSE
with the debugger commands of the game's `debug_script.cfg` (see
[FUSE-DEBUG.md](FUSE-DEBUG.md)), and `make mem` shows its
memory report. The build
itself runs in the game's `rage1` directory, so each game has its own build
directory.

After you have compiled and tested the new game, you can commit it to your
game repo (with its `rage1` submodule) and start customizing it to your
design. Clone your game with `git clone --recursive`, which also brings
RAGE1 and the JSP library it includes (or run `git submodule update --init
--recursive` after a plain clone). If the game directory was not a git
repository when you created it, run `git init` there and then `git submodule
add https://github.com/jorgegv/rage1.git rage1`: git turns the existing
`rage1` clone into the game's submodule.

### Which RAGE1 builds the game

- By default, the game's `rage1` submodule, pinned by the game's own commit.

- Any other RAGE1 checkout, e.g. a live one for engine development: `make
  RAGE1DIR=<path-to-rage1> build`.

- The shared layout where several games use one RAGE1 clone beside them:
  `make RAGE1DIR=../rage1 build` (or `export RAGE1DIR=../rage1`).

Builds never clone, check out or pull RAGE1: they build the RAGE1 that is
there. Whichever RAGE1 it is, it must be a version with this game build
schema: the merge of issue #287 or later. Every release up to and including
RELEASE_0_6_0 is older: its `Makefile.game` is the old file that was copied
into each game. With the two-line `Makefile` it stops ("No rule to make
target 'Makefile.custom'") or, if the game has a `Makefile.custom`, ignores
`rage1` and checks out, clones or builds in `../rage1` instead (see the
migration note below).

Paths with spaces in the game or RAGE1 directory are not supported.

### z88dk version

Each RAGE1 version lists the z88dk versions it is built and tested with in
`etc/z88dk-version`, as the z88dk commit that `zcc` prints in its banner: the
middle field of `v26997-37960a1a59-20261210`, `37960a1a59` (z88dk 2.5). The
first field, the build number, does not identify the version (#271). `make
build` in a game prints a warning if the installed z88dk is not one of them
(a commit matches if one of the two is a prefix of the other), or if its
commit cannot be read; the build goes on anyway.

## Building an already created game with an updated library version

Move the game's `rage1` submodule to the RAGE1 version you want, and commit
that in your game:

```
git -C rage1 fetch
git -C rage1 checkout <tag-or-commit>
git -C rage1 submodule update --init --recursive
git add rage1
git commit -m "Build with RAGE1 <tag-or-commit>"
```

Then `make build` in the game directory, just as when building the game for
the first time. Your game will be compiled with the new version of the
library!

The `<tag-or-commit>` must have this game build schema (the merge of #287 or
later): checking out RELEASE_0_6_0 or an older tag breaks the build with the
two-line `Makefile`.

**The names of the files changed after RAGE1 0.7.5** (#532): a build made `game.tap`
on the Spectrum and `game.dsk`, `game.cdt` and `game.cpc` on the CPC, and now it makes
`game-<platform>.tap` and so on ([BIN-TARGETS.md](BIN-TARGETS.md)). If your game has
scripts, a `Makefile.custom` or a `.gitignore` with the old names, change them, and
remove the old files from the game directory: builds do not write them any more. A
`cpc464` build makes only the tape and a `cpc6128` one only the disc: a game that
wants both says so with `BIN_TARGET dsk,cdt`.

You can also build any game from inside RAGE1 with `make build
target_game=<game_directory>`; that is how RAGE1's own test games are built.

Add `RAGE1_OUT_DIR=<dir>` to build in `<dir>` instead of inside RAGE1, e.g.
`make build target_game=<game_directory> RAGE1_OUT_DIR=/tmp/mygame-build`:
RAGE1's sources are copied there on every call and every output
(`game-zx48.tap`, `main.map`, `build/`...) is written there, so several builds
can run at the same time in one RAGE1 tree. `make build RAGE1_OUT_DIR=<dir>`
in a game directory does the same (`<dir>` relative to the game) and copies
the game's files from there. `<dir>` must be a new or empty directory, or one an
earlier `RAGE1_OUT_DIR` build made (it leaves a `.rage1-out-dir` file
there): a build starts by deleting build products such as `*.tap` and
`*.log` at the top of `<dir>`, so any other directory is refused.

### Changing the engine configuration for one game

`etc/rage1-config.yml` in RAGE1 has the engine configuration: the 128K
interrupt map, the CPC memory maps, the banks for datasets and codesets... A
game that needs other values does not edit it: it has its own
`rage1-config.yml`, in the game directory (beside `game_data/`), with only
the keys it changes. This one moves the 128K interrupt map up, for larger
datasets (see [MEMORY-MAP.md](MEMORY-MAP.md)):

```
interrupts:
  zx128:
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
```

- `make config`, the first step of a build, merges it over the engine's file
  into `build/generated/rage1-config.yml`, which the rest of the build and
  `make mem` read. Without the file, the engine's is used as it is.

- Sections merge key by key; a value or a list replaces the engine's.

- The build stops at a key the engine's file does not have, a section, list
  or value where the engine has another kind, an empty value, something that
  is not a number (`0x8C00` or `35840`) where the engine has one, and
  `banked_functions`, which describes the engine's own code.

- It also stops if the four values of the 128K interrupt map do not fit
  together, saying which one is wrong and what it must be (the rules are in
  [MEMORY-MAP.md](MEMORY-MAP.md)). The other values are not checked against
  each other here: see the comments in `etc/rage1-config.yml`.

- One file serves all the platforms of a game: the keys are per platform
  (`zx128`, `cpc-flat` for the CPC 464, `cpc-banked` for the CPC 6128), so
  there is no overlay for it.

### Migrating a game created with an older RAGE1

Games created before this schema have a copy of an old `Makefile.game` as
their `Makefile`, and use a shared `../rage1` clone. The two-line `Makefile`
only works with a RAGE1 version that has this schema (the merge of #287 or
later), so migrate a game only when it moves to such a version. A game that
must stay on an older RAGE1 version (RELEASE_0_6_0 or older) keeps its old
`Makefile` and its `../rage1` layout. To migrate one:

1. Replace the game's `Makefile` with the two lines above (`RAGE1DIR ?=
   rage1` and `include $(RAGE1DIR)/Makefile.game`). Keep your
   `Makefile.custom`, if you have one. The old `RAGE1_TAG` setting and the
   `rage1-clone`, `rage1-checkout` and `rage1-update` targets are gone: the
   submodule's commit is the pin.

2. Add RAGE1 as a submodule of the game, and check out a version with this
   schema (the merge of #287 or later; not RELEASE_0_6_0 or an older tag):

   ```
   git submodule add https://github.com/jorgegv/rage1.git rage1
   git -C rage1 checkout <tag-or-commit>
   git -C rage1 submodule update --init --recursive
   git add rage1
   ```

3. If the game has a full copy of `rage1-config.yml`, which its old
   `Makefile` copied over RAGE1's, leave in it only the keys that the game
   changes (see above): a full copy stops the build.

Or keep using the shared `../rage1` clone with `make RAGE1DIR=../rage1
build`, after step 1: that clone must also be at a version with this schema
(the merge of #287 or later).

## Game Entities

* GAME_CONFIG: general game configuration: number of lives, sound effects
  assigment, etc.

* BTILES: short for Big Tiles, they are graphic entities for static things
  (things that do not move): decorations, obstacles, inventory items, etc. 
  They are just a convenient way of associating several standard
  SP1 tiles (which are 8x8 pixel UDGs). You use BTILES for defining the
  screens in the game map, for example.

* SPRITES: sprites are graphic entities for enemies, hero, bullets, and in
  general, moving things.  The sprites just define the graphic part: size,
  pixel data, masks, animation frames, etc.  Assignment to the higher level
  objects is done elsewhere.  I.e.  you just define the look and feel here,
  not the behaviour.

* HERO: game hero configuration is done in this object.  Just one Hero
  object per game as of now, but multiplayer is on the works :-)

* HOTZONES: they are screen zones that make something happen when the hero
  touches them (e.g.  finish the game, or jump to another screen).  Mainly
  used for implementing the navigation between screens in the game map; you
  can define the destination screen and coordinates.

* MAP: the map is the set of game screens.  You define a screen as a
  composition of btiles, items, enemies, hotzones, etc.  The hotzones are
  specially important, since they define the way of exiting one screen and
  entering another one.  The map is NOT a rectangular array or screens, but
  it can be whatever shape you want.  You just need to correctly arrange the
  hotzones for going from one screen to the next.

  Since the screens are freely interconnected by hotzones, there is no "map"
  data structure as such,  just a bunch of interconnected screens.  You are
  responsible for checking that all the map is correctly connected.  The
  tools make some limited checks on the Hotzones (e.g.  that the destination
  of a hotzone is not another hotzone on the destination screen, which would
  make double switches, loops, etc.)

## Game Data (.gdata) files

Game Data to be processed by DATAGEN and FLOWGEN lives under `game_data`
directory.  Files here must have the `.gdata` extension to be processed by
the tools.

The entities mentioned above can be configured with GDATA files under
`game_data` directory.  They are spread over several directories for
tidyness.

The detailed reference for the syntax of GDATA files can be found in the
DATAGEN.md document.

## General game flow

You can easily follow the game menu and play loop logic starting in
`engine/src/main.c`.  The function names are pretty self-explanatory and the
code is well commented.

## Custom source code

Custom code can be defined in .c and .asm files under directory `game_src`. 
The Makefile is prepared to compile anything in that directory and add it to
your main program.  This can be used to include the Game Functions in
GAME_CONFIG structure, for example.

## Controlling memory use

When you are about to exhaust the available resources (memory, stack, heap,
BSS...), problems frequently show up as sudden crashes or hangs in your
program.

It's very useful to be aware of the memory layout of your program, and also
the occupation level of each of the memory areas.  The .MAP file which is
generated during compilation has all the needed information about this, but
it's some of a massive data dump.

The tool `memmap.pl` in the `tools` directory chews up all this data and
outputs a simple report about the different sections of code and data, their
bases and sizes.

This report, together with the [MEMORY-MAP.md](MEMORY-MAP.md) document can
guide you when debugging memory problems.

If you are using the stock RAGE1 Makefile for your game, you can just run
`make mem` to get the report.

## Building for the Amstrad CPC

RAGE1 also builds games for the Amstrad CPC 464 (64K, `PLATFORM cpc464`)
and the CPC 6128 (128K, `PLATFORM cpc6128`). The engine, the `.gdata`
files and most of the game code are shared with the ZX Spectrum; what
differs goes in a per-platform overlay. On the CPC, sprites and tiles
are drawn by the JSP library in video mode 1 (320x200), in two colours
(`CPC_MODE 1_MONO`) or four (`CPC_MODE 1`, the default), in mode 2
(640x200, two colours, `CPC_MODE 2`) or in mode 0 (160x200, 16 colours,
`CPC_MODE 0`). The CPC 464
build has no banking, as a ZX 48K. The CPC 6128 build banks as a ZX 128
does: the datasets, the codesets, the engine's banked code and the music
are in the banks 4-7, paged in at `0x4000` (memory map S, see
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md)).

### Choosing the platform

- A game made for the CPC declares `PLATFORM cpc464` or `PLATFORM cpc6128`
  in its `game_data/game_config/` files, and `make build target_game=<game
  dir>` builds it for that CPC (`games/minimal_jsp_cpc_mode1` and
  `games/cpc-banked-test` are examples).
- A ZX game builds for the CPC too when it has a `cpc464/game_data/` or
  `cpc6128/game_data/` overlay (see "Per-platform overlays" below): `make
  build target_game=<game dir> PLATFORM=cpc464` or `PLATFORM=cpc6128`
  (`games/minimal_jsp` and `games/default_jsp` are examples). Without the
  overlay `make build` stops with an error. `make build-cpc464
  target_game=<game dir>` and `make build-cpc6128 target_game=<game dir>`
  build for that CPC without that check.
- `make all-test-builds-cpc` builds every test game in `games/` whose first
  `PLATFORM` line is a CPC one, each in its own copy of the tree under
  `build/_tests/<game>/`, 4 at a time (`MAX_PARALLEL_JOBS`).
  It also builds every ZX test game that has a `cpc464/game_data/`
  overlay, for the CPC 464, as `<game>-cpc464`, and every one that has a
  `cpc6128/game_data/` overlay, for the CPC 6128, as `<game>-cpc6128` (one
  game alone: `make build-<game>-cpc464`, `make build-<game>-cpc6128`).
- The test games that build for the CPC 464: `minimal_jsp` and
  `default_jsp` (through their overlays), `minimal_jsp_cpc_mode1` (4
  colours), `minimal_jsp_cpc_mode2` (mode 2, 80x25 cells, 2 colours, #430),
  `minimal_jsp_cpc_mode0` (mode 0, 20x25 cells, 16 colours, its own map, #431),
  `minimal_jsp_cpc_mode0_imask` (the same in `CPC_MODE 0_IMASK`, #432),
  `minimal_audio_cpc` (Arkos 2 music) and `minimal_vortex2_cpc`
  (Vortex2 music); `00cpc-compile-test` only
  compiles the engine for the CPC, it does not link. `default_jsp` on the CPC
  is its 48K-style variant (decision D14): no banking, all its screens in
  one resident dataset, its codeset functions and its music in the main
  program, nothing trimmed; in 4 colours, `CPC_MODE 1_IMASK` (#399). `minimal` and `mapgen` also
  build for the CPC 464 through their `cpc464/` overlays; `sub_bufs_cpc`
  is the game of `sub_bufs_48` with a CPC SUB of its own (#427).
- The test games that build for the CPC 6128: `cpc-banked-test` (in
  `CPC_MODE 1_MONO`: two banked datasets, a codeset in each of the banks 5,
  6 and 7, an Arkos 2 song), and through their `cpc6128/` overlays
  `default_jsp` (the full 128K game, decision D14, in `CPC_MODE 1_IMASK`),
  `blobs`, `crumbs`, `damage_mode`, `default`, `get_weapon`, `monochrome`,
  `vortex2` (Vortex2 music), `sub_bufs_128`, `sub_bufs_cpc` (SUBs at
  the edges, #427), `colour_themes` (colours chosen in the menu,
  [COLOUR-THEMES.md](COLOUR-THEMES.md)), `minimal_jsp` and `minimal_jsp_cpc_mode1` (#434), `minimal_jsp_cpc_mode2` (#430), `minimal_jsp_cpc_mode0` (#431) and `minimal_jsp_cpc_mode0_imask` (#432); `00cpc-banked-compile-test` only compiles the engine for the CPC 6128, it does not link.
- A game outside RAGE1 (with the two-line `Makefile` of `make new-game`):
  its `make build` copies the files of its `BIN_TARGET`
  back to the game directory (#390, #532).

### Toolchain

- z88dk, as `zcc +cpc -compiler=sdcc`, with z88dk's classic C library: the
  new library (`-clib=sdcc_iy`) of the ZX builds has no CPC target. The
  z88dk versions RAGE1 is tested with are in `etc/z88dk-version`: z88dk 2.5
  (commit `37960a1a59`, #271).
- `2cdt` (from [cpcitor/2cdt](https://github.com/cpcitor/2cdt)), for the
  `.cdt` tape image: a CPC build fails without it (#443).
- Caprice32 to run the game. Tier C of the tests (`make test-cpc`) also
  needs Xvfb and xdotool.

### What the build makes

In the RAGE1 directory (or in `RAGE1_OUT_DIR`), the files of the game's
`BIN_TARGET` ([BIN-TARGETS.md](BIN-TARGETS.md)); without it, the tape on the
CPC 464 and the disc on the CPC 6128:

- `game-<platform>.dsk` (`BIN_TARGET dsk`): a bootable disc image, with the program as the file `GAME.`
  (empty extension). On the CPC 6128 `GAME` is a boot stage with the program
  inside, ZX0-packed, and the disc also holds one bank file, `GAME.B<n>`,
  for each bank the game uses: at boot `GAME` loads them into their banks,
  switches the firmware off and unpacks the program to `0x8000`. Its sectors
  are in the order of the CPC's own discs, which load faster
  ([CPC-LOADERS.md](CPC-LOADERS.md)).
- `game.cpc`: an intermediate file, not copied to the game directory: the program as an AMSDOS file (a 128-byte AMSDOS header and
  the binary). On the CPC 6128 it is `GAME` alone, without the bank files.
- `game-<platform>.cdt` (`BIN_TARGET cdt`): a tape image. On a CPC 464
  without a disc drive, `RUN"` (then PLAY on the tape and a key) loads and
  runs the game; on a CPC 664 or 6128, type `|TAPE` first (#380). On the
  CPC 6128 it holds `GAME`, built to read the rest from the tape, then the
  bank files and the SUB files. On the CPC 464 a game with SUBs gets the
  files of its disc (below) in the order they load, `GAME`, the SUBs, then
  `MAIN`, with a `GAME` that loads them with no cassette messages (#435).
- `main.bin` and `main.map`: the binary and its link map.
- A game with a loading screen (#381) gets other files, on the disc and
  on the tape: `GAME` is the loading screen stage, loaded at `0x0040`,
  which sets the screen's mode (1, or its `CPC_MODE`, #442) and inks,
  loads `SCREEN` into the screen and then `MAIN`, and runs it. On the CPC
  464 `MAIN` is the program; on the CPC 6128 it is the boot stage, which
  keeps the screen, and its mode, while it loads the bank and SUB files. With `WAIT_ANY_KEY` (#436) the last of them to
  run before the program, the loading screen stage on the CPC 464 and the
  boot stage on the CPC 6128, waits for a key. `game.cpc` is unchanged.
- A game with SUBs gets another disc: `GAME` is a BASIC loader
  (`MEMORY`, `LOAD"SUB<n>.BIN",&<addr>` and `CALL` for each SUB, then
  `RUN"MAIN.`), then `MAIN`, the program, then the SUBs, `SUB<n>.BIN`. So
  `RUN"GAME.` boots every CPC game. Its `.cpc` holds the program only.

`make mem` shows the memory used on the CPC 464 and on the CPC 6128 (there
also each bank 4-7), and every build ends with a check of the link map
against the memory map: both are explained in
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md).

### Running in Caprice32

After a CPC build, `make run` starts Caprice32 on the disc or the tape of the
build (the first one of `BIN_TARGET`), as a CPC 464
or a CPC 6128 as the build was, and types `RUN"GAME.`. A tape takes minutes to load, as
on a real machine: F9 in Caprice32 switches its speed limit off and on. It runs
`$(CAP32DIR)/cap32` with `$(CAP32DIR)/cap32.cfg`; `CAP32DIR` defaults to
`~/src/cpc/caprice32`, and `CAP32=<path>` names another binary. By hand,
the command for the disc is:

```
<cap32 dir>/cap32 -c <cap32 dir>/cap32.cfg \
    -O system.model=0 -O system.ram_size=64 -O rom.slot07=amsdos.rom \
    -O system.limit_speed=1 -a 'run"GAME.' game-cpc464.dsk
```

- `system.model=0` and `system.ram_size=64`: a CPC 464 with 64K
  (`system.model=2` with `system.ram_size=128` is a 6128; the same
  disc boots there too). A `cpc6128` game needs the 6128.
- `rom.slot07=amsdos.rom`: AMSDOS, the disc ROM (a 464 has no disc drive
  of its own).
- `system.limit_speed=1`: real speed.
- `-a 'run"GAME.'`: Caprice32 types `run"GAME.` and Return after the
  machine boots (it adds the Return itself). Without it, type `RUN"GAME.`
  at the CPC's prompt.
- For a tape, `-O rom.slot07=DEFAULT -a 'run"' -a CAP32_TAPEPLAY` instead (a CPC 464
  without a disc drive); on a 6128, `-a '|tape'` before the other two.

### CPC video modes

`CPC_MODE` (in the game config, usually in the CPC overlay) chooses the
video mode, and with it how the BTiles, sprites and font are stored. The
six values side by side (#434); each is described in
[DATAGEN.md](DATAGEN.md), `CPC_MODE`, and the memory maps in
[CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md).

| `CPC_MODE` | Screen | Cells | Colours | Art (BTiles, sprites) | Bytes a cell (BTiles, font) | Sprites | `CPC_PALETTE` | `CPC_SCREEN_POSITION` |
|---|---|---|---|---|---|---|---|---|
| `1_MONO` | mode 1, 320x200, 2 bpp | 40x25 | 2: pen 0 the paper, pen 1 the ink of `DEFAULT_BG_ATTR`; 4 with a `CPC_PALETTE`: BTiles and text in pen 1, each sprite in pen 1, 2 or 3 by its `COLOR` (#514) | the ZX 1 bpp cells as they are | 8 | the ZX format: graphic and mask | 4 colours, or none | `TOP` 0-1, `LEFT` 0-8 |
| `1` (default) | mode 1, 320x200, 2 bpp | 40x25 | 4 | the ZX cells, each pixel in the pen of its ZX colour, or `CPC_PNG_DATA` (up to 4 colours a cell) | 16 | graphic and mask | 4 colours (or datagen's) | `TOP` 0-1, `LEFT` 0-8 |
| `1_IMASK` | mode 1, 320x200, 2 bpp | 40x25 | 4 | as `1` | 16 | graphic only, pen 0 transparent: half the bytes of `1` | 4 colours (or datagen's) | `TOP` 0-1, `LEFT` 0-8 |
| `2` | mode 2, 640x200, 1 bpp | 80x25 | 2, as `1_MONO` | the ZX 1 bpp cells as they are, drawn half as wide | 8 | the ZX format: graphic and mask | an error | `TOP` 0-1, `LEFT` 0-48 |
| `0` | mode 0, 160x200, 4 bpp | 20x25 | 16 | `CPC_PNG_DATA` only, in every BTile and sprite; its own map, at most 20 columns wide | 32 | graphic and mask | 16 colours (or datagen's) | `TOP` 0-1, `LEFT` 0 |
| `0_IMASK` | mode 0, 160x200, 4 bpp | 20x25 | 16 | as `0` | 32 | graphic only, pen 0 transparent: half the bytes of `0` | 16 colours (or datagen's) | `TOP` 0-1, `LEFT` 0 |

JSP's tables depend on the mode (`JSP_CPC_DATA_START` in
`external/jsp/include/jsp_config.h`), and so does the memory left to the
game. On the CPC 464 they end at `0xBFFF`; the program, from `0x0100`,
loads up to `load_limit` (`0xA6FC`, AMSDOS cannot load above it), and its
bss, which is not loaded (#457), can go on up to JSP's tables; in mode 2
the program, bss included, can grow up to JSP's tables. The stack is below
the program, at `0x0040-0x00FF`, in every mode (#456, #459). On the CPC 6128 (memory map S) they end at `0x3FFF`
below the bank window, and the dataset buffer, from `0x0100`, can grow up
to them; the program is at `0x8000-0xFFFF` in every mode.

| `CPC_MODE` | CPC 464: JSP's tables | CPC 464: the loaded image ends by | CPC 464: the bss ends by | CPC 6128: JSP's tables | CPC 6128: largest dataset |
|---|---|---|---|---|---|
| `1_MONO`, `1` | `0xB0B3-0xBFFF` (3,917 bytes) | `0xA6FB` | `0xB0B2` | `0x30B3-0x3FFF` | 12,211 bytes |
| `1_IMASK` | `0xAFB3-0xBFFF` (4,173 bytes) | `0xA6FB` | `0xAFB2` | `0x2FB3-0x3FFF` | 11,955 bytes |
| `2` | `0xA066-0xBFFF` (8,090 bytes) | `0xA065` | `0xA065` | `0x2066-0x3FFF` | 8,038 bytes |
| `0` | `0xB8CD-0xBFFF` (1,843 bytes) | `0xA6FB` | `0xB8CC` | `0x38CD-0x3FFF` | 14,285 bytes |
| `0_IMASK` | `0xB7CD-0xBFFF` (2,099 bytes) | `0xA6FB` | `0xB7CC` | `0x37CD-0x3FFF` | 14,029 bytes |

Each mode has a demo game in `games/`, built for both CPCs, and tier C
cases (`tests/cpc/`, run by `make test-cpc`) with reference screenshots
(`doc/testing/CPC-MODES-CHECKPOINT.md` lists the commands to build and
run each one). Their memory in bytes, from `make mem` (z88dk 2.5 and JSP
v0.4.5, #271; CPC 464: the code from `0x0100`, #456, the bss not loaded,
#457, and the stack below the program, #459): on the CPC 464 the loaded image (code
and data, not the bss) and the room the program can still grow into;
on the CPC 6128 the program at `0x8000` and the room left up to `0xFFFF`,
then the free low RAM between the dataset buffer and JSP's tables:

| `CPC_MODE` | Demo game | CPC 464: program / free | CPC 6128: program / free, low RAM free | Tier C cases |
|---|---|---|---|---|
| `1_MONO` | `minimal_jsp` (its `cpc464/` and `cpc6128/` overlays) | 20,912 / 21,580 | 17,490 / 15,278; 12,143 | `C-minimal_jsp-cpc464-boot`, `-walk`, `-f1` (map F1), `-boottape` (tape); `C-minimal_jsp-cpc6128-boot`, `-walk` |
| `1` | `minimal_jsp_cpc_mode1` | 20,996 / 21,215 | 18,326 / 14,442; 12,105 | `C-minimal_jsp_cpc_mode1-cpc464-boot`, `-walk`; `C-minimal_jsp_cpc_mode1-cpc6128-boot`, `-walk` |
| `1_IMASK` | `default_jsp` (its `cpc464/` and `cpc6128/` overlays) | 38,018 / 3,132 | 25,323 / 7,445; 10,013 | `C-default_jsp-cpc464-menu`, `-intro`, `-start`, `-stairs`; `C-default_jsp-cpc6128-menu`, `-intro`, `-start`, `-stairs` |
| `2` | `minimal_jsp_cpc_mode2` | 19,396 / 19,284 | 16,063 / 16,705; 7,934 | `C-minimal_jsp_cpc_mode2-cpc464-boot`, `-walk`; `C-minimal_jsp_cpc_mode2-cpc6128-boot`, `-walk` |
| `0` | `minimal_jsp_cpc_mode0` | 22,375 / 20,117 | 20,902 / 11,866; 13,979 | `C-minimal_jsp_cpc_mode0-cpc464-boot`, `-walk`; `C-minimal_jsp_cpc_mode0-cpc6128-boot`, `-walk` |
| `0_IMASK` | `minimal_jsp_cpc_mode0_imask` | 20,761 / 21,731 | 19,283 / 13,485; 13,718 | `C-minimal_jsp_cpc_mode0_imask-cpc464-boot`, `-walk`; `C-minimal_jsp_cpc_mode0_imask-cpc6128-boot`, `-walk` |

### Game settings for the CPC

The settings are described in [DATAGEN.md](DATAGEN.md); these are the ones
that are CPC-only or work differently on the CPC:

- `PLATFORM`: `cpc464` or `cpc6128`. A game built for the CPC must use
  `PLATFORM`, not `ZX_TARGET`.
- `GFX_BACKEND` (or its old name, `SPRITE_ENGINE`): must be `JSP`, the
  default on the CPC. SP1 is ZX only: datagen stops a CPC game that says
  `SP1`. A ZX game that says `SP1` gives `GFX_BACKEND JSP` in a
  `PATCH_GAME_CONFIG` of the CPC overlay,
  as in `games/minimal/cpc464/`: the Makefiles read it from
  `game_data/game_config/` and `game_data/patches/game_config/`, and the
  last one they find wins, as in datagen.
- `CPC_MODE` (all six side by side: "CPC video modes" above): `1` (default), `1_MONO`, `1_IMASK` (`1` with sprites that
  keep only their graphic bytes: half the sprite data), `2` (mode 2,
  80x25 cells in two colours, the ZX art as it is but half as wide), `0`
  (mode 0, 20x25 cells in 16 colours, CPC art only) or `0_IMASK` (`0`
  with sprites that keep only their graphic bytes); see
  [DATAGEN.md](DATAGEN.md).
- `DEFAULT_BG_ATTR`: in `1_MONO` and `2` its paper and ink are the two colours of
  the whole screen (in `1_MONO` a `CPC_PALETTE` replaces them); in `1`, `0` and their `_IMASK`, the colours of text and, without
  `CPC_PALETTE`, of pens 0 and 1.
- `CPC_PALETTE`, `CPC_COLOR_MAP`: the four pens (16 in `CPC_MODE 0`
  and `0_IMASK`) and the CPC colour of each ZX colour, `CPC_MODE 1`, `0`
  and their `_IMASK`, and `1_MONO`, where a `CPC_PALETTE` colours the
  sprites (#514; test game `games/palette_mono_cpc`).
- `CPC_FAST_SPRITES 1`: in `1_MONO`, a moving sprite is drawn in about a third
  less time, two that touch each other in about a fifth less, for 1.6 to 2.3 KB
  of program; only in the frames where no tile or text changes anywhere on the
  screen (#521).
- `CPC_SPRITE_SECOND_PEN 1`: in `1_MONO` with a `CPC_PALETTE`, the sprites have
  three colours: black, the pen of each one and a second pen, the same for all.
- `CPC_SET_INK PEN=<pen> FW=<colour>`: a flow action that changes the colour
  of a pen, or of the border, while the game runs; when the game ends the
  engine sets the game's own colours back, before the game over or game
  end screen; the pen must be one of the `CPC_MODE`'s; it does nothing on
  ZX (see
  [DATAGEN.md](DATAGEN.md), FLOWGEN; test game `games/palette_cpc`).
- `CPC_SCREEN_POSITION`: where the 32x24 ZX screen sits on the 40x25 CPC
  screen (80x25 in `CPC_MODE 2`); every `*_AREA` must fit from there. Mode
  0's screen is 20x25 cells, narrower than a ZX one: there the game is as
  wide as the screen (`LEFT` 0), and a ZX map does not fit, so a game
  shared with the ZX gives its CPC map, areas and positions in its
  `cpc464/` (or `cpc6128/`) overlay: its own `map/` files, which replace
  the shared ones, and its `GAME_CONFIG`.
- `CPC_PNG_DATA` in BTiles and sprites: art in up to 4 colours per cell,
  in `CPC_MODE 1` and `1_IMASK`; in `CPC_MODE 0` and `0_IMASK`, 16
  colours, and every BTile and sprite must have it. `1_MONO` and `2`
  ignore it.
- `CUSTOM_CHARSET`: works as on ZX (`CPC_MODE 1` expands each glyph to 16
  bytes, `CPC_MODE 0` to 32). Without it the text uses the CPC's own font, copied from its ROM
  at boot.
- `CPC_ROM_FONT 0`: leaves that font out, to save its memory (#518).
- `SOUND`, `CPC_SOUND_MAP`: the CPC has no beeper. Each `SOUND` event plays a
  built-in AY effect on channel C instead, chosen by `CPC_SOUND_MAP` or, without
  an entry there, by the kind of beeper effect the event names, so a ZX
  game has sensible sounds on the CPC with no change. The effect does not
  stop the game while it plays, as the beeper does. On `cpc6128` the
  effects and their player are in bank 4, with the music (#429).
- `TRACKER`, `TRACKER_SONG`, `TRACKER_FXTABLE`: Arkos 2 and Vortex2 music
  and Arkos 2 effects (`FX_CHANNEL`) play on the CPC's AY: on the CPC 464
  the players and songs are resident, as on a 48K ZX; on the CPC 6128 they
  are in bank 4, as on a ZX 128. The Arkos 2 player uses note periods for the CPC's 1 MHz AY
  clock, so its songs sound at the ZX pitch (slides and vibrato come out
  about 1.77 times wider); `tools/ay-music-check.sh <song.asm>` compares a
  song's AY register writes on the CPC with the ZX ones. The Vortex2 player
  scales every period it writes (tones with their slides and vibrato, noise
  and hardware envelopes) for the 1 MHz clock, so Vortex2 songs also sound at
  the ZX pitch (#385, #513).
- `DATASET`, `CODESET`: the CPC 464 has no banking, so it works as a ZX
  48K: all screens are in one resident dataset, and whatever is given a
  `CODESET` (`GAME_FUNCTION`, `CRUMB_TYPE`, `BINARY_DATA`) goes in the main
  program. The CPC 6128 works as a ZX 128: the datasets are in the banks
  (5, 6, 7, then 4), and there are up to three codesets, `CODESET` 0 to 2,
  in the banks 5, 6 and 7. A codeset must not draw: its bank is paged in
  over the screen (see "CODESETs on the CPC 6128" in
  [CODESET-DESIGN.md](CODESET-DESIGN.md)). If the datasets do not fit in
  the banks, the BTile cells that several of them use can be stored only once,
  with the line `SHARED_BTILE_CELLS ENABLED=1 SIZE=2048`, also on the ZX 128
  ([SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md), #516).
- If the screens do not fit, in the banks or in the program, they can be stored in
  another way with one line, `SCREEN_STORE CELLMAP`, on every platform (#530):
  [SCREEN-STORE.md](SCREEN-STORE.md) says when it is better and when not.
- `LOADING_SCREEN` (#381): on the CPC a `PNG` of 320x200 pixels with at
  most 4 CPC colours (mode 1), shown while the rest loads, from disc and
  from tape. `CPC_MODE=0` or `CPC_MODE=2` (#442) shows it in that mode
  instead, whatever the game's mode: a `PNG` of 160x200 pixels with at
  most 16 colours, or of 640x200 with 2. `WAIT_ANY_KEY` (#436) waits for
  a key once everything is loaded, with the screen still shown. `SCR` (a ZX screen) is ignored with
  a warning, so a game's ZX loading screen needs a CPC one in its CPC
  overlay (the overlays of the ZX test games leave it out). Not on a CPC
  464 game with SUBs yet. The test games are `games/loadscreen_cpc`,
  with `WAIT_ANY_KEY` `games/loadscreen_wait_cpc`, and with a mode 0 and a
  mode 2 loading screen `games/loadscreen_mode0_cpc` and
  `games/loadscreen_mode2_cpc`, for both machines.
- `SINGLE_USE_BLOB`: SUBs run from the BASIC loader before the program is
  loaded, with the firmware alive, at `0x1400-0xA67B`, where they are
  loaded (`ORG_ADDRESS` equal to `LOAD_ADDRESS`, no `COMPRESS`). A SUB is
  machine code for one machine, so the `cpc464/` overlay gives its own
  source and its own `Game.gdata` with the CPC address (`games/sub_bufs_cpc`,
  the game of `sub_bufs_48` with CPC SUBs, has them as its own). The rules: "SUBs on the CPC 464" in
  [SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md).

What datagen rejects:

- On every platform, a wrong value of a CPC setting: a `CPC_MODE` other
  than `1_MONO`, `1`, `1_IMASK`, `2`, `0` or `0_IMASK`, a `CPC_PALETTE`
  that is not 4 or 16 firmware colours 0 to 26, a `CPC_COLOR_MAP` line with an unknown colour or a firmware colour
  out of range, a `CPC_SCREEN_POSITION` value out of range, a malformed
  `CPC_PNG_DATA`.
- On every platform, a bad `CPC_SOUND_MAP` entry: an effect that is not one of
  the built-in ones, or an event with no `SOUND`.
- On a CPC platform: a `*_AREA` that does not fit on the CPC screen from
  `CPC_SCREEN_POSITION`; `datagen.pl -p cpc464` (`make build-cpc464`) on a
  game that declares `ZX_TARGET` instead of `PLATFORM`.
- In `CPC_MODE 1`: a `CPC_PNG_DATA` colour that is not in the palette, and
  a sprite pixel set in both `PIXELS` and `MASK`.
- In any `CPC_MODE` but `1_MONO`: `CPC_FAST_SPRITES 1`, `CPC_SPRITE_SECOND_PEN 1`
  (this one also in `1_MONO` without a `CPC_PALETTE`).
- In `CPC_MODE 2`: a `CPC_PALETTE` (its 2 colours are
  `DEFAULT_BG_ATTR`'s).

Some problems show only when the program is linked: floats and `malloc`
do not link (no maths library, no heap), and a program that grows past
the RAM it may load into fails the build's memory map check
([CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md)).

### Per-platform overlays

A game can have a `<game>/cpc464/` or `<game>/cpc6128/` directory with
`game_data/` and `game_src/` subdirectories. A build for that platform
copies them over the game's own `game_data/` and `game_src/`: a file with
the same path replaces the shared one, and a new file is added. Two ways to
use them:

- Add or change settings with a `PATCH_GAME_CONFIG` (or `PATCH_BTILE`,
  `PATCH_SPRITE`, `PATCH_HERO`) file under `cpc464/game_data/patches/`, as
  `games/minimal_jsp/cpc464/game_data/patches/game_config/cpc464.gdata`
  adds `CPC_MODE 1_MONO`. See "Generalised PATCH directives" in
  [DATAGEN.md](DATAGEN.md).
- Replace a whole file. In `games/default_jsp`, the file
  `cpc464/game_data/game_config/Game.gdata` is the shared `Game.gdata`
  with `PLATFORM cpc464` instead of `zx128`, the CPC settings added
  (`CPC_MODE 1_IMASK`, `CPC_PALETTE`, `CPC_COLOR_MAP`) and
  `LOADING_SCREEN` removed. A header can hold the ZX and CPC differences
  of the game code: in the same game, `game_src/menu_controllers.h` has
  the ZX joystick options of the menu, and
  `cpc464/game_src/menu_controllers.h` the CPC ones. Its `cpc6128/`
  overlay does the same for the CPC 6128 (`PLATFORM cpc6128`, the datasets
  and codesets of the shared `Game.gdata` kept), and so do the `cpc6128/`
  overlays of the other test games.

`make build PLATFORM=cpc464` (or `PLATFORM=cpc6128`) on a game declared
for ZX needs the `cpc464/game_data/` (or `cpc6128/game_data/`) directory:
an overlay with only `game_src/` is not enough.

### Game code for both machines

A game's own sources (menu, intro, end screens, custom functions) compile
for both machines when they use only the engine's interfaces:

- `#include "rage1/platform.h"` instead of `<arch/spectrum.h>`, for
  `INK_*`, `PAPER_*` and `BRIGHT`.
- `gfx_set_border( colour )` (`rage1/gfx.h`) instead of `zx_border()`.
- The waits of `rage1/input.h`: `input_wait_key()`, `input_wait_nokey()`
  and `input_pause( ms )`, instead of z88dk's `in_wait_key()`,
  `in_wait_nokey()` and `in_pause()`.
- Key names: `INPUT_KEY_0` to `INPUT_KEY_9`, `INPUT_KEY_A` to
  `INPUT_KEY_Z`, `INPUT_KEY_SPACE` and `INPUT_KEY_ENTER` (the big Return
  key on the CPC). Compare them with the value of `input_capture_scancode()`,
  which waits for a key and returns it, or pass them to
  `input_key_pressed()`. `input_inkey()` is gone; a menu reads its keys
  with `input_capture_scancode()`, as the menus in `games/default` do.
- `input_capture_scancode()` has its body in the engine on the CPC; on ZX
  it is in `rage1/input_capture_scancode.h`, which one of the game's
  sources must include (`games/default/game_src/kbd.c`). That header adds
  nothing on the CPC, so the same source builds on both.
- Controller types: `CTRL_TYPE_KEYBOARD` on both machines;
  `CTRL_TYPE_KEMPSTON` and `CTRL_TYPE_SINCLAIR1` on ZX only;
  `CTRL_TYPE_JOY1` and `CTRL_TYPE_JOY2`, the CPC's two joysticks, on CPC
  only. A source that names a type its platform does not have does not
  compile: keep the per-platform names in a header and replace it in the
  overlay, as `menu_controllers.h` above.
- Key redefinition: wait for the key to be released
  (`input_wait_nokey()`) after each `input_capture_scancode()`. On the ZX
  the beeper effect played after each key stops the game long enough; on
  the CPC it does not.
- Where code must differ, `features.h` has the platform:
  `BUILD_FEATURE_PLATFORM_ZX48`, `BUILD_FEATURE_PLATFORM_ZX128`,
  `BUILD_FEATURE_PLATFORM_CPC464` (with `BUILD_FEATURE_PLATFORM_CPC_FLAT`),
  and `BUILD_FEATURE_CPC_MODE_1_MONO` or `BUILD_FEATURE_CPC_MODE_1`.
- Sound effects with `audio_sfx_play( SOUND_<EVENT> )` (or its old name,
  `audio_sfx_beeper_play()`): game code
  that calls z88dk's `bit_beepfx()` directly does not build for the CPC.
  On `cpc6128` `SOUND_<EVENT>` is the number of the effect, not a pointer
  to it: pass it on, do not read through it.
- No floats, no `malloc`, and no firmware calls: JSP's tables overwrite
  the firmware's RAM ([CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md)).

The default keys are Q, A, O, P and Space on both machines, and the pause
key is Y on both. A game starts with the keyboard selected on both
machines (#404); its menu can select another controller.

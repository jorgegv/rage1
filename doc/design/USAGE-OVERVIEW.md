# How a game is built

How to make, build and run a game is in the [manual](../manual/README.md): the pieces of a game and
its files in [What a game is made of](../manual/02-GAME-LAYOUT.md), the commands in [Building, running
and debugging](../manual/18-BUILDING.md), the memory in [Memory](../manual/16-MEMORY.md), and the
CPC, its settings and the overlays in [The Amstrad CPC](../manual/17-CPC.md). This document has the
details of the build that the manual leaves out.

In short: `make config` copies the game's `game_data/` and `game_src/`, and the overlay of the
platform over them, into `build/`; DATAGEN turns the `.gdata` files into C code; and that code, the
game's and the engine's (`engine/`) are compiled together. The program starts in
`engine/src/main.c`.

## Which RAGE1 builds the game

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

## z88dk version

Each RAGE1 version lists the z88dk versions it is built and tested with in
`etc/z88dk-version`, as the z88dk commit that `zcc` prints in its banner: the
middle field of `v26997-37960a1a59-20261210`, `37960a1a59` (z88dk 2.5). The
first field, the build number, does not identify the version (#271). `make
build` in a game prints a warning if the installed z88dk is not one of them
(a commit matches if one of the two is a prefix of the other), or if its
commit cannot be read; the build goes on anyway.

## `make new-game`

`make new-game target=<dir>` copies `games/minimal`, and writes the game's `Makefile`, which only
includes `rage1/Makefile.game`: the build rules are in RAGE1, so they change with the engine. RAGE1
is a git submodule of the game if the game's directory is a git repository, and a plain clone if it
is not (`RAGE1REPO=<url>` clones another repository). To turn that clone into a submodule later, run
`git init` in the game, and `git submodule add https://github.com/jorgegv/rage1.git rage1`.

## `RAGE1_OUT_DIR`

With `RAGE1_OUT_DIR=<dir>` the build is made in `<dir>`: RAGE1's sources are copied there on every
call, and every output is written there, so several builds can run at the same time in one RAGE1
tree. In the directory of a game, `<dir>` is relative to the game, and the game's files are copied
from there.

A build starts by deleting build products, such as `*.tap` and `*.log`, at the top of `<dir>`. So it
must be a new or empty directory, or one that an earlier `RAGE1_OUT_DIR` build made: it leaves a file
`.rage1-out-dir` there. Any other one is refused.

## Changing the engine configuration for one game

[The manual](../manual/18-BUILDING.md#the-games-own-engine-configuration-rage1-configyml) says how to
write a `rage1-config.yml` in a game, and [MEMORY-MAP.md](MEMORY-MAP.md) which values of
`interrupts` go together. Inside:

- `make config` merges it over `etc/rage1-config.yml` with `tools/merge-config.pl`, into
  `build/generated/rage1-config.yml`, which the rest of the build and `make mem` read. Without the
  file, the engine's is used as it is.

- Sections merge key by key. A value or a list replaces the engine's.

- `banked_functions` cannot be changed: it describes the engine's own code.

- Besides the names and the kinds of the values, only the 128K interrupt map is checked. The
  comments of `etc/rage1-config.yml` say what the others must be.

## Migrating a game created with an older RAGE1

Games created before this schema have a copy of an old `Makefile.game` as
their `Makefile`, and use a shared `../rage1` clone. The two-line `Makefile`
only works with a RAGE1 version that has this schema (the merge of #287 or
later), so migrate a game only when it moves to such a version. A game that
must stay on an older RAGE1 version (RELEASE_0_6_0 or older) keeps its old
`Makefile` and its `../rage1` layout. To migrate one:

1. Replace the game's `Makefile` with these two lines: `RAGE1DIR ?=
   rage1` and `include $(RAGE1DIR)/Makefile.game`. Keep your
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

## Building for the Amstrad CPC

A game is built for the CPC 464 (`cpc464`, `Makefile-cpc-flat`) or for the CPC 6128 (`cpc6128`,
`Makefile-cpc-banked`). The first has no banking, as a ZX 48K. The second banks as a ZX 128 does: the
datasets, the codesets, the engine's banked code and the music are in the banks 4-7, paged in at
`0x4000` (memory map S). [CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md) has the memory maps, where JSP's
tables are in each `CPC_MODE`, and the check of the link map that ends each build. How to do it, the
video modes, all the settings and the overlays are in [The Amstrad CPC](../manual/17-CPC.md).

### The test games

- `make all-test-builds-cpc` builds the test games whose own `PLATFORM` is a CPC, and those with a
  `cpc464/game_data/` or a `cpc6128/game_data/` overlay, as `<game>-cpc464` and `<game>-cpc6128`. Each
  one is built in its own copy of the tree, `build/_tests/<game>/`.
- `00cpc-compile-test` and `00cpc-banked-compile-test` only compile the engine: they do not link.
- `default_jsp` on the CPC 464 is the variant of the game for 48K (decision D14): all its screens in
  one resident dataset, its codeset functions and its music in the program, nothing left out, in
  `CPC_MODE 1_IMASK` (#399), because it does not fit in `1`.
- Tier C (`tests/cpc/`, run by `make test-cpc`) has cases for each `CPC_MODE`, with reference
  screenshots. [CPC-MODES-CHECKPOINT.md](../testing/CPC-MODES-CHECKPOINT.md) has the commands to
  build and run each demo.

### Toolchain

- z88dk, as `zcc +cpc -compiler=sdcc`, with z88dk's classic C library: the
  new library (`-clib=sdcc_iy`) of the ZX builds has no CPC target. The
  z88dk versions RAGE1 is tested with are in `etc/z88dk-version`: z88dk 2.5
  (commit `37960a1a59`, #271).
- `2cdt` (from [cpcitor/2cdt](https://github.com/cpcitor/2cdt)), for the
  `.cdt` tape image: a build that makes one fails without it (#443).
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

### Per-platform overlays

`make config` copies the shared `game_data/` and `game_src/` into `build/`, and then those of
`<game>/<platform>/` over them. A build with `PLATFORM=<platform>` for a game that declares another
one stops if there is no `<platform>/game_data/` directory; an empty one is enough. `make
build-<platform>` does not check it.

The Makefiles take the SUBs, the loading screen of the ZX and the `BIN_TARGET` from files that datagen
writes (see "Files for the Makefiles" in [DATAGEN.md](DATAGEN.md#files-for-the-makefiles)). They read
only these from the `.gdata` files:

- `PLATFORM`, or `ZX_TARGET` if there is none, which they need before datagen runs:
  `tools/detect-platform.sh` takes the first line of the shared `game_config/*.gdata` that has it, and
  reads comments and lines cut with `\` as datagen does. The lists of test games in the `Makefile`
  look for that line with `grep`, so there it must have no comment after it.
- `GFX_BACKEND` and `SCREEN_STORE`, in `Makefile.common`: the last line, those of the patches
  included.
- `NAME`, only for `make show`.

How to use overlays is in [The Amstrad
CPC](../manual/17-CPC.md#one-game-for-the-zx-and-the-cpc-overlays).

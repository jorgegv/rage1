# How to build a game with RAGE1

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
build it: the game's `game.tap` and `build.log` are left there. `make run`
and `make mem` run the game in FUSE and show its memory report. The build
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
`etc/z88dk-version` (the build number that `zcc` prints in its banner, e.g.
`v22110`). `make build` in a game prints a warning if the installed z88dk is
not one of them, or if its version cannot be read; the build goes on anyway.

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

You can also build any game from inside RAGE1 with `make build
target_game=<game_directory>`; that is how RAGE1's own test games are built.

Add `RAGE1_OUT_DIR=<dir>` to build in `<dir>` instead of inside RAGE1, e.g.
`make build target_game=<game_directory> RAGE1_OUT_DIR=/tmp/mygame-build`:
RAGE1's sources are copied there on every call and every output
(`game.tap`, `main.map`, `build/`...) is written there, so several builds
can run at the same time in one RAGE1 tree. `make build RAGE1_OUT_DIR=<dir>`
in a game directory does the same (`<dir>` relative to the game) and copies
`game.tap` from there. `<dir>` must be a new or empty directory, or one an
earlier `RAGE1_OUT_DIR` build made (it leaves a `.rage1-out-dir` file
there): a build starts by deleting build products such as `*.tap` and
`*.log` at the top of `<dir>`, so any other directory is refused.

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
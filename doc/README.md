# RAGE1 documentation

## To make a game

* [MANUAL](manual/README.md): the user's guide. What a game is made of, and each of its
  parts in a chapter of its own, with examples and a reference of all the directives. Also
  [in Spanish](manual/es/README.md)

* [TUTORIAL](tutorial/README.md): a detailed walkthrough of the creation of a full game,
  using the first phase of Famargon as an example. Famargon is my little Spectrum family
  game

* [REQUIREMENTS.md](REQUIREMENTS.md): requirements needed to compile and run

* [credits.md](credits.md): the libraries and tools of others that RAGE1 uses, and
  what their licences ask of you if you publish a game

## Design documents

How each part of RAGE1 works, in detail. You do not need them to make a game; read them if
you want to contribute to the engine, or to know more than the manual tells.

The game data and the tools:

* [DATAGEN.md](design/DATAGEN.md): what is inside the `.gdata` language, and which chapter of
  the manual describes each block
* [TOOLS.md](design/TOOLS.md): the tools in the `tools` directory
* [USAGE-OVERVIEW.md](design/USAGE-OVERVIEW.md): how a game is built, also for the Amstrad
  CPC
* [MAPGEN.md](design/MAPGEN.md) and [MAPGEN-DESIGN.md](design/MAPGEN-DESIGN.md): the tool
  that makes the screens from a PNG map, its use and its design
* [BTILEGEN.md](design/BTILEGEN.md): the tool that makes the BTiles from a PNG image
* [MAP-SCREEN-DATA-DESIGN.md](design/MAP-SCREEN-DATA-DESIGN.md): how `SCREEN_DATA` maps are
  compiled
* [BIN-TARGETS.md](design/BIN-TARGETS.md): the files that a build can make, and how to
  choose them
* [FUSE-DEBUG.md](design/FUSE-DEBUG.md): debugging aids for the FUSE emulator

The engine:

* [DESIGN.md](design/DESIGN.md): the game flow and the main loop
* [GAME-EVENTS.md](design/GAME-EVENTS.md): the game events and their rules
* [RECIPES.md](design/RECIPES.md): common behaviours of adventure games, and how to do them
* [COLOUR-THEMES.md](design/COLOUR-THEMES.md): letting the player choose the colours
* [CONDITIONAL-COMPILATION.md](design/CONDITIONAL-COMPILATION.md): how only the functions that
  a game uses go into the program
* [OPTIMIZATIONS.md](design/OPTIMIZATIONS.md): general directions to optimize code and data
  for the Z80

Memory:

* [MEMORY-MAP.md](design/MEMORY-MAP.md) and [CPC-MEMORY-MAP.md](design/CPC-MEMORY-MAP.md): the
  memory maps on the ZX and on the CPC
* [MEMORY-BUILD-TIPS.md](design/MEMORY-BUILD-TIPS.md),
  [DATASET-TIPS.md](design/DATASET-TIPS.md) and [CODESET-TIPS.md](design/CODESET-TIPS.md):
  advice to make a game fit
* [SCREEN-STORE.md](design/SCREEN-STORE.md) and [CELL-MAPS.md](design/CELL-MAPS.md): the two
  ways to store the screens, and the format of the packed one
* [SHARED-BTILE-CELLS.md](design/SHARED-BTILE-CELLS.md) and
  [BTILE-DATA-DEDUPE.md](design/BTILE-DATA-DEDUPE.md): storing equal BTile data once
* [BANKING-DESIGN.md](design/BANKING-DESIGN.md), [CODESET-DESIGN.md](design/CODESET-DESIGN.md)
  and [BANKED-FUNCTIONS.md](design/BANKED-FUNCTIONS.md): how the memory banks hold data, code
  of the game and code of the engine
* [SINGLE-USE-BLOBS.md](design/SINGLE-USE-BLOBS.md): programs that run once and leave their
  memory free
* [CPC-LOADERS.md](design/CPC-LOADERS.md): how a game is loaded on the CPC, from disc and tape

Tests: [TEST-PLAN.md](testing/TEST-PLAN.md) and
[CPC-MODES-CHECKPOINT.md](testing/CPC-MODES-CHECKPOINT.md).

## Obsolete documents

Finished plans, and studies of things that are now done in another way. They are kept for
their history, and what they say may not be true any more.

* [MULTIPLATFORM-PLAN.md](obsolete/MULTIPLATFORM-PLAN.md) and its
  [detailed plans](obsolete/multiplatform-plan/): the ZX Spectrum + Amstrad CPC work
* [ADDING-JSP-SPRITES.md](obsolete/ADDING-JSP-SPRITES.md),
  [GENERIC-SPRITE-LIB-REFACTOR.md](obsolete/GENERIC-SPRITE-LIB-REFACTOR.md),
  [CPC-SPRITE-ENGINE-ANALYSIS.md](obsolete/CPC-SPRITE-ENGINE-ANALYSIS.md) and
  [CPC-ASSET-WRAPPER.md](obsolete/CPC-ASSET-WRAPPER.md): how the JSP library and the CPC
  graphics came to be
* [ROADMAP.md](obsolete/ROADMAP.md): the old plan of versions (see the
  [ChangeLog](../CHANGELOG.md) for what each version has)
* [TODO.md](obsolete/TODO.md): an old list of wishes (use the GitHub issues)
* [DEBUG-NOTES.md](obsolete/DEBUG-NOTES.md): a trace of some debug sessions held while the
  128K support was made

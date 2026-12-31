# RAGE1 Game library

## Quick Start

* **NEW!** [TUTORIAL](tutorial/README.md): a detailed walkthrough of the
  creation of a full game, using the first phase of Famargon as an example. 
  Famargon is my little Spectrum family game

* [REQUIREMENTS.md](REQUIREMENTS.md): requirements needed to compile and run

* [USAGE-OVERVIEW.md](design/USAGE-OVERVIEW.md): how to use the engine to create your own
  game - Start with this one! Its section "Building for the Amstrad CPC"
  explains how to build a game for the CPC 464

* [SCREEN-STORE.md](design/SCREEN-STORE.md): the two ways to store the screens of a
  game, which one to choose, and what to do when a game does not fit

* [BIN-TARGETS.md](design/BIN-TARGETS.md): the files that a build can make, tapes, discs
  and `.nex`, and how to choose them

* [COLOUR-THEMES.md](design/COLOUR-THEMES.md): how to let the player choose the colours
  of the game in the menu, on the ZX and on the CPC

## General information

* [TOOLS.md](design/TOOLS.md): an overview of the RAGE1 tools that can be found in
  the `tools` directory

* [DATAGEN.md](design/DATAGEN.md): design and manual of DataGen, a game data
  generation and scripting tool (sprites, tiles, items, game flow,
  conditions, actions, etc.)

* [RECIPES.md](design/RECIPES.md): common behaviours which are commonly used in
  adventure games, and how you would implement within RAGE1

* [FUSE-DEBUG.md](design/FUSE-DEBUG.md): debugging aids implemented in RAGE1 if you
  are using FUSE spectrum emulator

## Design details

THe following documents decribe the internals of several subsystems in RAGE1
and their implementation details. Please read carefully if you wish to
contribute to the engine!

* [DESIGN.md](design/DESIGN.md): general design of the game flow and main loop

* [OPTIMIZATIONS.md](design/OPTIMIZATIONS.md): some general directions on
  optimizing code and data for Z80

* [MAP-SCREEN-DATA-DESIGN.md](design/MAP-SCREEN-DATA-DESIGN.md): internal design
  for the text-mode map compiler.

* [MEMORY-MAP.md](design/MEMORY-MAP.md): memory map for a RAGE1 game

* [CPC-MEMORY-MAP.md](design/CPC-MEMORY-MAP.md): memory maps on the Amstrad CPC,
  and how to read `make mem` there

* [CPC-LOADERS.md](design/CPC-LOADERS.md): how a game is loaded on the Amstrad CPC,
  from disc and tape, compared with the ZX loader

* [SHARED-BTILE-CELLS.md](design/SHARED-BTILE-CELLS.md): on the CPC 6128 and the ZX 128K, how to
  store once the BTile cells that several datasets use, to fit more screens, with one
  line, `SHARED_BTILE_CELLS`

* [CELL-MAPS.md](design/CELL-MAPS.md): how the scenery of the screens is stored as packed
  grids of cells with `SCREEN_STORE CELLMAP`, on each platform. For its use, see
  [SCREEN-STORE.md](design/SCREEN-STORE.md)

* [MULTIPLATFORM-PLAN.md](obsolete/MULTIPLATFORM-PLAN.md): the plan and the
  decisions of the ZX Spectrum + Amstrad CPC work (issue #120)

* [BANKING-DESIGN.md](design/BANKING-DESIGN.md): describes how banking is
  implemented for using the extra memory banks available in the 128K
  Spectrum models

* [CODESET-DESIGN.md](design/CODESET-DESIGN.md): describes how RAGE1 stores extra
  code (not data!) in higher memory banks

* [BANKED-FUNCTIONS.md](design/BANKED-FUNCTIONS.md): describes how extra code
  stored in CODESETs can be used and called from the main game code

* [CONDITIONAL-COMPILATION.md](design/CONDITIONAL-COMPILATION.md): describes the
  conditional compilation techniques used in the RAGE1 source so that only
  the used functionality is included in the final binary

* [ROADMAP.md](): lists released versions with main functionalities, and
  future versions with expected features

## Obsolete documents

* [TODO.md](TODO.md): general checklist of desired items for the game/engine
  (obsolete, use GitHub issue list)

* [DEBUG-NOTES.md](DEBUG-NOTES.md): a trace of a couple of debug sessions
  held while implementing 128K support. Only interesting for historical
  purposes, and if you like reading about some debugging/deductions...

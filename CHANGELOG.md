# RAGE1 ChangeLog

## 0.7.0 (2026-12-23)

The big news in 0.7.0 is that RAGE1 is now multiplatform: the same game
builds for the ZX Spectrum (48K and 128K) and for the **Amstrad CPC** (CPC
464, 664 and 6128), from the same `.gdata` files, with a small per-platform
overlay for what differs.  Sprites can now be drawn by the **JSP** sprite
library as well as by SP1, and JSP is what draws them on the CPC.  RAGE1
also has a complete **tutorial** at last, in English and Spanish, with its
own example game, and a test suite that found and fixed dozens of engine and
tool bugs along the way.

**IMPORTANT NOTE**: the _required_ Z88DK version to compile RAGE1 is now
Z88DK 2.5 (see "Toolchain" below), and games now carry RAGE1 as a git
submodule (see the next section).  Read "Upgrading a game made with RAGE1
0.6.0" before moving an existing game to this version.

### Upgrading a game made with RAGE1 0.6.0

- **New game build schema** (#287): a game now has its own copy of RAGE1 in
  its `rage1` directory (a git submodule pinned by the game's commit), and
  its `Makefile` is just two lines that include RAGE1's `Makefile.game`:

  ```
  RAGE1DIR ?= rage1
  include $(RAGE1DIR)/Makefile.game
  ```

  To migrate a 0.6.0 game, replace its old `Makefile` (a copy of the old
  `Makefile.game`) with those two lines, keep your `Makefile.custom`, and
  add RAGE1 as a submodule (`git submodule add
  https://github.com/jorgegv/rage1.git rage1`, then check out this version
  in it and run `git submodule update --init --recursive` there).  The
  `RAGE1_TAG` setting and the `rage1-clone`, `rage1-checkout` and
  `rage1-update` targets are gone.  A shared `../rage1` clone still works
  with `make RAGE1DIR=../rage1 build`.  The steps are in
  `doc/USAGE-OVERVIEW.md`, "Migrating a game created with an older RAGE1".
  RELEASE_0_6_0 and older cannot build a game with the two-line `Makefile`.
- **Install Z88DK 2.5** (#271).  A game build warns when the installed
  Z88DK is not one listed in `etc/z88dk-version`.
- **Clone RAGE1 with `--recursive`**: the JSP library is the git submodule
  `external/jsp`.  After a plain clone, run `git submodule update --init`.
  A JSP build stops when `external/jsp` is missing or is not at the commit
  RAGE1 records (#308).
- The engine header `rage1/sp1engine.h` no longer exists: remove
  `#include "rage1/sp1engine.h"` from your game sources (the 0.6.0 example
  games included it in `game_functions.c`).
- datagen is stricter, and stops on mistakes it used to accept: a game
  with neither `PLATFORM` nor `ZX_TARGET` (#177), a 128K screen without a
  numeric `DATASET` (#278), references to undefined sprites, screens,
  BTiles, hotzones or enemies (#183), duplicate names (#184), unclosed
  `BEGIN_` blocks (#185), unknown flow rule `CHECK`/`ACTION` names (#228),
  more than 16 items (#241), and a `CODESET` that is not `home` or a valid
  codeset number (#285, #296).  The error names the file and line to fix.
- `make run` now runs the game in the JNext emulator; FUSE is `make
  run-fuse` (#471).
- A ZX game now starts with the keyboard controller selected (#404), so a
  game with no `MENU` function can be played; a `MENU` that selects a
  controller works as before.
- The old spellings keep working: `ZX_TARGET 48|128` (now `PLATFORM
  zx48|zx128`), `SPRITE_ENGINE` (now `GFX_BACKEND`, see "Renames" below),
  and `make build48` / `make build128` (now `make build-zx48` / `make
  build-zx128`).

### Toolchain

- RAGE1 now requires **Z88DK 2.5** (#271), not 2.2: its memory maps
  include 2.5's `crt/newlib/clib_*.inc`, and 2.5's `z88dk-zx0` writes ZX0
  v2 data, which the engine and the tape loader decompress with 2.5's
  decoder. Earlier Z88DK versions no longer build RAGE1.
- The Arkos Tracker 2 player now comes from Z88DK's libraries, on the ZX
  and on the CPC (#398); RAGE1's own copy of the player was removed. Songs
  and sound effects play as before, with two differences inside the player:
  it includes a newer Arkos fix for effect blocks given by relative address,
  and on the CPC the sound effects no longer set bit 6 of the PSG's R7 (the
  direction of the PSG port, the CPC keyboard input).

### Renames

- The `SPRITE_ENGINE` keyword in `BEGIN_GAME_CONFIG` (`.gdata`) was
  renamed to `GFX_BACKEND`. The old `SPRITE_ENGINE` spelling is
  **accepted indefinitely as a silent alias** — old `.gdata` files
  keep working forever with no warning, per
  `doc/obsolete/multiplatform-plan/gfx.md` §5.6. No removal is scheduled.
- The Makefile variable `BUILD_SPRITE_ENGINE` was renamed to
  `BUILD_GFX_BACKEND` and the engine `#ifdef` macro
  `BUILD_FEATURE_SPRITE_ENGINE_*` was renamed to
  `BUILD_FEATURE_GFX_BACKEND_*`. `datagen.pl` still emits **both**
  macros side by side in `build/generated/features.h`, so external
  game code that uses the legacy `BUILD_FEATURE_SPRITE_ENGINE_*`
  `#ifdef`s keeps compiling unchanged.

### Amstrad CPC support

- Two new platforms (#120, #420): `PLATFORM cpc464` (64K, no banking, like
  a ZX 48K; the same build boots on a CPC 664 and 6128) and `PLATFORM
  cpc6128` (banked like a ZX 128: datasets, codesets, banked engine code
  and music in banks 4-7, memory map S).  The game declares its platform
  with `PLATFORM` in its game config, and `make build` builds it.
- Per-platform overlays: a ZX game also builds for the CPC when it has a
  `cpc464/` or `cpc6128/` directory with `game_data/` (and optionally
  `game_src/`) that replaces or adds files over the shared ones: `make
  build PLATFORM=cpc464` (or `cpc6128`).  The new `PATCH_GAME_CONFIG`,
  `PATCH_BTILE`, `PATCH_SPRITE` and `PATCH_HERO` directives let an overlay
  change only the settings that differ.  `make build-cpc464` and `make
  build-cpc6128` force a CPC build.
- What the build makes: `game.dsk` (a bootable disc, `RUN"GAME.`),
  `game.cpc` (the program as an AMSDOS file) and `game.cdt` (a tape image:
  a CPC 464 without a disc drive loads it with `RUN"`, #380).  `make run`
  starts Caprice32 on the disc, and `make mem` shows the CPC memory report
  (#340, #424).
- Graphics: the CPC draws with JSP (the default `GFX_BACKEND` there; SP1 is
  ZX only, #391, #405).  `CPC_MODE` selects the video mode: `1` (the
  default, 4 colours), `1_MONO` (2 colours, the ZX art as it is), `1_IMASK`
  (`1` with half the sprite data), `2` (640x200, 2 colours, #430), `0`
  (160x200, 16 colours, CPC art only, #431) and `0_IMASK` (#432).  The ZX
  art of a game is drawn in colour in mode 1 with no changes; `CPC_PALETTE`,
  `BEGIN_CPC_COLOR_MAP` and `CPC_PNG_DATA` (art with more colours per cell,
  for BTiles and sprites) refine it (#352, #354), and `CPC_SCREEN_POSITION`
  places the 32x24 ZX screen on the CPC screen (#347).  The new flow action
  `CPC_SET_INK` changes a pen or the border colour while the game runs
  (#433; it does nothing on ZX).
- Text uses the CPC's own font from its ROM, or the game's
  `CUSTOM_CHARSET` (#344, #353).
- Loading screen (#381): `LOADING_SCREEN` takes a `PNG` of the CPC screen,
  shown while the game loads from disc or tape, in mode 1, 0 or 2 (its own
  `CPC_MODE`, #442), and `WAIT_ANY_KEY` waits for a key after loading
  (#436).
- Sound: the CPC has no beeper, so each `SOUND` event plays a built-in AY
  effect, chosen from the kind of `BEEPFX_*` effect it names or with the new
  `CPC_SOUND_MAP` setting (#358, #429).  Arkos 2 and Vortex2 music play on
  the CPC's AY at the ZX pitch (#359, #360, #385); `tools/ay-music-check.sh`
  compares a song's AY output on both machines.
- Input: the CPC has the keyboard (Q, A, O, P, Space; pause Y as on ZX,
  #395) and two joysticks, `CTRL_TYPE_JOY1` and `CTRL_TYPE_JOY2` (#363);
  key redefinition works as on ZX (#357).
- SUBs (Single Use Blobs) work on both CPCs (#364, #422, #435).
- Game code that compiles for both machines (#356): use
  `rage1/platform.h`, `gfx_set_border()`, `input_wait_key()`,
  `input_wait_nokey()`, `input_pause()`, the `INPUT_KEY_*` names with
  `input_capture_scancode()`, and `audio_sfx_play( SOUND_<EVENT> )`
  instead of the ZX-only z88dk calls; `BUILD_FEATURE_PLATFORM_*` in
  `features.h` tells the platforms apart.  `PLAY_SOUND SOUND_<EVENT>` in
  flow rules is portable; `BEEPFX_*` ids build on ZX only.
- CPC builds need `2cdt` (#443) and run in Caprice32.  Everything is
  described in `doc/USAGE-OVERVIEW.md`, "Building for the Amstrad CPC", in
  `doc/CPC-MEMORY-MAP.md`, and in chapter 17 of the tutorial.

### JSP sprite library

- `GFX_BACKEND JSP` in the game config draws sprites with the JSP library
  instead of SP1, on the ZX (48K and 128K) and on the CPC.  SP1 stays the
  default on the ZX.  JSP is included in RAGE1 as the git submodule
  `external/jsp`.
- datagen sizes JSP's sprite pool to the game: the most enemies on one
  screen, plus the hero, plus `MAX_BULLETS` (#313).  What may differ between
  the two backends is written down in `engine/include/rage1/gfx.h` (#303,
  #304).
- `games/default_jsp` and `games/minimal_jsp` are the JSP versions of the
  `default` and `minimal` test games.

### Memory and speed

- 48K ZX games with JSP have 1,536 more bytes for the program: the IM 2
  table, stack and ISR jump moved up to `0xE600-0xE7E9` (#455).
- CPC 464: the program starts at `0x0100` and the stack sits below it at
  `0x0040-0x00FF` (#456, #459), and the bss is no longer loaded from disc
  or tape, so it can grow above AMSDOS's `load_limit` up to JSP's tables
  (#457).  `doc/CPC-MEMORY-MAP.md` gives the size of every region in every
  video mode (#454).
- A 48K build now fails when the program overlaps the sprite library's
  data, instead of building it anyway (#386).
- Faster engine on both machines: the hero movement code was rewritten
  (#89), and several per-frame steps were made cheaper (#449, #450).

### New and changed game settings

- Tracker music (Arkos 2 and Vortex2) on a 48K ZX with an external AY
  interface on the 128K's ports (#107, #361).
- `PLATFORM zx48|zx128|cpc464|cpc6128` replaces `ZX_TARGET`.
- `LIVES` takes an optional `MAX_LIVES` (1-255, default 255): `INC_LIVES`
  never takes the lives above it (#175).
- Colour tokens `FG_<COLOR>`, `BG_<COLOR>`, `FG_BRIGHT_<COLOR>` and
  `BG_BRIGHT_<COLOR>` in `DEFAULT_BG_ATTR` and `GAMEAREA_ATTR`, which work
  on both machines.
- A `WARP_TO_SCREEN` from an `EXIT_SCREEN` rule redirects the screen switch
  in progress (#171); `ADD_TO_INVENTORY` sets `F_GAME_GOT_ALL_ITEMS` when
  it completes the inventory (#172); `ENABLE_ENEMY` and `DISABLE_ENEMY`
  update the count of enemies alive (#174); the first screen's
  `ENTER_SCREEN` rules run before the first `GAME_LOOP` rules (#176).
- `PATCH_SCREEN` now compiles its `SCREEN_DATA` and `DEFINE` lines
  (#508), and the animated (#503) and `HARMFUL` (#507) BTiles it adds work.
  `PATCH_BTILE` and `PATCH_SPRITE` compile the patched data (#337).
- datagen checks that every `*_AREA` fits on the screen (#372, #376), and
  that BTile and asset state indexes fit in 8 bits (#501, #504).

### Fixes

The new test suite found many engine and tool bugs, now fixed.  Among
those a game could hit:

- 128K: the game froze after a lost interrupt (#214); dataset 0 was never
  loaded (#209); a hero without a weapon failed to link (#193).
- 48K: the BASIC loader with a `LOADING_SCREEN` stopped with "4 Out of
  memory" (#211).
- One bullet could kill several enemies in one frame (#221); the hero could
  lose two lives in one pass and wrap to 255 lives (#256); a second game
  could crash on the first game's tile map (#245); bullets and the hero
  misbehaved at the edges of a full-width or full-height game area (#227,
  #254, #255, #263, #267).
- Arkos 2 sound effects played on the wrong channel (#210); a
  `CUSTOM_CHARSET` up to char 255 hung the game at start (#235), and one
  starting above char 32 read the wrong glyphs (#240).
- Builds are reproducible: the same game gives the same binary (#217).
- mapgen: crumbs and items of any size are placed whole with their type
  (#498), BTile names keep only letters, digits and `_` (#494), the
  255-BTiles-per-screen check counts 1x1 cells (#499), and `--help` shows
  the real defaults (#493); `doc/MAPGEN.md` was updated (#496).
- The automatic CPC palette counts each BTile's colours once per placement
  (#474).

### Build and tools

- `RAGE1_OUT_DIR=<dir>` builds in another directory, so several builds can
  run at the same time in one RAGE1 tree (#168).
- New targets: `build-zx48`, `build-zx128`, `build-cpc464`,
  `build-cpc6128`, `run-fuse`, `run-jnext`, `all-test-builds-zx` and
  `all-test-builds-cpc`.
- A Docker image with Z88DK and every build tool, tagged per RAGE1 version
  (`zxjogv/rage1-z88dk:<version>-build`), see `docker/README.md` (#105,
  #271).
- RAGE1 has a test suite (`make test`; see `tests/README.md` and
  `doc/testing/TEST-PLAN.md`), run in CI on the ZX in JNext and on the CPC
  in Caprice32 (#123).

### Documentation

- The long-awaited **tutorial** is here (#54): 18 chapters, in English
  (`doc/tutorial/`) and Spanish (`doc/tutorial/es/`), from installing the
  tools to porting the game to the Amstrad CPC.  Its example game,
  `games/tutorial` (graphics from Famargon), builds for the ZX 48K, the ZX
  128K and the CPC, and the test suite builds it so it stays up to date.

## 0.6.0 (2025-05-11)

As we said in version 0.5.0, "Cesare The Somnambule" has been developed
using RAGE1, and as consequence version 0.6.0 has dozens of new features and
fixes which were required/uncovered by the game.  The most interesting of
these are described in the sections below.

The game was published on March 29th 2024, see https://zxamaze.itch.io/cesare-the-somnambule

**IMPORTANT NOTE**: the _required_ Z88DK version to compile RAGE1 is now
Z88DK 2.2 (the version must be exactly this one, not previous or later
versions).  Update your toolchain if you need to!

### New features and gameplay options

- Support for Monochrome games: you can make your btiles use a single
  default attribute, and no memory will be used for btile attributes, making
  your level definitions around 15-20% smaller (sprites still keep their
  colors, don't worry!)

- New GAME_TIME concept: a global time counter that can be checked and acted
  upon in flow rules.

- Custom user data can be stored in global Game State, and accessed from
  code functions.

- Support for multiple trackers (not only Arkos), and introducing support
  for Vortex2!

- Single Use Blobs (SUBs): these are completely self contained code, besides
  your game, that can be loaded and run before your game is run, using the
  big buffers that are used during the game, but are free at loading time. 
  They can be used for intros, music, etc.  that is executed only once just
  after the game loads, but it's discarded afterwards. They can be
  compressed, which allows for much bigger intros!

### Enhancements, Fixes and Optimizations

- Logical lines in GDATA files can now be split into multiple text lines,
  just end them with '\' character and they will be concatenated and
  processed as a single line. Very convenient for readability!

- The hero speed can now be specified in fractional pixel increments, and
  can be changed during the game.  This allows gameplays where the hero
  speed depends on game factors: game time, health level, ownership of a
  given item, etc.  Also, the diagonal speed has been fixed so that it's the
  same as when it moves in just one direction

- Enemies can now be enabled/disabled by flow rules. This means the enemies
  can show or not depending on game conditions: game time, hero health
  level, having some specific inventory items...

- MAPGEN now generates all possible BTILE combinations, transformations, and
  subtiles, so that they do not need to be created by hand.  Also
  automatically and smartly coalesces small 1x1 BTILEs into bigger ones for
  optimizing the memory used by them.  This means you can now draw using
  your tilesets, and you can use any tile subset or transformacion (rotation
  and mirror), and MAPGEN will detect them and generate the BTILEs for you. 
  Just _draw your map_!

- The hero autofire capability can be enabled/disabled fro flow rules

- ISR configuration in 128K mode has been parameterized. Now you can specify
  the ISR vector and address and leave more low memory for bigger datasets at
  runtime!

- Banktool now calculates the optimal DATASET/CODESET layout in memory
  banks, accounting for all available free space in all banks (including the
  one used by RAGE1).  Now ALL (_all_) of the 128K memory can be used for
  games!  Everything is packed to the maximum!

- Add support for PATCH_SCREEN directive, and map and flow patching files,
  which allows adding content to an already existing SCREEN definition. 
  This makes it easy to automatically generate the screen GDATA
  configurations with MAPGEN, and patch them with items, custom btiles,
  enemies, rules, etc.

- A custom Makefile has been added to the game template: you can now add our
  own targets integrated with the regular RAGE1 ones.

- Parameters can now be passed at runtime to CALL_CUSTOM_FUNCTION checks and
  actions

- Some race conditions in critical interrupt and banking routines have been
  fixed. These were causing very rare hangs and resets.

### New tools

- New tileset mirror and rotating scripts

- New DSOPT optimizing tool for clustering screens which share the most BTILES
  and storing them in the same DATASET

- New ITEMGEN tool to quickly generate item definitions and dropoff
  mechanism rules as GDATA PATCH files.

- The old `make mem` target which reports the memory usage for the game has
  been extensively modified and now shows the exact state and usage for all
  banks and game sections

### Documentation

- WIP: The all wanted TUTORIAL is still in the works!  Sorry for moving this
  here from 0.5.0 release :-) Most probably this will come in the form of a
  series of videos (or posts) indicating the making-off process for Cesare.

## 0.5.1 (2023-03-18)

This was just a very small corrective release:

- Just some minor fixes related to Animated BTiles

## 0.5.0 (2022-12-11)

NEWS: RAGE1 is being used to develop the game "Cesare the Somnambule", by
Team Moritz! "Cesare" is a game based around the classic film "The cabinet of Dr.
Caligari", so stay tuned!

Plus, this RAGE1 version has _loads_ of new features for your adventure games!

### New Tools

- MAPGEN: a new tool that can directly use your complete game map in PNG
  format (all screens together!), and together with your BTILE files (also
  PNG) automatically generate the needed GDATA files with all the map
  definitions (tiles, items, hotzones, flow rules, etc.).

  It can even detect and generate the switching hotzones between screens, so
  that navigation of the hero around the map is fully automatic.  This means
  that you can go from drawing the map in a graphics editor to seeing your
  hero moving around in a single step!

  You can see MAPGEN example use with sample maps in
  [MAPGEN.md](doc/MAPGEN.md)!

- BTILEGEN: an auxiliary tool that creates your BTILE definitions from your
  PNG tile files and a small trivial metadata file (TILEDEF)

### New Features and Gameplay Options

- The game can now have a Loading Screen, just provide the image in .SCR or
  .PNG format and you are all done

- Support for using a custom character set in .CH8 format.  You can choose
  to replace the whole 96 chars (32-127), or just a range of them (e.g. 
  numbers and capitals) for less memory usage

- Support for adding arbitrary raw data as binary blobs: the data can be
  stored in raw form (ready to use) or ZX0-compressed, and accessed via a
  regular C byte array as needed

- Support for CRUMBS: a new type of item that can be grabbed by the hero
  multiple times (think the dots in PacMan, or the coins in Super Mario
  Bros)

- New configurable Damage Mode for the hero: you can select the "enemy
  touches you once and you die" model (Manic Miner), or the "enemy touches
  you once and you are invulnerable for a while, but the second time you're
  dead" model (Ghosts'n Globlins), or the "enemy touches you and your energy
  goes down until you die" model (Phantomas)...  your choice!

- New in-game timer and associated GAME_TIME checks for FLOW rules.  This
  allows for executing FLOW actions and make certain events happen depending
  on the elapsed time since the game was started (e.g.  Knight-Lore night
  and day).

- 128K music and sound effects are ready!  The almighty Arkos Tracker 2 has
  been integrated into RAGE1 - this allows your game to have an in-game
  soundtrack playing while the game is running, and also sound effects are
  supported!  Of course, your game needs to be compiled in 128 mode, but you
  already know that, right?

- New in-game event system: some events are generated internally by the game
  (e.g.  the hero was hit, a buller was shot, an enemy was killed...) and
  now you can configure a special FLOW rule table to react to them in an
  efficient way.  Since it is configured with normal FLOW rules, you get all
  the FLOW actions available to react to the events (play sounds, switch
  soundtracks, set screen flags, enable tiles, etc.).  As a test-drive, all
  sounds from demo games have been migrated to the new event system.  More
  info on the available events can be found in `doc/GAME-EVENTS.md`

- New HARMFUL btiles: decorations that kill you if you step over them (or
  take energy from you if using advanced Damage mode for your hero).

- New ANIMATED btiles: decorations can now also have animations, which are
  configured in the same way as sprite animations. Animated btiles go
  specially well with HARMFUL btiles, so that your player know that some
  background that moves may harm te hero!

- The hero shooting system is now optional!  You can design games where you
  don't need weapons, or where the weapon is acquired during the game.  You
  can even disable or enable it based in game conditions specified as usual
  FLOW rules.  Of course, if your game does not use weapons at all, a whole
  bunch of code is not included (thanks, conditional compilation!) and you
  have a lot more space for graphics, screens, rules, enemies, etc.

### Enhancements, Fixes and Optimizations

- The hero can now move diagonally!

- When using 128K mode, one of the non-contended memory banks has been
  reserved for engine code, so that we have additional 16K for features. 
  Some of the most heavy engine functions have been moved into the
  additional bank, leaving more low-memory free for home bank assets. This
  is transparent to the game developer.

- Add multiple test games (including `minimal`) for testing different
  features: we have reached the point where if all features are configured
  in a single test game, the game does not fit in memory :-)

- Bullets can now have different graphics depending on the direction they
  are shot.  If you shoot balls, this does not matter very much, but it
  makes a difference if you shoot knives!

- A very powerful data analyzer and deduplicator has been included with
  DATAGEN.  You, game developer, do not need any more to take care of where
  your repeated tiles are and manage them manually for efficiency.  Just
  define all your btiles and DATAGEN will compress them all and find
  repeated tiles and byte sequences so that the space used by them is
  minimized!

### Documentation

- Of course, all the previous features and tools have been thoroughly
  documented in the associated files (DATAGEN, MAPGEN, etc.)

## 0.4.0 (2021-09-01)

### New features

- Support for 48K/128K mode with just a single `ZX_TARGET` configuration
  parameter! Compiling for 128K is as easy as setting `ZX_TARGET` to 128.

  Compilation for 128K target makes full use of the spare 5 RAM banks with
  your game data and handles automatic bank switching.  Game screens and
  assets are compressed (ZX0 - Thanks Einar Saukas!  :-) ) and located in
  different datasets and paged in and out as needed during the game.

### Fixes and optimizations

- A huge rewrite was needed for supporting 128K build

- You can't optimize what you can't measure: new tools added to aid in
  spotting optimization opportunities and measuring the results of code
  refactoring

- Heavy code size optimizations: new packed tile type map which occupies 75%
  less memory than the original implementation, and several other
  refactorings that helped reduce global memory usage for the test game in
  around 15%.

- New internal framework for conditional feature compilation: only features
  that are used in your game should be compiled in the final binary.  For
  now, only flow rules, checks and actions are using this framework, but
  more features will use it in the future for still more savings.

- New tool and script for easier FUSE debugging

### Documentation

- Documented design of 48K/128K mode architecture in
  [BANKING-DESIGN.md](doc/BANKING-DESIGN.md), and updated
  [USAGE-OVERVIEW.md](doc/USAGE-OVERVIEW.md) with new instructions

- [DATAGEN](doc/DATAGEN.md) syntax updates for the new 128K mode and
  functionalities

- Updated [OPTIMIZATIONS.md](doc/OPTIMIZATIONS.md) with the new techniques
  and tips used during the heavy optimization work done in this release

- New document [FUSE-DEBUG.md](doc/FUSE-DEBUG.md) with details for better
  debugging with FUSE emulator

## 0.3.0 (2021-06-27)

### New features

- flowgen: enable setting/resetting flags for one screen from a different
  one

- tools: added new memmap.pl tool for better memory map output from game.map

- Makefile: made new-game target generate a really minimal game which you
  can start expanding right away without deleting anything


### Graphics

- hero: refactored sprite animation to single sprite with multiple sequences

- enemy: added dual animation sequence, changing when bouncing horizontally
  or vertically

### Fixes and optimizations

- game: remove game functions runtime checks, instead #defined them and
  removed game_config structure

- interrupts: optimized ISR code

- enemy: optimized animation and redrawing sequence

### Documentation

- doc: Addec RECIPES.md for commonly used game behaviours and how to do them
  with RAGE1

- doc: Added complete memory bank design, linking issues analysis and
  solution, and possible design for a paged minimal memory manager.  This is
  very important, it lays the way to games with fully working 128K RAM

## 0.2.0 (2021-04-27)

### New features

- Game scripting system: Flowgen tool, with dozens of checks and actions
  already defined, easily extensible

- Support for BeepFX sound effect definitions

- `SCREEN_DATA` Datagen directives for drawing a map screen with its tiles
  in text mode, similar to `PIXELS` directive for Tiles and Sprites (see
  `game_data/map/Screen03.gdata` for an example)

- Quickstart and WIndows installation instructions

### General

- Customizable game functions (menu, intro, game start, game loop, game end)

- Configurable screen areas (Game, Lives, Inventory, Debug)

### Graphics

- Sprites with multiple animation sequences

- Tiles can be hidden/shown dynamically

- `BACKGROUND` elements in screens, with `PROBABILITY`

- Datagen support for fully reading pixels _and_ attribute data from PNG
  files alone for sprites and tiles (added ZX-Spectrump GIMP palette for
  easier integration)

- Support for `HMIRROR` and `VMIRROR` directives in sprite defitions, so
  that you only need to draw animations once, then mirror them for different
  movement directions

### Fixes and optimizations

- Sprite drawing optimizations

- Differentiated between "enemy" code and "sprite" code (at last! :-)

## 0.1.0 (2020-12-12)

- Initial public release

- Basic game definition:
  - Datagen tool and GDATA data format
  - Tile, sprite, hero and game definition in GDATA format
  - Graphics data format defined by inline directives (`PIXELS`, `MASK`), or
  loaded from PNG files

- Basic game functionality:
  - Tile placement
  - Sprite movement
  - Collision detection
  - Shooting
  - Item grabbing
  - Global game loop and game state management

- Working but extremely simple test game

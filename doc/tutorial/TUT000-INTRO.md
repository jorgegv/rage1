_[Versión en español](es/TUT000-INTRO.md)_

# Introduction to RAGE1

The main goal of RAGE1 is to allow you to develop a game writing the least
possible code.  We all know that writing code is fun, but it is much less
fun to write the same code repeatedly.  This was the main reason for the
development of the engine: I started to write a game, and then I realized
that I could write multiple games with similar play mechanics but different
stories and plots, so I decided to refactor all common code in RAGE1.

The engine is written in C with some specific assembly parts.  You can
develop your game in C or ASM also, the engine will recognize both file
types and compile them correctly; you just need to put them in the correct
places.

For better optimization, the engine is not organized as a library but
instead as a body of code that is fully compiled along with your game, and
that configures itself with your game parameters.  Several tools and
Makefiles are included that process you game data files and generate the
proper C code and configuration files for the engine so that the final
result is your fully optimized game.

The main components of a RAGE1 game are:

- The RAGE1 engine: this is composed by several code folders, tools and
  build Makefiles that allow you to compile and run your game by just typing
  `make build && make run`

- Your game assets: these are all the customization items and elements that
  make your game: graphic tiles, enemy sprites, hero graphics, game map,
  behaviour rules and general game configuration

- Your custom game code: the engine has several hooks in critical places of
  the gameplay (e.g.  menu screen, intro, game loop, game over and end game
  screens, etc.) that call whatever code you need to run at those places

A RAGE1 game thus consists mainly of two directories: `game_data` and
`game_src`.  Those directories contain the elements mentioned above (assets
and code).

The third component (the RAGE1 engine) is used directly from its GIT
repository: clone the repo, create your game with `make new-game`, and you
are ready to compile it.  Each game gets its own copy of RAGE1 as a git
submodule, so the game pins the RAGE1 version it is built with.

## Target machines

RAGE1 builds games for these machines:

- The ZX Spectrum 48K (`PLATFORM zx48` in the game configuration)

- The ZX Spectrum 128K (`PLATFORM zx128`): the extra memory banks are used
  for game data, game code and music

- The Amstrad CPC 464 (`PLATFORM cpc464`, which also boots on a CPC 6128)
  and the CPC 6128 (`PLATFORM cpc6128`, which uses the extra memory banks
  as the 128K Spectrum does)

The engine, the game data files and most of the game code are the same for
all of them.  What changes from one machine to another (e.g. the graphics
mode and colours of the CPC) goes in a small per-platform directory inside
the game, which the build copies over the common files.  In this tutorial
we will first build our game for the 48K Spectrum, then move it to the 128K
Spectrum, and finally port it to the CPC (chapter 17).  The `PLATFORM`
setting is explained in [DATAGEN.md](../design/DATAGEN.md) (section "GAME_CONFIG
data"), and the CPC builds in [USAGE-OVERVIEW.md](../design/USAGE-OVERVIEW.md)
(section "Building for the Amstrad CPC").

## Sprite libraries: JSP and SP1

The sprites and the background tiles are drawn by a sprite library.  RAGE1
can use two of them, chosen with the `GFX_BACKEND` setting in the game
configuration:

- **JSP** ([JSP Sprite Library](https://github.com/jorgegv/jsp)), my own
  library, which uses the same algorithms as SP1 but with much smaller
  tables (6,080 bytes against SP1's 11,795 on the ZX), so your game gets
  more free memory.  It works on both the ZX Spectrum and the Amstrad CPC,
  so a JSP game can be ported to the CPC.  This is the library used in this
  tutorial: our game says `GFX_BACKEND JSP` in its configuration.

- **SP1**, the great sprite library by Alvin Albrecht that comes with
  z88dk, and the one RAGE1 was originally built on.  It is ZX Spectrum only.
  A ZX game that does not set `GFX_BACKEND` uses SP1.  You may want to
  choose it if your game will only run on the Spectrum and you already know
  SP1, or if you are working on an existing SP1 game; but you get less free
  memory and no CPC port.

See `GFX_BACKEND` in [DATAGEN.md](../design/DATAGEN.md) (section "GAME_CONFIG
data") for the setting, the [JSP comparison with
SP1](https://github.com/jorgegv/jsp/blob/main/doc/SP1-COMPARISON.md) for the
differences between the two libraries, and the [SP1
documentation](https://github.com/z88dk/z88dk/wiki/LIBRARY-SP1-Software-Sprites-(sp1.h))
in the z88dk wiki.

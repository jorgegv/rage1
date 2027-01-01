# RAGE1 ChangeLog

## Unreleased

- mapgen: the doors of `--auto-hotzones` are made where there are no obstacles, and only where
  the hero fits on both sides, so he does not appear in a wall any more.  **The doors of your map
  can change when you run mapgen again:**
  - A hole with decorations, items or crumbs in it has a door now, and so does one at the
    corner of a screen.  To have none, close it with an obstacle.
  - The black lines of a wall are not a hole any more.
  - A hole with an obstacle or a harmful BTILE just after it has no door that way, or a
    shorter one where only a part of the hole is free.  A warning says where the hero can
    reach a hole that has no door.
- mapgen: `--auto-hotzone-bgcolor` has no default now: without it, the holes can be of any colour.
  `--auto-hotzone-width` must be 5 or more, as the hero is not over a narrower hotzone.
- mapgen: a warning for the doors that you draw, if the hero cannot fire them or if they can
  take him through a wall or to an obstacle.
- mapgen and btilegen: `--cpc-colors`, for maps and tilesets drawn in the 27 colours of the CPC, with
  any number of them in a cell.  The BTILEs are written with `CPC_PNG_DATA`, so a map can be made for
  `CPC_MODE` `0` too.  Rotated and mirrored graphics must be in a tileset.

## 0.8.0 (2027-01-01)

datagen checks much more now, so many games need a change in their `.gdata` files.  Most
changes only take out things that never did anything.

Two changes give no error, so look for them in your game:

- The transparent pixels of a PNG are read as black by all the tools, whatever colour the
  editor keeps under them.  In a sprite, paint them with the `MASKCOLOR`, also if that is the
  transparent colour of the PNG, which worked before: now they are solid.
- ZX with JSP: a sprite with `COLOR INK_BLACK` is now black, as with SP1.  Before, it kept the
  ink of each cell.  Give it another colour if you do not want that.

The others stop the build, with a message that says what is wrong, nearly always with the
file and the line.  What you may have to change:

- The rules of the events are written with `WHEN GAME_EVENT <event>`, without `SCREEN`.
  `SCREEN __EVENTS__` is an error, which gives the new line.  To convert a rule, take out
  `SCREEN __EVENTS__`, and its `WHEN` if it has one (it was ignored), and then:
  - One event: `CHECK GAME_EVENT_HAPPENED E_HERO_DIED` becomes `WHEN GAME_EVENT E_HERO_DIED`.
  - Any of several: `CHECK GAME_EVENT_HAPPENED E_ITEM_WAS_GRABBED|E_CRUMB_WAS_GRABBED` becomes
    `WHEN GAME_EVENT E_ITEM_WAS_GRABBED E_CRUMB_WAS_GRABBED`, with blanks.
  - No such check: add `WHEN GAME_EVENT ANY`.
  - Two of those checks, for two events in the same turn: the first goes to the `WHEN`, and
    the second stays as a `CHECK`.
  - The other `CHECK` lines stay as they are.  If the event is not the first check and the
    order matters, or it is an expression such as `(1<<6)`, write `WHEN GAME_EVENT ANY` and
    leave all the checks.
- `GAME_EVENT_HAPPENED` in the rule of a screen was never true, and is an error.  So are
  `HERO_OVER_HOTZONE` and `ENABLE_`/`DISABLE_` of a hotzone, a BTile or an enemy in an event
  rule: set a user flag there, and check it in a rule of the screen.
- `ACTIVE` and `CAN_CHANGE_STATE` go together in an `OBSTACLE`, `DECORATION`, `HARMFUL` or
  `HOTZONE`: both or none.  From a line with only `ACTIVE=1`, take it out: always active
  is the default.  To one with only `ACTIVE=0`, add `CAN_CHANGE_STATE=1`.
  `ACTIVE=0 CAN_CHANGE_STATE=0` is an error too, as nothing could ever make it active.
  `ENEMY` does not change: it can always change state, and has only `ACTIVE`.  MAPGEN
  writes none in its hotzones and items: run it again if you keep its output in your game.
- An argument that does not exist, or that is misspelt, is an error, and also a needed one
  that is missing, a number out of range and a flag that is not 0 or 1.  These were never
  used, so take them out:
  - `FILE` and `PARAM` in `GAME_FUNCTION`; `FILE` in `CRUMB_TYPE`; `HERO` in `GAME_CONFIG`.
  - `ATTR` and `BGCOLOR` in a sprite.
  - `ANIMATION_SEQUENCE` and `CAN_CHANGE_STATE` in `ENEMY`.
  - `TYPE` in `HOTZONE`, `OBSTACLE`, `DECORATION` and `HARMFUL`.
  - `ACTIVE`, `CAN_CHANGE_STATE` and `ITEM_ID` in `ITEM`.
- A sprite takes `HMIRROR` and `VMIRROR`, and a BTile `PNG_HMIRROR` and `PNG_VMIRROR`: the
  names of the other are errors.  A `HOTZONE` takes `ROW` or `Y`, `COL` or `X`, `WIDTH` or
  `PIX_WIDTH`, `HEIGHT` or `PIX_HEIGHT`, not both.
- Blanks round the `=`, or round the `|` of an argument, are an error:
  `GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK`.
- A `CHECK` or a `DO` without its value, or with one where it takes none, is an error, and so
  is a name that does not exist: a game or loop flag, an event, an item, a sound, a song.
- Every game needs `GAME_AREA`, `SCREEN INITIAL`, `DEFAULT_BG_ATTR` and a hero, and on the
  CPC 6128 each `SCREEN` needs its `DATASET`.
- Errors in positions: an area or the limits of an enemy the wrong way round; an element
  out of the screen; the start of the hero, or the end of a warp, out of the `GAME_AREA`;
  a `BACKGROUND` that is not whole in it.  An element that is on the screen with nothing in
  the `GAME_AREA` gives only a warning.
- Other errors: frames and sequences that do not exist; a misspelt colour; a `FGCOLOR` or
  `MASKCOLOR` of `PNG_DATA` and `PNG_MASK` that is not one of the ZX; a piece of a PNG that
  does not fit in it; more than 16 types of crumb, 255 screens, or 255 hotzones in a screen;
  two elements of a screen with the same name, if a rule uses it; on the ZX, a hotzone or the
  limit of an enemy past pixel 255; an Arkos song in `.asm` without `_tracker_song_<NAME>`.
- The numbers of `CODESET` go in order from 0.  With a gap, the game hung.  A codeset
  with only `BINARY_DATA` works, in any position.
- The same function in a `CHECK CALL_CUSTOM_FUNCTION` and in a `DO` is an error.  So are
  `FX_CHANNEL` without a `TRACKER_FXTABLE`, and a `TRACKER` without songs.
- In patches: `PLATFORM` or `ZX_TARGET` in a `PATCH_GAME_CONFIG` is an error, as it never
  chose the machine: use `make build PLATFORM=<platform>`.  A `NAME` in a `PATCH_SCREEN` or
  `PATCH_BTILE` that is not the one of the patched element is an error too.
- `CPC_COLOR_MAP` is one line of `GAME_CONFIG`, and the `BEGIN_CPC_COLOR_MAP` ...
  `END_CPC_COLOR_MAP` block is gone.  Instead of a line `RED FW=6` inside the block, write
  `CPC_COLOR_MAP RED=6`.  A line can have several colours (`CPC_COLOR_MAP RED=6
  BRIGHT_RED=15`), and there can be several lines.  A ZX build ignores it, without the
  warning that the block gave.
- `tools.arkos.dir`, where Arkos Tracker is installed, has no default: a game with `.aks`
  files must set it in its `rage1-config.yml`.
- `F_LOOP_ITEM_GRABBED` is gone, as nothing set it: use the event `E_ITEM_WAS_GRABBED`.  In
  the code of a game, the error is one of the C compiler.

New in the `.gdata` files:

- `IN_GAME_SONG` is optional in `TRACKER`: without it no music starts with the game, and
  your rules or your code start it.
- `DO CALL_CUSTOM_FUNCTION` works without `PARAM`, and `BULLET INITIALLY_ENABLED=1` without a
  `WEAPON_ITEM`.  `BINARY_DATA` can have only `OFFSET` or only `SIZE`.
- The numbers of the arguments can be hexadecimal (`ROW=0x10`, `ROW=$10`), except `CODESET`,
  and `PEN` and `FW` in `CPC_SET_INK`.
- `LOADING_SCREEN` and `SINGLE_USE_BLOB` work in a `PATCH_GAME_CONFIG`, in any file of
  `game_config/`, and in lines cut with `\`; `GFX_BACKEND`, `SCREEN_STORE` and `PLATFORM` in cut
  lines too.  `BULLET` and `DAMAGE_MODE` in a `PATCH_HERO` work as in the file of the hero,
  and `TRACKER_SELECT_SONG` finds the songs of a patch.
- CPC 6128: when banks 5, 6 and 7 are full, the datasets go also in what the engine and the
  music leave free in bank 4: up to some 60,000 bytes of packed datasets without music,
  instead of 49,152.
- `game_data.h` has all that the `CALL_CODESET_FUNCTION_...()` macros need.  It declares the
  functions `TYPE=CUSTOM` as `void f( void )`, the form that the documentation gives.

MAPGEN and the other tools:

- The screens of a map can have up to 80x25 cells, for the CPC.  The limit was 32x24.
- A hotzone that you draw beside a BTile with pixels of the same colour has the size that you
  drew.  If you corrected one by hand, run MAPGEN again and take your correction out.
- MAPGEN stops, with a message, where it misread its input: a line of the `.mapdef` that does
  not begin with the row and the column, or with a word without `=` (`title=The_Hall`, with
  `_` for each blank); two screens with the same `name`; a colour of hotzone that is not one
  of the 15 of the ZX; no image of the map; a drawn hotzone smaller than 4x4 pixels.
- MAPGEN warns about the BTiles that have cells all of the colour of the hotzones, and about
  each hotzone that it leaves out because one of its screens has no BTiles.  The check map
  has the borders of all the screens.
- itemgen stops if a position or a size is not an integer.
- `tileset-rotate.sh` turns the PNG the way the option says, `-r` to the right and `-l` to the
  left, as it does with the `.tiledef`: it turned it the other way.  It and
  `tileset-mirror.sh` keep the transparency.
- `make debug` works in a game, with its own `debug_script.cfg` or that of RAGE1.  If your
  `Makefile.custom` has a `debug:` target, make uses yours, with a warning.
- `make` alone shows the help, with all the targets, as `make help`, and `build.log` has the
  errors too.  `env.sh` no longer sets `EDITOR`.

Fixed in the engine:

- ZX 48 and CPC 464: the hero could lose a life as soon as a second game started, if an enemy
  of the first screen had been left over his start position.
- CPC: a bullet no longer hits, wherever it is, an enemy that has no position yet.
- A bullet that is removed with a redraw pending no longer stays on the screen.  It could only
  happen in games that move the bullets themselves.

The documentation has a new layout:

- There is a manual, in `doc/manual`: a guide to all the parts of a game, with examples and
  a reference of all the directives, in English and Spanish.  It is now the only description
  of the `.gdata` files, the events, MAPGEN and the build, and shows how to draw a map with
  Tiled.
- The design documents, `DATAGEN.md` among them, are now in `doc/design`, with only the
  internals of the engine and the tools, and those that no longer apply in `doc/obsolete`.
  Links to the old places have to change.

## 0.7.6 (2026-12-30)

The names of the files that a build makes change, and some games need one line in their
`GAME_CONFIG` (the first two points).  The tapes and discs that a game already had come out
with the same bytes.  JSP and the Docker images are the same.

- The files have the platform in their name: `game.tap` is now `game-zx48.tap` or
  `game-zx128.tap`, `game.dsk` is `game-cpc464.dsk` or `game-cpc6128.dsk`, and `game.cdt`
  is `game-cpc464.cdt` or `game-cpc6128.cdt`.  Scripts that use the old names have to
  change, and also the `Makefile.custom` and the `.gitignore` of a game that has them.
  `game.cpc` is not copied to the game directory any more.  Old files stay there: remove
  them by hand.
- `BIN_TARGET` in `GAME_CONFIG` says which files a build makes (#532; `doc/design/BIN-TARGETS.md`
  is a new guide).  Without it the build makes one file: a tape on the ZX 48, the ZX 128
  and the CPC 464, and a disc on the CPC 6128.  A CPC game that needs both, as builds made
  them up to now, has to say `BIN_TARGET dsk,cdt`.  `make run` starts the first one of the
  list: the tape, in a CPC 464 game that does not say it.
- New files for the Spectrum games:
  - `nex`, for the ZX 48 and the ZX 128: a program for the ZX Spectrum Next.
  - `p3dsk`, for the ZX 128: a disc for the Spectrum +3 with regular files, read by +3DOS.
  - `vtdsk`, for the ZX 128: a disc for the Spectrum +3 without files, read by tracks with
    a loader of its own.
  They have all the game, with its loading screen and its SUBs, and nothing changes in the
  game's data or code.  They are tested in emulators, not on the real machines.

## 0.7.5 (2026-12-29)

A game made with RAGE1 0.7.4 needs no change, and its bytes are the same.  JSP and the
Docker images are the same.

- A game can let the player choose its colours, for example in the menu, on the ZX and on
  the CPC.  `doc/design/COLOUR-THEMES.md` is a new guide, step by step, and `games/colour_themes`
  an example of it for the ZX 48 and the CPC 6128.  There are two new tools for it, below.
- `COLOR MODE=FULL RUNTIME_MONO=1`, on the ZX: the game can draw all the scenery in one
  attribute, that it writes in `game_state.default_mono_attr`, or, with 0, each cell in its
  own, and change it while it runs.  It takes 6 to 14 bytes of the program, only in the games
  that have it.
- `GAME_FUNCTION TYPE=USER_CELLS_LOADED`, on the ZX 128 and the CPC 6128 with `SCREEN_STORE
  CELLMAP`: a function of the game that is called when the cells of a screen are in low
  memory and not yet drawn, and can change them, all or some, for example from one pen of
  the CPC to another.  Three new functions in `rage1/cell_map.h` find the cells.  It takes
  96 to 105 bytes of the program and what the function takes, only in the games that have it.
- An `ENEMY` without `COLOR` stops the build with an error that says its name and its screen.
  It was already mandatory, but the error was one of the C compiler.
- `doc/design/DATAGEN.md`, packed songs: to go on with the same game after a song in the memory of
  the datasets also call `map_draw_screen()`, and only in a screen without enemies; with
  `SCREEN_STORE CELLMAP` a song must end below the cells of the screen.

## 0.7.4 (2026-12-28)

A game made with RAGE1 0.7.3 needs no change.  JSP and the Docker images are the same.

- The cells of the cell maps, on the ZX 128 and the CPC 6128, are packed with the algorithm
  that takes the least of three: Jigsaw, the Greedy, that now stores each cell in the
  form (upside down, mirrored) that overlaps best, and a new one, the Chain, that stores of
  each cell only the bytes that are not as in a cell that is nearly the same.  In Cesare
  they go from 15,756 bytes to 11,809 in 4 colours (CPC 6128), and from 7,787 to 6,759 on
  the ZX 128.  There is nothing to choose.  The Chain is selected only if it saves more
  than its code, 60 to 90 bytes of the program: a game with `SCREEN_STORE CELLMAP` needs them
  free there.  With it a screen takes a little longer to be drawn (`doc/design/SCREEN-STORE.md`).
- The build says what each packing algorithm takes and which one it selected, for the cell
  maps, for each dataset and for the block of shared cells, that now tries Jigsaw too, and a
  line for all the game, that `make mem` repeats (`doc/design/BTILE-DATA-DEDUPE.md`).  The bytes of
  a game without `SCREEN_STORE CELLMAP` do not change for this, unless Jigsaw wins in its
  block of shared cells.
- The BTILEs of a dataset, and those of the program, share their pointers to cells: the
  array of a BTILE that is inside the one of another, or that starts with the end of
  another, is not stored again (`doc/design/BTILE-DATA-DEDUPE.md`).  It is done in all the games,
  and nothing changes in the game's data or code.  In Cesare for the ZX 128 the datasets go
  from 52,166 to 51,496 bytes in the banks, and the largest one, unpacked, from 10,086 to
  9,844.  The build and `make mem` say what the pointers take.  In the generated C there is
  no `btile_<name>_frame_<n>_tiles` any more, but one array, `btile_tiles`, for all: a tool
  that reads those names has to change.

## 0.7.3 (2026-12-27)

A game made with RAGE1 0.7.2 needs no change, except if it has the block of BTile
cells shared by the datasets: its setting moves from `rage1-config.yml` to the
`GAME_CONFIG` (the last point below).  JSP and the Docker images are the same.

- The scenery of the screens can be stored as cell maps, with `SCREEN_STORE CELLMAP` in
  `GAME_CONFIG`, on every platform (#530): a packed grid of cell numbers for each screen, and
  each different cell of the game stored once (on the ZX 128 and the CPC 6128 also if it is
  another one upside down or mirrored).  It is for games with many screens and many
  different cells.  Nothing else changes in the game's data or code.  `SCREEN_STORE BTILE`,
  the default, stores them as always.  `doc/design/SCREEN-STORE.md` is the guide to choose, and to
  make a game fit; `doc/design/CELL-MAPS.md` explains how it works.
- When the screens or the program do not fit, the build says by how many bytes, and names
  the other `SCREEN_STORE` when it may help (#530).
- The block of BTile cells shared by the datasets (#516) is turned on with a line of the
  `GAME_CONFIG`, `SHARED_BTILE_CELLS ENABLED=1 SIZE=2048`, and not in `rage1-config.yml`.
  The build works out where the block goes, on the ZX 128 and on the CPC 6128, and where
  the dataset buffer of the CPC 6128 starts.  Without the line there is no block, as
  before.  **A game that has the block needs a change**: the build stops at the old keys
  and says which line to write.  Take `shared_btile_cells_size` and
  `shared_btile_cells_base` out of the `rage1-config.yml` of the game, and
  `banked_dataset_base` too if it was there only to leave room for the block; if nothing
  is left, delete the file.  Then write the line with the same size in the `GAME_CONFIG`,
  or in a `PATCH_GAME_CONFIG` of the overlay of that machine if the game is for more than
  one.  With the block at the place that the documentation gave, the program is the same,
  byte by byte (`doc/design/SHARED-BTILE-CELLS.md`).

## 0.7.2 (2026-12-26)

A game made with RAGE1 0.7.1 needs no change, except in these cases, all on the
ZX (each is explained below):

- it uses `GFX_BACKEND JSP` and calls `malloc()`: it no longer links;
- 128K: a CODESET calls through a pointer one of the engine functions that are
  now linked from a library: it must check that the function is below `0xC000`,
  since the build does not;
- 128K: a CODESET has JSP code in it: the build stops.

After moving the `rage1/` submodule, run
`git -C rage1 submodule update --init --recursive`: JSP changes to 0.7.0.  The
program is smaller, by 1.4 to 1.9 KB in the games measured (#527, first below),
and more with JSP.  The Docker images are those of 0.7.0.

- The program has only the JSP functions and the optional engine functions that
  the game calls (#527): they are linked from a library, and not whole as the
  rest of the engine (`doc/design/OPTIMIZATIONS.md`, "Optional functions in files of
  their own").  Nothing changes in the game's data or code.  With the same JSP,
  in bytes:

  | Game | Platform | Before | Now | Less |
  |---|---|---|---|---|
  | `default_jsp` | CPC 6128 | 24,737 | 22,773 | 1,964 |
  | `minimal_jsp` | ZX 48K | 17,125 | 15,414 | 1,711 |
  | `minimal_jsp` | CPC 464 | 19,773 | 18,104 | 1,669 |
  | `minimal_jsp_cpc_mode1` | CPC 464 | 19,870 | 18,362 | 1,508 |
  | `minimal` (SP1) | ZX 48K | 16,578 | 15,076 | 1,502 |
  | `default_jsp` | ZX 128K | 20,425 | 18,987 | 1,438 |

  On the ZX 128K these functions are at the end of the program, so in a big game
  they may be above `0xC000`: a CODESET that calls one through a pointer must
  check where it is (`doc/design/CODESET-DESIGN.md`).
- The datasets are smaller in all: datagen overlaps the cells of the BTiles almost as
  much as is possible (`doc/design/BTILE-DATA-DEDUPE.md`).  Nothing changes in the
  game's data or code.  A game of 56 screens gets 1.1 KB of the banks of the ZX
  128K.
- CPC 6128: the cells in the block shared by the datasets
  (`shared_btile_cells_size`) overlap too, so more of them fit in it: 302 of 8
  bytes, and not 256, in 2,048 bytes in that same game, whose datasets are 0.7 KB
  smaller, packed.
- ZX 128K: optionally, the BTile cells that several datasets use are stored once,
  in a block of RAM between the program and the data of the sprite library, as on
  the CPC 6128: `shared_btile_cells_size` in `memory_map.zx128` of
  `rage1-config.yml`, 0 by default.  A game of 56 screens gets 8.2 KB of its
  banks for a block of 4.3 KB
  (`doc/design/SHARED-BTILE-CELLS.md`, "On the ZX Spectrum 128K").
- CPC, `CPC_MODE 1_MONO` with a `CPC_PALETTE`: `CPC_SPRITE_SECOND_PEN 1` in
  `GAME_CONFIG` gives the sprites a second pen, one for all of them, so that each
  sprite has three colours.  Off by default.
- CPC: the disc loads much faster.  Its sectors are now in the order of the
  CPC's own discs, each track shifted two places from the one before it
  (`tools/dsk-interleave.pl`; the shift is ours), so that AMSDOS does not lose
  a turn of the disc in each one, and the motor stays on between files.  A
  cpc6128 game of 119K goes from 75 to 25 seconds in MAME, which models the
  disc turning (`doc/design/CPC-LOADERS.md`).  In an emulator that does not, only the
  motor counts: about 8 seconds less.
- CPC: the disc has no empty files.  After a file that takes 16 blocks of 1K (or 32, 48...), as a
  full bank, the directory had an entry with no name, which `CAT` showed as 0K.
- JSP changes to 0.7.0, which has the second pen of the CPC sprites
  (`external/jsp/doc/CPC-MONO-PENS.md`).  It leaves out the code of the sprites
  without a mask (LOAD1), which RAGE1 does not use: with `GFX_BACKEND JSP` the
  program is 584 bytes smaller on the ZX, and on the CPC 712 in `CPC_MODE
  1_IMASK`, 755 in `1` and 790 in `1_MONO` (the other modes were not measured).
  After moving the `rage1/` submodule, run
  `git -C rage1 submodule update --init --recursive`.
- ZX, games with `GFX_BACKEND JSP`: no heap, since only SP1 takes its sprites
  from it.  On the 128K the datasets can be as big as the whole buffer (9,472
  bytes with the default addresses); on the 48K the program is about 1 KB
  smaller, or more, by the number of sprites.  A JSP game that calls `malloc()`
  no longer links, as on the CPC.  SP1 games do not change.
- ZX 128K, games with `GFX_BACKEND JSP`: JSP's C variables are at the end of the
  program and not below `0xC000`, where the engine and the game's data get
  their room, 0.7 KB in a game of 8 sprites (`doc/design/MEMORY-MAP.md`).
- ZX 128K: the build also stops if a CODESET or the banked code has JSP code in
  it, and not only SP1's (`doc/design/CODESET-DESIGN.md`).

## 0.7.1 (2026-12-25)

A game made with RAGE1 0.7.0 needs no change, unless it has its own
`rage1-config.yml`: 0.7.0 ignored it, now it counts, and a full copy stops the
build (#512, below).  After moving the `rage1/` submodule, run
`git -C rage1 submodule update --init --recursive`: JSP changes to 0.5.1.  The
program takes about 0.2 KB more on the ZX and up to 0.2 KB on the CPC, and
rooms with several enemies run a little faster (#522, #523): check a game that
is short of memory or whose speed is finely tuned.  The Docker images are those
of 0.7.0.

- A game can change values of `etc/rage1-config.yml` with its own
  `rage1-config.yml`, which has only the keys it changes.  A full copy left
  from an old game schema now stops the build: see `doc/design/USAGE-OVERVIEW.md`,
  "Changing the engine configuration for one game" (#512).
- Vortex2 songs sound on the CPC as on the ZX: tone slides, vibrato, sample
  tone offsets, noise and hardware envelopes are now scaled to the CPC's 1 MHz
  AY, as the notes already were (#513).
- CPC 6128: the program is ZX0-packed in `GAME` (and in the `MAIN` of a game
  with a loading screen) and the boot stage unpacks it.  The disc and the
  tape load less, and the SUBs have more room while they load (#515).
- `CPC_ROM_FONT 0` in `GAME_CONFIG` leaves the copy of the CPC's ROM font
  out of the program, for games that do not use it (#518).
- `TRACKER_SONG` accepts an `ADDRESS` on `zx128` and `cpc6128`: the Vortex2
  song is kept packed with ZX0 and unpacked there when it is selected (#517).
- CPC, `CPC_MODE 1_MONO`: with a `CPC_PALETTE` each sprite is drawn in pen
  1, 2 or 3, by its `COLOR`, on a one-colour map (#514).
- CPC, `CPC_MODE 1_MONO`: `CPC_FAST_SPRITES 1` in `GAME_CONFIG` draws the
  moving sprites in about a third less time, and two that touch each other in
  about a fifth less, in the frames where no tile or text changes anywhere on
  the screen, for 1.6 to 2.3 KB of program and a slower full screen redraw.  Off
  by default (#521).
- CPC: the pause key ends the pause too; a paused game never resumed (#520).
- CPC 6128: optionally, the BTile cells that several datasets use are stored
  once, in a block of low RAM, and not in each dataset:
  `shared_btile_cells_size` in `rage1-config.yml`, 0 by default (#516,
  `doc/design/SHARED-BTILE-CELLS.md`).
- The game loop is shorter with enemies on the screen: they are walked with
  pointers, and the sprite of each one is fetched only when it moves or when
  the delay of its frame ends, not in every loop; one whose sprite has a
  single frame is still fetched in every loop (#522).
- The game loop is shorter with enemies and hot zones on the screen: the
  hero's collision checks do less work, and the bullets are not checked
  when none is in the air (#523).
- `ENEMY_FRAME_ON_MOVE 1` in `GAME_CONFIG`: an enemy that moves shows its
  new frame with its next move, so that it is drawn once and not twice.  Off
  by default (#524, `doc/design/DATAGEN.md`).

## 0.7.0 (2026-12-23)

RAGE1 is now multiplatform: the same game builds for the ZX Spectrum (48K,
128K) and the **Amstrad CPC** (464/664, 6128).  Sprites can be drawn with
**JSP** as well as SP1, and there is a complete **tutorial**.

### Upgrading a game made with RAGE1 0.6.0

- Install **Z88DK 2.5** (#271); earlier versions no longer build RAGE1.
- New build schema (#287): the game carries RAGE1 as a git submodule in
  `rage1/`, and its `Makefile` is two lines, `RAGE1DIR ?= rage1` and
  `include $(RAGE1DIR)/Makefile.game`.  `RAGE1_TAG`, `rage1-clone` and
  `rage1-checkout` are gone.  Steps: `doc/design/USAGE-OVERVIEW.md`, "Migrating a
  game created with an older RAGE1".
- Clone RAGE1 with `--recursive`: JSP is the submodule `external/jsp` (#308).
- Remove `#include "rage1/sp1engine.h"` from game sources: the header is
  gone.
- datagen now stops on mistakes it used to accept: no `PLATFORM` or
  `ZX_TARGET`, undefined or duplicate names, unclosed `BEGIN_` blocks,
  unknown flow rule names, more than 16 items, a 128K screen without a
  numeric `DATASET`, bad `CODESET`s (#177, #184-186, #228, #241, #278,
  #285, #296).  A 48K build fails when the program overlaps the sprite
  library's data (#386).
- `make run` uses JNext; FUSE is `make run-fuse` (#471).  ZX games start
  with the keyboard selected (#404).
- Old spellings still work: `ZX_TARGET` (now `PLATFORM`) and `make
  build48`/`build128`.

### New

- **Amstrad CPC** (#120, #420): `PLATFORM cpc464|cpc6128`, per-platform
  overlays with `PATCH_*` directives, disc and tape images, `CPC_MODE` 0,
  1 and 2 with palette and colour maps, AY sound effects and music, two
  joysticks, SUBs, and a portable API for game code (#356).  Needs `2cdt`;
  runs in Caprice32.  See `doc/design/USAGE-OVERVIEW.md` and
  `doc/design/CPC-MEMORY-MAP.md`.
- **JSP** sprite library: `GFX_BACKEND JSP`, on ZX and CPC (#303, #313).
- **Tutorial** (#54): 18 chapters in English and Spanish, with the example
  game `games/tutorial`.
- Tracker music on a 48K ZX with an AY interface (#107); `MAX_LIVES`
  (#175); portable colour tokens; `RAGE1_OUT_DIR` for parallel builds
  (#168); Arkos 2 player now from Z88DK (#398).
- More free memory for 48K JSP games and the CPC 464 (#455, #456, #457,
  #459), and a faster engine (#89, #449, #450).
- Test suite (`make test`, #123), which found and fixed dozens of engine
  and tool bugs; Docker build image per version (#105).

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
  [MAPGEN.md](doc/design/MAPGEN.md)!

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
  info on the available events can be found in `doc/design/GAME-EVENTS.md`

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
  [BANKING-DESIGN.md](doc/design/BANKING-DESIGN.md), and updated
  [USAGE-OVERVIEW.md](doc/design/USAGE-OVERVIEW.md) with new instructions

- [DATAGEN](doc/design/DATAGEN.md) syntax updates for the new 128K mode and
  functionalities

- Updated [OPTIMIZATIONS.md](doc/design/OPTIMIZATIONS.md) with the new techniques
  and tips used during the heavy optimization work done in this release

- New document [FUSE-DEBUG.md](doc/design/FUSE-DEBUG.md) with details for better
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

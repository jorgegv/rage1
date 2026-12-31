# DATAGEN

`tools/datagen.pl` reads the `.gdata` files of a game and generates the C code, the headers
and the binary files that are compiled with the engine.

The language of the `.gdata` files is described in the [manual](../manual/README.md), and only
there. This document has what you do not need to make a game: how some directives work
inside, and why they are as they are.

## Where each block is described

| In the `.gdata` files | Manual |
|---|---|
| Syntax, names, numbers, colours, patches, overlays, errors | [The GDATA files](../manual/03-GDATA-FILES.md) |
| `GAME_CONFIG`: `NAME`, `PLATFORM`, `ZX_TARGET`, `SCREEN`, `GFX_BACKEND`, the `*_AREA`, `DEFAULT_BG_ATTR`, `CUSTOM_CHARSET`, `LOADING_SCREEN`, `ENEMY_FRAME_ON_MOVE` | [The game configuration](../manual/04-GAME-CONFIG.md) |
| `GAME_CONFIG`: `COLOR` | [Colour](../manual/14-COLOUR.md) |
| `GAME_CONFIG`: `CPC_*`, except `CPC_SOUND_MAP` | [The Amstrad CPC](../manual/17-CPC.md) |
| `GAME_CONFIG`: `SOUND`, `CPC_SOUND_MAP`, `TRACKER`, `TRACKER_SONG`, `TRACKER_FXTABLE` | [Sound and music](../manual/13-SOUND.md) |
| `GAME_CONFIG`: `GAME_FUNCTION`, `CUSTOM_STATE_DATA` | [Your own code](../manual/12-GAME-FUNCTIONS.md) |
| `GAME_CONFIG`: `CRUMB_TYPE` | [Items and crumbs](../manual/10-ITEMS.md) |
| `GAME_CONFIG`: `BINARY_DATA`, `SINGLE_USE_BLOB`, `SCREEN_STORE`, `SHARED_BTILE_CELLS`; datasets and codesets | [Memory](../manual/16-MEMORY.md) |
| `GAME_CONFIG`: `BIN_TARGET` | [Building](../manual/18-BUILDING.md) |
| `BTILE` | [BTiles](../manual/05-BTILES.md) |
| `SPRITE` | [Sprites](../manual/06-SPRITES.md) |
| `SCREEN` | [Screens](../manual/07-SCREENS.md); `ENEMY` in [Enemies](../manual/09-ENEMIES.md), `ITEM` and `CRUMB` in [Items and crumbs](../manual/10-ITEMS.md) |
| `HERO` | [The hero](../manual/08-HERO.md) |
| `RULE`: moments, checks, actions, events | [Rules](../manual/11-RULES.md) |
| Everything, in tables | [All the directives](../manual/19-REFERENCE.md) |

## Arguments of the directives

`lib/RAGE/Datagen/Arguments.pm` has one table, `%ARGUMENTS`, with the arguments that each
directive takes, and one function, `parse_arguments()`, that splits the line and checks it
(#535). The parser of each block and the compiler of the rules call it, so all the directives
give the same messages:

    <DIRECTIVE>: <file>, line <n>: unknown argument X; missing Y argument. <DIRECTIVE> needs ..., and can have ...

The key of the table is `<block> <directive>`, `CHECK <name>` or `DO <name>`. A patch has the
entries of its block. This is a line of it:

    'SCREEN BACKGROUND' => 'BTILE!=word ROW!=0..255 COL!=0..255 WIDTH!=1..255 HEIGHT!=1..255 PROBABILITY=0..255',

- It is a list of `<name>=<kind>`. A `!` after the name says that the argument is needed, and
  `ROW/Y!=...` that exactly one of the two is.
- `'=<kind>'` alone is for a directive that takes one value without a name (`DO SET_USER_FLAG
  1`), `''` for one that takes nothing, and `'*'` for `SOUND` and `CPC_SOUND_MAP`, whose
  arguments are the names of events that the game chooses.
- The kinds are described above the table: a range (`0..255`), a list of words (`MONO|FULL`), a
  name of `%KINDS`, `attr` or `colours`, `events` (those of `WHEN GAME_EVENT`), and `~255`, for what goes to the C source as it is: a
  number, a constant or an expression, where only a plain number can be checked.

**To add an argument** to a directive, add it to its line of the table: `parse_arguments()`
returns it, in lower case, in the hash that the code of the directive already has, or leaves it
out if the line does not have it. For a new directive, add a line, and call `parse_arguments(
'<block> <directive>', $text, "$file, line $line" )` in the parser. For a new `CHECK` or `DO`,
see also `FlowRules.pm`. Then add it to the manual (its chapter and [All the
directives](../manual/19-REFERENCE.md), in both languages), and a case to
`tests/tools/T-datagen-39.t`.

The directives that take a value that is not a list of `<name>=<value>`, such as `ROWS`,
`DATASET` of a screen or `CPC_PALETTE`, are not in the table: the regular expression of each
one checks it.

## The other checks

What cannot be checked in one line is checked in two places (#536):

- **When a block ends**: `check_block()` in `Parser.pm` calls the function that validates and
  compiles the block, and puts the file and the first line of the block before the messages
  that have none.
- **When all is read**: `run_consistency_checks()` in `Validate.pm`, for what depends on
  several blocks. It reports all the errors, not only the first one. Each thing keeps in
  `where` the file and the line that made it.

**Positions** (`check_positions_are_valid()`): a position must be on the screen of the machine,
with its `CPC_MODE` and `CPC_SCREEN_POSITION`. A hotzone, and the box where an enemy moves, only
have to begin on it: there are games where they end past it, and that works. Each number has its
limit in the table of arguments (639 for an X, 255 for a Y, 640 for `WIDTH` and `PIX_WIDTH`, 255
for `HEIGHT` and `PIX_HEIGHT`), and on the ZX they can't end past 255 either, what a `pos_int_t`
holds there. If nothing of a BTile, item, crumb,
hotzone or enemy is in the `GAME_AREA`, there is only a warning, which is not counted as an
error: the engine doesn't draw it, but a rule can give an item that is there. The start of the
hero, and the place where a warp puts him, must be in the area in each of the two directions. A
`BACKGROUND` must be whole in it, because it is not cut.

**Names in the rules** (`check_names()` in `FlowRules.pm`): a flag of the game, an event, an
item, a sound or a song that the game does not have would only fail in the C compiler.
`%NAME_KIND` says which kind of name each `CHECK` and `DO` takes, and `%ENGINE_NAMES` has those
of the engine: if you add a flag or an event to `engine/include/rage1/game_state.h`, add it
there too (`T-datagen-04` compares them). The values can be expressions (`F_GAME_OVER|0x40`),
so it looks at each name in them. The user flags, the flags of the screens and the `PARAM` of a
function are not checked: they are numbers. The generated C includes only headers of the engine
and `game_data.h`, so a constant of the code of the game can't be used in a rule, and a name
there fails in the C compiler.

## Internals of some directives

### BTiles and screens

- An animated BTile of a screen, and one that an `ENABLE_BTILE` or `DISABLE_BTILE` action
  names, must be one of the first 256 of the screen, because the engine keeps its index in 8
  bits. The numbers follow the order of the generated table: the `OBSTACLE`, `DECORATION`
  and `HARMFUL` lines, then the BTiles of `SCREEN_DATA`, then those that a `PATCH_SCREEN`
  adds, in the same order.

- A screen has at most 255 asset states: one for the screen itself, one for each `ENEMY`
  and `CRUMB`, and one for each `OBSTACLE`, `DECORATION`, `HARMFUL` and `HOTZONE` with
  `CAN_CHANGE_STATE=1`. The engine keeps the state index in 8 bits, and `0xFF` means "no
  state" (`ASSET_NO_STATE`). See "Issues with banked screen data and asset state during the
  game" in [BANKING-DESIGN.md](BANKING-DESIGN.md).

- There is no "map" structure: the screens are a linear array, and only the hotzones and the
  rules join them. The dataset of each BTile is not chosen by hand either: datagen copies it
  into each dataset that has a screen that uses it (`lib/RAGE/Datagen/Dependencies.pm`).

### Sprites

- A sprite is drawn on the ZX, and in `CPC_MODE 1_MONO` and `2`, as (background AND mask) OR
  graphic. So a pixel that is set in both `PIXELS` and `MASK` is drawn in ink. In `CPC_MODE
  1` a pixel is a pen of 2 bits, and the pen of the background OR that of the sprite would be a
  third colour: datagen stops with an error (#373). `CPC_SPRITE_SECOND_PEN` gives those pixels
  another meaning, a second pen.

- `REAL_PIXEL_WIDTH` and `REAL_PIXEL_HEIGHT` are used only for the sprite of the bullets.
  datagen computes from them the draw thresholds of SP1 (`BULLET_SPRITE_XTHRESH` and
  `BULLET_SPRITE_YTHRESH`), so that SP1 draws the last column, or row, of the sprite only
  when the shifted graphic reaches it. Without them the threshold is 1, as SP1 has by
  default. They have no effect with JSP.

### `PLATFORM` and `ZX_TARGET`

`ZX_TARGET 48` and `ZX_TARGET 128` are a permanent and silent alias of `PLATFORM zx48` and
`PLATFORM zx128`. It is kept for ever, so that old games and tools go on working without a
warning (the decision is in §5.6 of `doc/obsolete/multiplatform-plan/README.md`). A game built
for a CPC must have `PLATFORM`.

`make build PLATFORM=<platform>` runs `datagen.pl -p <platform>`, which replaces the platform
of the game. A ZX build of a game that declares a CPC `PLATFORM` is an error.

The Makefiles need the platform before datagen runs, so `tools/detect-platform.sh` reads it from
the shared `game_config/`. One in a `PATCH_GAME_CONFIG` would come too late, and datagen stops
with an error (#537).

### `GFX_BACKEND`

- SP1 takes the sprites from the heap. JSP takes them from a fixed pool of
  `GFX_JSP_MAX_SPRITES`, and a game with JSP has no heap: one that calls `malloc()` does not
  link (`undefined symbol: __malloc_heap`).

- datagen makes the pool as large as the most enemies on one screen, plus the hero, plus
  `MAX_BULLETS`, the same as it does for the heap of SP1. The sprites of the engine always
  fit, because those of a screen are freed before those of the next one are created.

- The build gives JSP's sprite registry (`JSP_SPRITE_REGISTRY_SIZE`, the sprites that it
  draws) the same size. Its count has 8 bits, so datagen stops a JSP game that needs more
  than 255 sprites.

- Game code that creates more sprites than the pool has gets none. A debug build
  (`RAGE1_DEBUG`) stops with `PANIC_SPRITE_IS_NULL`; a release build does not check it, and
  goes on with a NULL sprite.

- `engine/include/rage1/gfx.h` lists what else is different between the two.

### `CPC_MODE`

- Before #403 the default was `1_MONO`.
- How JSP draws the coloured sprites of `1_MONO`: "Coloured MONO sprites" in
  `external/jsp/doc/CPC-SPEED-OPTIMIZATION.md`. The sprites without mask bytes of the
  `_IMASK` modes: `external/jsp/doc/CPC-IMASK-DESIGN.md`.
- What `CPC_FAST_SPRITES` changes for code that uses JSP's internals: "Lone MONO sprites" in
  `external/jsp/doc/CPC-USAGE.md`.
- Where JSP's tables are in each mode: [CPC-MEMORY-MAP.md](CPC-MEMORY-MAP.md).

### `LOADING_SCREEN` on the CPC

datagen converts the PNG (`lib/RAGE/CpcLoadingScreen.pm`, which `tools/png2cpcscr.pl` uses
too) into `build/generated/loading_screen.scr`, the 16K of the screen at `0xC000`, and
`loadscreen_inks.inc`, with the mode and the inks of its pens. Pen 0 is the colour that most
pixels have, and that of the border; the others follow by use. In a tie, the lower firmware
colour goes first.

The game then starts with one more stage, `engine/loader-cpc/loadscreen.asm`, which is the
file `GAME`. It sets the mode and the inks, loads the file `SCREEN` into the screen, where it
is seen as it loads, and then loads the rest (see "What the build makes" in
[USAGE-OVERVIEW.md](USAGE-OVERVIEW.md)). With `WAIT_ANY_KEY` (#436) the last stage before the
program waits for the key: this one on the CPC 464, and the boot stage on the CPC 6128, after
the bank and SUB files. On the ZX it is the engine that waits.

A CPC 464 game with SUBs cannot have a loading screen: datagen stops with an error (#441).

### Colour names

The names `FG_<COLOUR>` and `BG_<COLOUR>` of `DEFAULT_BG_ATTR` and `GAMEAREA_ATTR` become the
ZX constants in `lib/RAGE/Datagen/ColorTokens.pm`. A name that is not known is an error
(`check_value()` in `Arguments.pm`).

### `SOUND` and `CPC_SOUND_MAP`

datagen defines a `SOUND_<EVENT>` for each event:

- On the ZX it is the value of the `SOUND` line, a pointer to an effect of z88dk that the
  engine plays with `bit_beepfx()`.
- On the CPC 464 it is a pointer to one of the effects of `engine/src/audio_cpc_ay_sfx.c`.
- On the CPC 6128 the effects and their code are in bank 4, with the music (#429), and it is
  the number of the effect: its place, from 0, in the list `SHOT`, `HIT`, `BOOM`, `JUMP`,
  `ITEM`, `BEEP`, `NOPE`, `ALARM`, which `lib/RAGE/Datagen/GameConfig.pm` and the table of the
  engine (`audio_cpc_sfx_table`) must have in the same order.

On the CPC the effect is played on channel C from the 50 Hz interrupt.
`audio_sfx_beeper_play()` is the old name of `audio_sfx_play()`, and still works.

### `TRACKER`

- The AY of the CPC runs at 1 MHz and that of the ZX at 1.7734 MHz. The Arkos 2 player uses
  a table of note periods for the clock of the CPC; its slides and vibrato are period
  offsets, and come out about 1.77 times wider. The Vortex2 player divides by 1.7734 every
  period that it writes to the AY: notes, slides, vibrato, offsets of the samples, noise and
  hardware envelopes (#385, #513). The periods of the CPC are shorter, so rounding can leave
  one up to 870/period cents off (about 12 for a period of 70, 25 for 35).

- `tools/ay-music-check.sh <song.asm>` checks an Arkos 2 song: the table of periods of each
  machine, and the writes of the CPC player to the AY against those of the ZX one, frame by
  frame (with `z88dk-ticks`).

- A packed song unpacked over the dataset destroys it. To go on with the same game,
  `dataset_activate_force()` unpacks the dataset again, and `map_draw_screen()` puts back the
  cells of the cell map and starts the animated BTiles again. The pointers to the sprites of the
  enemies are in the dataset too and nothing puts them back, so this is only for a screen
  without enemies.

- The player and the songs are in bank 4 on the ZX 128 and the CPC 6128 (#413, #414), and in
  the program on the ZX 48 and the CPC 464. The CPC's AY is driven through the 8255 PPI
  (#360).

### Functions in a codeset

The engine calls the `ACTION_FUNCTION` of a `CRUMB_TYPE` in a codeset through a function in
home memory that datagen generates: it pages the codeset in, passes the `struct crumb_info_s
*` on, and pages the previous bank back. How the other functions are called is in
[CODESET-DESIGN.md](CODESET-DESIGN.md).

`input_capture_scancode()`, which the menus use to redefine the keys, replaced a function
`capture_key_scancode()` that each game had in its `kbd.c`.

## Generalised PATCH directives

What each patch replaces and what it adds is in "Patches" in [The GDATA
files](../manual/03-GDATA-FILES.md#patches-changing-what-is-already-defined). They were added in
Phase A2 of the multiplatform work: the reasons are in §5.11 of
`doc/obsolete/multiplatform-plan/README.md`, and the overlays in Phase A2-1 of
`doc/obsolete/multiplatform-plan/assets.md`. Inside:

- A `PATCH_*` line enters the parser state of its block on the thing that is already loaded,
  so it accepts the same directives as the block. If the thing is not loaded yet, it is an
  error.

- A BTile or a sprite is compiled again after its patch, so the output is that of the
  original block with the lines of the patch written in place of the ones that they replace.
  The hero is compiled only once, when all the files have been read, with the same result
  (#537).

- In `PATCH_GAME_CONFIG` there is no code for the patch: each directive does what it does in
  `GAME_CONFIG`. So those that set a value replace it, those that fill a table by key
  (`SOUND`, `CPC_SOUND_MAP`, `CPC_COLOR_MAP`, the arguments of `TRACKER`) are merged with it, and
  those that add to a list (`GAME_FUNCTION TYPE=CUSTOM`, `BINARY_DATA`, `CRUMB_TYPE`,
  `TRACKER_SONG`, `SINGLE_USE_BLOB`) add to it. Only `PLATFORM` and `ZX_TARGET` are an error
  (see above).

- `SCREEN_DATA` in a `PATCH_SCREEN` is compiled alone, after the screen's own, which is not
  compiled again (#508).

- The order is that of `Makefile.common`: the regular files first, and then `GDATA_PATCHES`,
  the files of `game_data/patches/` in `map`, `flow`, `game_config`, `btiles`, `sprites` and
  `heroes`, in that order. Those of an overlay are there too, because `make config` copies the
  overlay over `build/game_data/` before. The files of each directory go in the order of the codes
  of the characters of their names (`$(sort)` of make), which does not depend on the locale
  (#541).

- There is no `PATCH_RULE`, because rules have no name and a `BEGIN_RULE` block already adds
  one, and no way to take an element out of a list.

## Files for the Makefiles

The Makefiles do not look in the `.gdata` files for what datagen can tell them: a `grep` there
does not see the patches, the comments and the lines cut with `\` as datagen does (#537).
datagen writes these files in `build/generated/`, each one only if the game has the directive:

| File | What it has | Who reads it |
|---|---|---|
| `bin_targets` | the targets of `BIN_TARGET`, in one line (#532) | `Makefile.common` |
| `single_use_blobs` | one line for each `SINGLE_USE_BLOB`, in the order in which they run: `NAME=... LOAD_ADDRESS=... ORG_ADDRESS=... RUN_ADDRESS=... COMPRESS=<0 or 1>` | `Makefile.common`, for the list of SUBs; `Makefile-zx128` and `Makefile-cpc-banked`, to know which ones to compress; `tools/loadertool.pl`, for the addresses and the order |
| `loading_screen` | `PNG=<file>` or `SCR=<file>`, on the ZX only | `Makefile.common`, to make the screen block of the tape and choose the BASIC loader |
| `screen_store` | `BTILE` or `CELLMAP`, the `SCREEN_STORE` of the game (#541) | `Makefile.common`, for the `-m 0` of `tools/banktool.pl`: a game with `CELLMAP` that has no cell maps |

The sprite library comes from `features.h`: `Makefile.common` looks there for
`BUILD_FEATURE_GFX_BACKEND_JSP` (#541). A CPC build always uses JSP.

What the Makefiles still read from the `.gdata` files is in "Per-platform overlays" in
[USAGE-OVERVIEW.md](USAGE-OVERVIEW.md#per-platform-overlays).

## Internals: per-platform PNG asset dispatcher

PNG-driven BTile and sprite handling (the `PNG_DATA` / `PNG_MASK`
directives) is routed through a single dispatch seam so that
each platform can plug in its own asset pipeline without having to
edit the surrounding parser logic.

The seam is a single sub in `lib/RAGE/Datagen/PngDispatch.pm`, called
by the `.gdata` parser (`lib/RAGE/Datagen/Parser.pm`) for the `PNG_DATA`
/ `PNG_MASK` of BTiles and sprites:

```perl
dispatch_png_asset_handling( $ctx, $platform, $function_name, @args )
```

* `$ctx` is datagen's state (`RAGE::Datagen::Context`); the dispatcher
  reads the game's `CPC_MODE` and `COLOR` from `$ctx->{game_config}`.
* `$platform` is the value resolved from the `PLATFORM` directive in
  `game_config/*.gdata` (see "`PLATFORM` and `ZX_TARGET`"
  above); the parser passes `$ctx->{game_config}->{'platform'}`
  as it is at parse time.
* `$function_name` is the bare name of one of the PNG utility subs
  declared in `lib/RAGE/PNGFileUtils.pm` (`load_png_file`,
  `png_rotate`, `png_hmirror`, `png_vmirror`,
  `map_png_colors_to_zx_colors`, `png_to_pixels_and_attrs`,
  `pick_pixel_data_by_color_from_png`).
* `@args` are forwarded verbatim to the resolved sub.

Dispatch keys:

| Platform pattern | Behaviour |
| --- | --- |
| `/^zx/`  | Routes to the matching `RAGE::PNGFileUtils` sub (current ZX 48 / ZX 128 behaviour). |
| `/^cpc/` | `CPC_MODE 1_MONO`, `1`, `1_IMASK`, `2`, `0` and `0_IMASK`: the same route as ZX, the ZX pixels and attributes; in `1` and `1_IMASK`, `RAGE::AssetBackend` packs them later in the pens of their colours; `0` and `0_IMASK` do not draw them (`CPC_PNG_DATA` only). (`CPC_PNG_DATA` art does not go through this seam.) |
| default  | Hard error: `die "Unknown platform '<name>' in dispatch_png_asset_handling"`. |

Architectural convention (R10, 2026-06-06): **CPC asset conversion is
done in-process** by datagen's `RAGE::AssetBackend` (CPC Mode-1) — it no
longer shells out to cpctelera's `cpct_img2tileset` (that converter, its
`tools/cpc_asset_convert.pl` wrapper, and the `external/cpctelera`
submodule were all removed). New per-platform encoders are *not* added
inside `RAGE::PNGFileUtils`; the platform seam lives in
`lib/RAGE/Datagen/PngDispatch.pm`.

# FLOWGEN

FLOWGEN was a separate tool that compiled the rules of a game. It is now a part of DATAGEN
(`lib/RAGE/Datagen/FlowRules.pm`), and the name is only used for the rules.
[Rules](../manual/11-RULES.md) in the manual describes them: the syntax, the moments, the checks,
the actions and the events. This is how they work inside.

## Rule tables

* Each screen has a table of rules for each moment, `ENTER_SCREEN`, `EXIT_SCREEN` and
  `GAME_LOOP` (`flow_data.rule_tables` in `struct map_screen_s`). Only the tables of the
  current screen are run, to save time. The rules with `WHEN GAME_EVENT` are in a table of their
  own, `game_events_rule_table`, in home memory (see [GAME-EVENTS.md](GAME-EVENTS.md)).

* A rule is stored without its screen and its moment. Two rules with the same checks and
  actions are the same rule: each dataset has one table with its different rules
  (`all_flow_rules`), and the tables of the screens are pointers into it.

* A new moment needs a new table in `rule_tables`, and a call to `run_flow_rule_table()` in
  the place of the game loop where it happens.

* The checks and the actions are called through two tables of functions, `rule_check_fn` and
  `rule_action_fn` (`engine/src/flow.c`). Those that no rule of the game uses are not
  compiled (see [CONDITIONAL-COMPILATION.md](CONDITIONAL-COMPILATION.md)).

* The checks of a rule run in order, and the first one that is false ends the rule: put first
  the ones that are most often false.

* `CPC_SET_INK` generates nothing on the ZX, neither a table entry nor a function. A rule
  whose only actions were of this kind is left with none: its checks run, and it does
  nothing. On the CPC, `main()` sets the inks and the border of the start back when the game
  ends.

## The rules in the game loop

`run_main_game_loop()` (`engine/src/game_loop.c`) does this in each turn, among other things:

1. It resets the loop flags (`game_state.loop_flags`), except a pending warp, and the game
   events.
2. `check_flow_rules()` runs, on the first turn of a game, the `ENTER_SCREEN` rules of the
   first screen; then the `GAME_LOOP` rules of the current one. If a warp is pending, it
   runs the `EXIT_SCREEN` rules, changes the screen, resets the flag of the warp, and runs
   the `ENTER_SCREEN` rules of the new screen.
3. The enemies, the bullets and the hero move, and the collisions are checked. These set loop
   flags and game events.
4. `check_game_event_rules()` runs the rules with `WHEN GAME_EVENT`, if there is any event.
5. `USER_GAME_LOOP`, if the game has it.
6. `check_loop_flags()` acts on the loop flags: it draws the hero and plays the sounds that
   were asked for.

So the loop flags put work off until the end of the turn. The rules can check the game flags
and the loop flags, but no action sets one that you choose, as there is for the user flags, the
flow variables and the flags of a screen. Some actions set one to do their work: `END_OF_GAME`
sets the game flag `F_GAME_END`, and `WARP_TO_SCREEN` the loop flag `F_LOOP_WARP_TO_SCREEN`.

A `WARP_TO_SCREEN` only writes the destination and sets `F_LOOP_WARP_TO_SCREEN`, for
`check_flow_rules()` to do it. From this come the special cases:

* A warp asked by a rule with `WHEN GAME_EVENT`, or by an `ENTER_SCREEN` rule, is done in the next
  turn. This is why step 1 keeps the flag.

* A warp asked by an `EXIT_SCREEN` rule redirects the one in progress, because the rules run
  after it was asked and before the change of screen: the action writes another destination.
  The first one is never entered, so its `ENTER_SCREEN` rules do not run. A coordinate that is
  left out is the one that the hero has in the screen that he is leaving, not that of the first
  warp. The `EXIT_SCREEN` rules run once, so a redirection cannot loop, and if several of them
  warp, the last one counts.

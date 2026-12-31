# The game configuration

[Manual](README.md) · previous: [The GDATA files](03-GDATA-FILES.md) · next: [BTiles](05-BTILES.md)

The `GAME_CONFIG` block has the settings of the whole game: the machine that it is for, the first
screen, how the screen is divided, the font, the loading screen. Each game has one, usually in
`game_data/game_config/Game.gdata`.

- [In short](#in-short)
- [All the directives](#all-the-directives)
- [The name of the game: `NAME`](#the-name-of-the-game-name)
- [The machine: `PLATFORM`](#the-machine-platform)
- [The sprite library: `GFX_BACKEND`](#the-sprite-library-gfx_backend)
- [The first screen: `SCREEN`](#the-first-screen-screen)
- [The areas of the screen](#the-areas-of-the-screen)
- [The colour of the empty cells: `DEFAULT_BG_ATTR`](#the-colour-of-the-empty-cells-default_bg_attr)
- [The font: `CUSTOM_CHARSET`](#the-font-custom_charset)
- [The loading screen: `LOADING_SCREEN`](#the-loading-screen-loading_screen)
- [Faster enemies: `ENEMY_FRAME_ON_MOVE`](#faster-enemies-enemy_frame_on_move)
- [Memory for your own code: `CUSTOM_STATE_DATA`](#memory-for-your-own-code-custom_state_data)
- [Other settings for another machine: `PATCH_GAME_CONFIG`](#other-settings-for-another-machine-patch_game_config)
- [Common mistakes](#common-mistakes)
- [See also](#see-also)

## In short

This is a complete `GAME_CONFIG`, enough for a small game:

```
BEGIN_GAME_CONFIG
	NAME		MyGame
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Screen01
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
END_GAME_CONFIG
```

It is a game for the ZX Spectrum 48K that starts in the screen `Screen01`. The game is played in the
rows 1 to 21 of the screen, the lives are shown in the last row, and what has nothing drawn on it is
cyan on black.
The menu is `my_menu_screen()`, a C function of the game ([Your own code](12-GAME-FUNCTIONS.md)).

Always write these four: `PLATFORM`, `SCREEN`, `DEFAULT_BG_ATTR` and `GAME_AREA`. The rest
is optional, or needed only by the games that use it.

The order of the lines does not matter. If a directive is written twice, the last one counts, except
for those that add one thing with each line: `GAME_FUNCTION`, `CRUMB_TYPE`, `SOUND`, `CPC_SOUND_MAP`,
`TRACKER_SONG`, `BINARY_DATA`, `SINGLE_USE_BLOB` and `CPC_COLOR_MAP`. A second `TRACKER` line is
joined with the first.

## All the directives

The directives with "this one" are explained below. The others have their own chapter.

| Directive | What it is for | Chapter |
|---|---|---|
| `NAME` | the name of the game | this one |
| `PLATFORM` | the machine: `zx48`, `zx128`, `cpc464` or `cpc6128` | this one |
| `ZX_TARGET` | the old way to write `PLATFORM` | this one |
| `GFX_BACKEND` | the library that draws the sprites: `SP1` or `JSP` | this one |
| `SPRITE_ENGINE` | the old name of `GFX_BACKEND` | this one |
| `SCREEN` | the first screen of the game | this one |
| `GAME_AREA` | where the game is played | this one |
| `LIVES_AREA` | where the lives are shown | this one |
| `INVENTORY_AREA` | where the items that the hero has are shown | this one |
| `TITLE_AREA` | where the title of each screen is shown | this one |
| `DEBUG_AREA` | where your test messages are shown | this one |
| `DEFAULT_BG_ATTR` | the colour of what has nothing drawn on it, and of the text | this one |
| `CUSTOM_CHARSET` | a font of your own | this one |
| `LOADING_SCREEN` | the picture to show while the game loads | this one |
| `ENEMY_FRAME_ON_MOVE` | draws the enemies fewer times | this one |
| `CUSTOM_STATE_DATA` | bytes for your own code | this one |
| `COLOR` | scenery with one colour or with many | [Colour](14-COLOUR.md) |
| `GAME_FUNCTION` | your functions: menu, intro, end... | [Your own code](12-GAME-FUNCTIONS.md) |
| `CRUMB_TYPE` | a kind of thing to pick up | [Items and crumbs](10-ITEMS.md) |
| `SOUND` | the sound effect of each event | [Sound and music](13-SOUND.md) |
| `CPC_SOUND_MAP` | (CPC only) the same, for the CPC | [Sound and music](13-SOUND.md) |
| `TRACKER` | music, and its settings | [Sound and music](13-SOUND.md) |
| `TRACKER_SONG` | a song | [Sound and music](13-SOUND.md) |
| `TRACKER_FXTABLE` | the sound effects of the music player | [Sound and music](13-SOUND.md) |
| `SCREEN_STORE` | how the scenery of the screens is stored | [Memory](16-MEMORY.md) |
| `SHARED_BTILE_CELLS` | stores once the graphics that several datasets use | [Memory](16-MEMORY.md) |
| `BINARY_DATA` | puts a file of yours in the program | [Memory](16-MEMORY.md) |
| `SINGLE_USE_BLOB` | a program that runs once, when the game has loaded | [Memory](16-MEMORY.md) |
| `BIN_TARGET` | the files to make: tape, disc... | [Building](18-BUILDING.md) |
| `CPC_MODE` | (CPC only) the video mode | [The CPC](17-CPC.md) |
| `CPC_PALETTE` | (CPC only) the colours of the game | [The CPC](17-CPC.md) |
| `CPC_COLOR_MAP` | (CPC only) the CPC colour of each ZX colour | [The CPC](17-CPC.md) |
| `CPC_SCREEN_POSITION` | (CPC only) where the game is on the CPC screen | [The CPC](17-CPC.md) |
| `CPC_ROM_FONT` | (CPC only) leaves the font of the machine out | [The CPC](17-CPC.md) |
| `CPC_FAST_SPRITES` | (CPC only) a faster way to draw the sprites | [The CPC](17-CPC.md) |
| `CPC_SPRITE_SECOND_PEN` | (CPC only) one more colour in the sprites | [The CPC](17-CPC.md) |

A ZX build ignores the `CPC_` directives, so they can be in the configuration of a game for both
machines. But it reads them, and a wrong value may stop it too.

## The name of the game: `NAME`

```
	NAME	TestGame
```

One word, of letters, digits and `_`, without spaces. It is there for you: the player does not see
it, and the files that the build makes do not have it. You can leave it out.

## The machine: `PLATFORM`

`PLATFORM` says the machine that the game is built for.

```
	PLATFORM	zx128
```

| Value | Machine | Memory banks |
|---|---|---|
| `zx48` | ZX Spectrum 48K | no |
| `zx128` | ZX Spectrum 128K | yes: RAGE1 puts the game's data in them |
| `cpc464` | Amstrad CPC 464, 64K. The same game also runs on a CPC 6128 | no |
| `cpc6128` | Amstrad CPC 6128 | yes |

A bank is a piece of 16K of memory that the machine puts in place only when it is needed.
[Memory](16-MEMORY.md) explains what to put in them.

`make build` builds the game for the machine of the first `PLATFORM` line in
`game_data/game_config/`. To build the same game for another one:

```
make build PLATFORM=cpc464
```

For that, the game needs an *overlay* for the other machine: a directory with its name, with a
`game_data` directory inside (it can be empty) and, if needed, a `game_src`. For example,
`games/minimal` is a `zx48` game, and its `cpc464/game_data/` has what is different on the CPC 464.
What the overlay has takes the place of the files of the same name of the game.
[The CPC](17-CPC.md) shows how to make a game for both machines.

A game for the CPC draws its sprites with JSP ([below](#the-sprite-library-gfx_backend)), and has
the settings that begin with `CPC_`.

### The old way: `ZX_TARGET`

`ZX_TARGET 48` is the same as `PLATFORM zx48`, and `ZX_TARGET 128` the same as `PLATFORM zx128`.
Older games have it, and it works as always. In a new game write `PLATFORM`; a game that is also
built for the CPC must have `PLATFORM`.

## The sprite library: `GFX_BACKEND`

The *sprite library* is the part of the program that draws the graphics: the sprites (what moves)
and the scenery behind them. RAGE1 can use two.

```
	GFX_BACKEND	JSP
```

| Value | Machines | |
|---|---|---|
| `SP1` | ZX only | what a ZX game has if it does not say anything |
| `JSP` | ZX and CPC | what a CPC game has if it does not say anything, and the only one there |

The case of the letters does not matter. `SPRITE_ENGINE` is the old name of the directive, and does
the same.

**Which one to choose.** For a new game, `JSP`:

- It leaves more memory for your game. This is the room for the program:

  | | `SP1` | `JSP` |
  |---|---|---|
  | `zx48` | 28,928 bytes | 34,560 bytes |
  | `zx128`, without the banks | 20,585 bytes | 26,300 bytes |

  JSP has more code of its own, so a part of the difference goes in it.
- It is faster.
- The game can also be built for the CPC.

Choose `SP1` to go on with a game that already uses it, or if your own code calls the functions of
SP1. The `.gdata` files of the game are the same with both, and the game looks the same.

A ZX game that says `GFX_BACKEND SP1` and is also built for the CPC must say `GFX_BACKEND JSP` in
[the patch](#other-settings-for-another-machine-patch_game_config) of the CPC.

### How many sprites

With both libraries there is room for all the sprites that the engine makes: the hero, all its
bullets (`MAX_BULLETS`) and the enemies of the screen that has the most. The build counts them. With
JSP they can be 255 at most.

Only if your own code makes more sprites, with JSP, there is this to know:

- There is no room for them, and the function that makes a sprite returns none. A build for
  debugging stops there with the error `PANIC_SPRITE_IS_NULL`. A normal build does not check it:
  you may see garbage, or the game may crash.
- A JSP game has no heap (the memory that `malloc()` gives). If your code calls `malloc()`, the build
  stops with `undefined symbol: __malloc_heap`.

## The first screen: `SCREEN`

```
	SCREEN	INITIAL=Screen02
```

| Argument | Needed? | What it is |
|---|---|---|
| `INITIAL` | yes | the `NAME` of the screen where each game starts |

The place of the hero in it is in the screen itself: see [Screens](07-SCREENS.md).

Without this line, or with `INITIAL` misspelt, the build does not stop: the game starts in the first
screen that it read.

## The areas of the screen

The ZX screen has 24 rows and 32 columns of *cells*, squares of 8x8 pixels. Rows are 0 to 23 from
top to bottom, and columns 0 to 31 from left to right. An *area* is a rectangle of cells where the
engine draws one kind of thing. These are those of `games/default`:

![The five areas of the screen, drawn over a screen of the game](img/screen-areas.png)

```
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
	LIVES_AREA	TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
	TITLE_AREA	TOP=23 LEFT=11 BOTTOM=23 RIGHT=20
	INVENTORY_AREA	TOP=23 LEFT=21 BOTTOM=23 RIGHT=30
	DEBUG_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=15
```

The five have the same arguments, and all are needed:

| Argument | What it is |
|---|---|
| `TOP` | the first row |
| `LEFT` | the first column |
| `BOTTOM` | the last row |
| `RIGHT` | the last column |

The last row and column are part of the area: `TOP=23 BOTTOM=23` is one row high, and
`LEFT=1 RIGHT=30` is 30 columns wide. The size can be any: it does not have to be a multiple of
anything.

### Which ones do you need?

| Area | Needed? | What the engine does with it |
|---|---|---|
| `GAME_AREA` | always | draws the screens of the map in it, and the hero, the enemies and the bullets |
| `LIVES_AREA` | no | draws a BTile (a graphic made of cells, see [BTiles](05-BTILES.md)) for each life, from left to right. Without the area, the lives are not shown |
| `INVENTORY_AREA` | if some screen has an `ITEM` | draws the items that the hero has, one after another from left to right |
| `TITLE_AREA` | if some screen has a `TITLE` | prints the title of the screen, from the top left corner |
| `DEBUG_AREA` | if your code calls `debug_out()` | prints your messages |

### `GAME_AREA`

- **The hero and its bullets cannot leave it.** The part of a BTile that goes out of it is
  cut. Only a `BACKGROUND` is not: its rectangle must be inside the area.
- **It is cleared each time that the hero enters a screen**, and drawn again.
- **The size of the map depends on it.** If you draw your screens with letters (`SCREEN_DATA`), each
  screen must have as many lines as rows has the area, and two letters in each line for each column.
  In the example, 21 lines of 60 letters. If you change the area later, all the screens have to
  change. With [MAPGEN](15-MAPGEN.md), it needs the place of the area too.
- **The positions in the `.gdata` files do not start at it.** `ROW=0 COL=0` is the corner of the
  whole screen, not of the area: with `TOP=1 LEFT=1`, the first cell of the area is `ROW=1 COL=1`.

What is left around it is yours. In the picture, the blue frame is drawn once by the game's own
code, and as it is out of all the areas it stays there for the whole game.

### `LIVES_AREA`

It must have room for the BTile of the lives (the one of `LIVES` in the [hero](08-HERO.md)) as many
times as lives there can be. If they do not fit, those that do not are not drawn, and one that fits
in part is cut. The hero has them all the same.

### `INVENTORY_AREA`

Make it as high as the highest item, and as wide as all the items that the hero can have at the same
time. What does not fit is cut. See [Items and crumbs](10-ITEMS.md).

### `TITLE_AREA`

Make it as long as the longest title. Each character takes one cell. It is cleared on each new
screen, so a screen without `TITLE` leaves it empty.

### `DEBUG_AREA`

It is for you, while you make the game: `debug_out()` prints a text in it, always in white on black.
[Building, running and debugging](18-BUILDING.md) explains how to use it.

```c
#include "rage1/debug.h"

debug_out( "\nLIVES " );	// \n clears the area first
debug_out( i8toa( game_state.hero.health.num_lives ) );
```

Take the area out of the finished game: the code that prints goes with it. The calls to
`debug_out()` must go too, or the build stops with an undefined symbol that begins with
`__DEBUG_AREA_should_be_defined`.

### What fits

The whole area must be on the screen:

| | Rows (`TOP`, `BOTTOM`) | Columns (`LEFT`, `RIGHT`) |
|---|---|---|
| ZX | 0 to 23 | 0 to 31 |
| CPC, `CPC_MODE 1`, `1_IMASK` and `1_MONO` | 0 to 24 | 0 to 39 |
| CPC, `CPC_MODE 2` | 0 to 24 | 0 to 79 |
| CPC, `CPC_MODE 0` and `0_IMASK` | 0 to 24 | 0 to 19 |

On the CPC the rows and columns count from the cell that `CPC_SCREEN_POSITION` gives, so with it
there are fewer: with `TOP=1 LEFT=4` in mode 1, rows 0 to 23 and columns 0 to 35. If you do not use
it, every area that fits on the ZX fits on the CPC, but for mode 0, that has only 20 columns. See
[The CPC](17-CPC.md).

An area that does not fit stops the build. But **nobody checks that the areas are apart**, or that
`TOP` is above `BOTTOM`: two areas in the same cells erase each other during the game.

## The colour of the empty cells: `DEFAULT_BG_ATTR`

On the ZX each cell has an *attribute*: the colour of its drawing (*ink*), the colour of its
background (*paper*), and if both are bright. `DEFAULT_BG_ATTR` is the attribute of the cells where
nothing is drawn.

```
	DEFAULT_BG_ATTR	INK_CYAN | PAPER_BLACK
```

It is a list of these words, with `|` between them:

| Word | What it is |
|---|---|
| `INK_<COLOUR>` or `FG_<COLOUR>` | the ink |
| `PAPER_<COLOUR>` or `BG_<COLOUR>` | the paper |
| `BRIGHT` | the bright version of the two colours |
| `FLASH` | ink and paper change places all the time |
| `FG_BRIGHT_<COLOUR>` | the ink, and `BRIGHT` |
| `BG_BRIGHT_<COLOUR>` | the paper, and `BRIGHT` |

`<COLOUR>` is `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` or `WHITE`. The words
that begin with `FG_` and `BG_` are other names for the same thing, and you can mix them with the
others: `FG_WHITE | BG_BLACK | BRIGHT` is `INK_WHITE | PAPER_BLACK | BRIGHT`.

This attribute is used for:

- the empty cells of the game area, and the place of a BTile that a rule or the hero takes away;
- the areas of the lives, the inventory and the title when they are cleared, and the text of the
  title;
- the hero and the bullets, when they are over an empty cell and have no `COLOR` of their own;
- whatever your own code draws with `DEFAULT_BG_ATTR`, that is also the name of the value in C.
  Menus usually have it.

A BTile has its own colours. [Colour](14-COLOUR.md) explains all this in full. On the CPC, where
there are no attributes, the two colours are those of the text and, in the modes of two colours,
those of the whole screen: see [The CPC](17-CPC.md).

## The font: `CUSTOM_CHARSET`

A game writes with the font of the machine. `CUSTOM_CHARSET` puts another one in its place, whole or
in part.

```
	CUSTOM_CHARSET	FILE=game_data/png/cinema.ch8 RANGE=32-90
```

![The title "ExitScreen": the capitals are of the game's font, and the small letters of the machine's](img/04-charset.png)

This is the title of a screen of `games/default`, that has that line. The capitals are in its own
font. The small letters are out of the `RANGE`, so they are those of the machine.

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | the file of the font, from the directory of the game |
| `RANGE` | no | the first and the last character to replace, by their codes, with a dash between them: `32-90`. Without it, `32-127`, all of them |

**The file** is a `.ch8`, a common format that many font editors for the Spectrum write. It has 8
bytes for each character, one for each line of pixels, and begins with character 32 (the space). For
the characters 32 to 127 it is 768 bytes long.

**The range** saves memory: only its characters go in the game. Each one takes 8 bytes, or on the CPC
16 in `CPC_MODE 1` and 32 in `CPC_MODE 0`. These are the usual ones:

| `RANGE` | What it has | Bytes (at 8 each) |
|---|---|---|
| `48-57` | the digits | 80 |
| `65-90` | the capital letters | 208 |
| `32-90` | the space, signs, digits and capitals | 472 |
| `32-127` | all of them | 768 |

The first number must be 32 or more, and the last 255 or less. For characters above 127, that you
can use for small drawings in your texts, the file has to be longer: 8 bytes for each character from
32 to the last one.

## The loading screen: `LOADING_SCREEN`

A picture that is on the screen while the rest of the game loads.

```
	LOADING_SCREEN	PNG=game_data/png/loading_screen.png WAIT_ANY_KEY=1
```

| Argument | Needed? | What it is |
|---|---|---|
| `PNG` | this one or `SCR` | the picture, a PNG image |
| `SCR` | this one or `PNG` | (ZX only) the picture, a `.scr` file |
| `WAIT_ANY_KEY` | no | `1`: when the game has loaded, the picture stays until the player presses a key. `0`, or without it: the game starts at once |
| `CPC_MODE` | no | (CPC only) the video mode of the picture: `0`, `1` or `2`. Without it, `1` |

Give `PNG` or `SCR`, not both. The path starts at the directory of the game: `game_data/...`

### On the ZX

- **`PNG`**: an image of exactly 256x192 pixels. Each colour becomes the nearest of the ZX. As the
  screen can only have two colours in each cell of 8x8 pixels, if a cell of the image has more, the
  two with most pixels are used and the build warns: `Warning: color #FFFF00 ... detected but
  ignored`.
- **`SCR`**: a copy of the memory of the screen, exactly 6912 bytes long. Drawing programs for the
  Spectrum write it. It is used as it is.

### On the CPC

![A loading screen of the CPC in mode 1](img/cpc-loading-mode1.png)

The picture must be a `PNG`, of the size of the screen in its mode:

| `CPC_MODE` | Size in pixels | Colours, at most |
|---|---|---|
| `0` | 160x200 | 16 |
| `1` | 320x200 | 4 |
| `2` | 640x200 | 2 |

- This `CPC_MODE` is only for the picture. The game has its own, in the directive of
  [the same name](17-CPC.md).
- Each colour is read as the nearest one of the 27 of the CPC. Another size, or more colours, stops
  the build.
- The colour that takes most pixels is also that of the border.
- An `SCR` is a ZX picture. The build warns and leaves it out, and `WAIT_ANY_KEY` with it, so a game
  for both machines has another `LOADING_SCREEN` line in the overlay of the CPC.
- With `WAIT_ANY_KEY=1` a button of the joystick is a key too. The game starts when it is released.
- On the CPC 464, a game with a `SINGLE_USE_BLOB` cannot have a loading screen. On the CPC 6128 it
  can.

## Faster enemies: `ENEMY_FRAME_ON_MOVE`

With `1`, an enemy that moves shows its new animation frame at its next move, and not before. The
enemies are drawn fewer times, so the game is faster. It is for all the machines.

```
	ENEMY_FRAME_ON_MOVE	1
```

The value is `1` or `0`. `0` is the same as not having the line.

An animation is a series of drawings, the *frames*, shown one after another. An
[enemy](09-ENEMIES.md) has two delays, that do not depend on each other: `ANIMATION_DELAY`, for when
its frame changes, and `SPEED_DELAY`, for when it moves. Both count passes of the *game loop*, the
work that the engine repeats all the time.

With `0`, each of the two draws the enemy again. If they come in different loops, the enemy is drawn
twice: with the new frame in the old place, and then in the new place. With `1`, the new frame waits,
and is drawn with the next move. For example, with `SPEED_DELAY=3`:

| Game loop | With `0` | With `1` |
|---|---|---|
| 1: the frame changes | drawn | not drawn, the new frame waits |
| 2: nothing changes | not drawn | not drawn |
| 3: the enemy moves | drawn | drawn, in the new place with the new frame |

**When to use it.** When the game is slow in the screens with several enemies, and the enemies are
animated and do not move in every loop. Before you turn it on, know that:

- A frame is seen up to `SPEED_DELAY` - 1 loops late. The frames change at the same time as with
  `0`: only the drawing waits.
- **No enemy should have a `SPEED_DELAY` longer than its `ANIMATION_DELAY`.** With a longer
  `SPEED_DELAY`, several frames can change between two moves, and only the last one is seen.
- An enemy with `SPEED_DELAY=1` moves in every loop, so it gains nothing.
- If an enemy turns and changes its sequence (`CHANGE_SEQUENCE_HORIZ`, `CHANGE_SEQUENCE_VERT`) in the
  move that would show a waiting frame, that frame is never seen: the new sequence starts instead.
- Enemies that stand still (`DX=0 DY=0`) are not affected: each new frame is drawn at once.

## Memory for your own code: `CUSTOM_STATE_DATA`

Keeps some bytes for the C functions that you write, in a place that all of them can see. It is the
way to pass data between code in the main program and code in a *codeset*, a group of functions that
is in a bank of memory.

```
	CUSTOM_STATE_DATA	SIZE=8
```

| Argument | Needed? | What it is |
|---|---|---|
| `SIZE` | yes | how many bytes |

In your code they are an array, `game_state.custom_data[]`, and the size is
`CUSTOM_STATE_DATA_SIZE`. They are 0 when the program starts. The engine never touches them, so they
keep their values from one game to the next.

```c
game_state.custom_data[ 0 ]++;		// one more game played
```

[Your own code](12-GAME-FUNCTIONS.md) explains how to use them, also from a codeset.

## Other settings for another machine: `PATCH_GAME_CONFIG`

A block `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` changes some settings of the `GAME_CONFIG` that has
already been read, and leaves the others: it is how the overlay of a machine gives its own.
[The GDATA files](03-GDATA-FILES.md) explains it.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `Syntax error: ... 'NAME My Game' not recognized (GAME_CONFIG section)` | the name has a space, or a directive is misspelt or in small letters | one word, and the directives in capitals |
| `GAME_CONFIG: ... a GAME_CONFIG is already defined, there can be only one` | two `BEGIN_GAME_CONFIG` blocks | put them together, or make the second one a `PATCH_GAME_CONFIG` |
| `game '...' does not declare a PLATFORM (or legacy ZX_TARGET) directive in its game_config/*.gdata` | there is no `PLATFORM` line in `game_data/game_config/` | add it |
| `PLATFORM must be one of: zx48, zx128, cpc464, cpc6128` | the value is another one | write one of those |
| `PLATFORM can't be in a PATCH_GAME_CONFIG` | the machine cannot change in a patch | take the line out of the patch, and build with `make build PLATFORM=<platform>` |
| `game '...' does not declare an overlay for platform 'cpc464'` | `make build PLATFORM=cpc464`, and the game has no `cpc464/game_data/` | make the directory. It can be empty, but a `cpc464/game_src/` alone is not enough |
| `the CPC sprite engine is JSP, not SP1` | a CPC build of a game with `GFX_BACKEND SP1` | `GFX_BACKEND JSP` in the `PATCH_GAME_CONFIG` of the CPC overlay |
| `SPRITE_ENGINE JSP: the game needs 260 sprites ...` | more than 255 sprites, with the enemies of a screen, the hero and the bullets | fewer enemies in that screen, or a smaller `MAX_BULLETS` |
| `Game Config: SCREEN: undefined INITIAL screen 'Nowhere'` | no screen has that `NAME` | write it as in its `BEGIN_SCREEN`, with the same capitals |
| the game starts in another screen, without an error | no `SCREEN` line, or something like `INITAL=`: an argument that does not exist is not an error | check the spelling of the argument |
| `BOTTOM=24 does not fit on the ZX screen, BOTTOM must be 0..23` | rows and columns start at 0 | the last row is 23, and the last column 31 |
| `BOTTOM=(not given) does not fit ...` | an argument is missing in the area, or misspelt | write the four |
| `Screen '...': there must be exactly 21 SCREEN_DATA lines` | the screen and `GAME_AREA` do not have the same size | change one of them. See [Screens](07-SCREENS.md) |
| `using INVENTORY feature, but no INVENTORY_AREA defined` | a screen has an `ITEM` | add the area |
| `using SCREEN_TITLES feature, but no TITLE_AREA defined` | a screen has a `TITLE` | add the area |
| errors of the C compiler that name `DEFAULT_BG_ATTR` | the line is missing, or a colour does not exist (`FG_ORANGE`): the words are not checked before | write it with the words of the table |
| `CUSTOM_CHARSET: ... invalid RANGE '20-90', it must be MIN-MAX with 32 <= MIN <= MAX <= 255` | the range starts before 32, or is the other way round | correct it |
| `CUSTOM_CHARSET: error reading 1352 bytes from ...` | the range goes beyond the end of the file | a shorter range, or a longer file |
| `LOADING_SCREEN: ... exactly one of PNG or SCR options (but not both) must be specified` | both, or none | leave one |
| `PNG image must be exactly 256x192 pixels` | the loading screen has another size | change the size of the image |
| `LOADING_SCREEN must be exactly 6912 bytes long` | the `SCR` file is not a whole ZX screen | save it again, or use a `PNG` |
| `a CPC loading screen must be 320x200 pixels (mode 1)` | the size is not that of its `CPC_MODE` | change the image, or give `CPC_MODE=` |
| `ENEMY_FRAME_ON_MOVE must be 0 or 1` | the value is another one | `1` or `0` |
| `CUSTOM_STATE_DATA: ... missing SIZE argument` | `SIZE=` is not there | add it |

## See also

- `games/minimal`: a small configuration. `games/default`: almost every directive of this chapter.
- `games/tutorial`: `GFX_BACKEND JSP`, areas, titles and `CUSTOM_STATE_DATA`.
- `games/loadscreen_cpc`, `games/loadscreen_mode0_cpc`, `games/loadscreen_mode2_cpc` and
  `games/loadscreen_wait_cpc`: loading screens on the CPC.
- [Colour](14-COLOUR.md), [Memory](16-MEMORY.md) and [The CPC](17-CPC.md).
- [All the directives](19-REFERENCE.md), in tables.
- [MEMORY-MAP.md](../design/MEMORY-MAP.md): what is in each part of the memory, with SP1 and with JSP.

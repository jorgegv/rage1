# The GDATA files

[Manual](README.md) · previous: [What a game is made of](02-GAME-LAYOUT.md) · next: [The game configuration](04-GAME-CONFIG.md)

A RAGE1 game is described in text files whose name ends in `.gdata`. This chapter says how to write
them: the syntax, the names, the coordinates and the colours, which are the same in all the files;
how to change in one file what another one defines (patches); how to have different files for each
machine (overlays); and how to understand the errors.

What each kind of block can say is in its own chapter.

## In short

```
// The garden: a tree, a rock and the place where the hero starts
BEGIN_SCREEN
	NAME		Garden
	HERO		STARTUP_XPOS=20 STARTUP_YPOS=20

	OBSTACLE	NAME=Tree1  BTILE=Tree01  ROW=8  COL=4
	OBSTACLE	NAME=Rock1  BTILE=Rock01  ROW=10 COL=12
END_SCREEN
```

- `//` starts a comment.
- A *block* begins with `BEGIN_` and its kind, and ends with `END_` and the same kind.
- Inside it there is one *directive* in each line: a word in capitals, and what goes after it.
- Many directives have *arguments*, written `ARGUMENT=value`, with blanks between one and the next.

## The syntax

### Blocks

| Block | What it defines | Its directory | Chapter |
|---|---|---|---|
| `BEGIN_GAME_CONFIG` ... `END_GAME_CONFIG` | the configuration of the game; only one | `game_config/` | [04](04-GAME-CONFIG.md) |
| `BEGIN_BTILE` ... `END_BTILE` | a graphic that does not move | `btiles/` | [05](05-BTILES.md) |
| `BEGIN_SPRITE` ... `END_SPRITE` | a graphic that moves | `sprites/` | [06](06-SPRITES.md) |
| `BEGIN_SCREEN` ... `END_SCREEN` | a screen | `map/` | [07](07-SCREENS.md) |
| `BEGIN_HERO` ... `END_HERO` | the hero; only one | `heroes/` | [08](08-HERO.md) |
| `BEGIN_RULE` ... `END_RULE` | a rule | `flow/` | [11](11-RULES.md) |

The `BEGIN_` and `END_` lines have nothing more in them: the name of the thing goes in its `NAME`
directive (a rule has no name). A block cannot be inside another.

There are also the `PATCH_` blocks, that change a block already defined: see
[Patches](#patches-changing-what-is-already-defined).

### Lines

- **One directive in each line.** `ROWS 1 COLS 1` in one line is an error.
- Blanks and tabs at the start of a line, and between a word and the next, are as you like: one, or
  ten. Empty lines too.
- **Directives are in capitals**: `rows 1` is an error.
- A line that is too long can be cut with a `\` at its end. Leave a blank before the `\`: the next
  line is joined just there, without its blanks.

```
	ENEMY	NAME=Ghost3 SPRITE=GhostPNG MOVEMENT=LINEAR \
		XMIN=8 YMIN=8 XMAX=232 YMAX=159 \
		INITX=50 INITY=108 DX=1 DY=2 \
		SPEED_DELAY=1 ANIMATION_DELAY=25 \
		BOUNCE=1 COLOR=INK_GREEN
```

### Comments

From `//` to the end of the line, all is a comment, also after a directive or after the `\` of a
long line:

```
	HSTEP	2	// two pixels each time
```

This is so even inside quotes: `TITLE "a // b"` is an error, as datagen reads only `TITLE "a`.

### Arguments

```
	OBSTACLE	NAME=Tree1 BTILE=Tree01 ROW=8 COL=4
```

- **No blanks inside an argument**: `ROW=8`, not `ROW = 8`. A value cannot have blanks in it either.
- The order does not matter.
- **Quotes are only for `TITLE` and `SCREEN_DATA`**, whose text can have blanks:
  `TITLE "THE GARDEN"`. In an argument the quotes would be part of the value: `BTILE="Tree01"` looks
  for a BTile with quotes in its name.
- **datagen does not know the arguments that do not exist.** In most directives, `COLUMN=4` in place
  of `COL=4` is not reported as an error: the argument that you wrote is ignored, and the one that
  is missing counts as 0. There is only a [strange warning](#warnings-that-do-not-stop-the-build) to
  see. If a thing is at the left or the top of the screen and should not be, look at how you wrote
  its arguments.

### Names

- A name has letters from A to Z, digits and `_`: `Tree01`, `front_door`. No blanks, no accents, no
  `ñ`, no hyphens.
- Capitals count: `Tree01` and `tree01` are different names. Do not have both: in your C code all
  the names are in capitals (`BTILE_TREE01`), and they would be the same.
- Two things of the same kind cannot have the same name: two BTiles, two sprites, two screens, two
  items in the whole game. A BTile and a sprite can, because they are of different kinds.
- The screen name `__EVENTS__` is reserved: it is for the [rules of the events](11-RULES.md).

### Numbers

Write the numbers in decimal: `ROW=16`. Only some values can also be in hexadecimal, as `0x10`:

- the memory addresses: `ADDRESS` of a song, and `LOAD_ADDRESS`, `ORG_ADDRESS` and `RUN_ADDRESS` of
  a SUB
- the `SIZE` of `SHARED_BTILE_CELLS`, and `NUM_LIVES` and `MAX_LIVES` of the hero
- the flags and the amounts in the `CHECK` and `DO` lines of the rules, such as `SET_USER_FLAG 0x04`,
  except `VAR_ID`, and the `PEN` and `FW` of `CPC_SET_INK`, which must be in decimal
- a colour attribute written as a number: `ATTR 0x46`

Anywhere else a hexadecimal number is an error or, worse, counts as 0: `ROW=0x10` puts the thing in
row 0. The steps of the hero, `HSTEP` and `VSTEP`, can have decimals: `HSTEP 1.5`.

### Files

- A file can have one block or many. One thing in each file is easy to find; a group of small things
  that go together (the pieces of a wall, the rules of one screen) is good in one file.
- A block must begin and end in the same file.
- datagen reads the directories in this order: `game_config`, `btiles`, `sprites`, `map`, `heroes`,
  `flow`, and after them the ones inside `patches`. A thing that is used before it is defined can be
  an error, and this order avoids it. So put each kind of block in its directory, as in the table
  above.
- Do not trust the order of the files of one directory.
- Only files that end in `.gdata`, and that are directly in those directories, are read. To take a
  file out of the game for a while, change the end of its name.

**File names inside a directive**, such as the image of a BTile, start at the directory of the game:

```
	PNG_DATA	FILE=game_data/png/stairs.png XPOS=0 YPOS=0 WIDTH=24 HEIGHT=32
```

## Coordinates: cells and pixels

The screen is divided into *cells*, squares of 8x8 pixels. The ZX screen has 24 rows of 32 columns.
Rows are counted from the top, columns from the left, and both start at 0:

![The screen of the default game, with the numbers of its rows and columns](img/screen-grid.png)

The things that do not move are placed by cells, with `ROW` and `COL`: the first tree of this
picture is a BTile of 2 columns and 3 rows with `ROW=8 COL=4`, which are the row and the column of
its top left cell.

The things that move are placed by *pixels*, as they can be anywhere. `X` goes from the left, 0 to
255, and `Y` from the top, 0 to 191. To go from one to the other, multiply by 8:

![The tree, enlarged. In violet, rows and columns; in blue, pixels](img/03-cells.png)

This tree is in row 8 and column 4 (in violet), so its top left corner is the pixel `X=32`, `Y=64`
(in blue).

| In cells | In pixels |
|---|---|
| `ROW`, `COL` of `OBSTACLE`, `DECORATION`, `HARMFUL`, `ITEM`, `CRUMB`, `BACKGROUND` | `STARTUP_XPOS`, `STARTUP_YPOS` of the hero |
| `WIDTH`, `HEIGHT` of `BACKGROUND` | the positions of an `ENEMY`: `XMIN`, `XMAX`, `YMIN`, `YMAX`, `INITX`, `INITY` |
| `TOP`, `LEFT`, `BOTTOM`, `RIGHT` of the `*_AREA` | `DEST_HERO_X`, `DEST_HERO_Y` of a rule that changes the screen |
| `ROW`, `COL`, `WIDTH`, `HEIGHT` of a `HOTZONE` | `X`, `Y`, `PIX_WIDTH`, `PIX_HEIGHT` of a `HOTZONE` |
| `ROWS`, `COLS` of a BTile or a sprite | `XPOS`, `YPOS`, `WIDTH`, `HEIGHT` of a piece of a PNG image |

The coordinates are always those of the whole screen, not of the game area: with
`GAME_AREA TOP=1 LEFT=1`, the first cell of the game area is `ROW=1 COL=1`.

**On the CPC** the numbers are the same, and a game made for the ZX keeps its coordinates. The
screen of the CPC has more or fewer cells, depending on the video mode: 25 rows, of 40 columns in
mode 1, 80 in mode 2, and 20 in mode 0. `CPC_SCREEN_POSITION` says in which cell of the CPC screen
the row 0 and column 0 of the game go: with `CPC_SCREEN_POSITION LEFT=4`, the 32 columns of a ZX
game are in the middle of the 40 columns of mode 1. See [The Amstrad CPC](17-CPC.md).

## Colours

### Attributes

On the ZX a cell can have only two colours: the *ink*, for the pixels that are drawn, and the
*paper*, for the rest. The two together, with their brightness, are the *attribute* of the cell. In
the picture of the tree, the cells of its trunk are red and those of its leaves are green, but none
is both.

An attribute is written with an ink, a paper and, if you want, `BRIGHT` and `FLASH`, joined with
`|`:

```
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_YELLOW | PAPER_BLUE | BRIGHT
```

| Ink | Paper | |
|---|---|---|
| `INK_BLACK` | `PAPER_BLACK` | |
| `INK_BLUE` | `PAPER_BLUE` | |
| `INK_RED` | `PAPER_RED` | |
| `INK_MAGENTA` | `PAPER_MAGENTA` | |
| `INK_GREEN` | `PAPER_GREEN` | |
| `INK_CYAN` | `PAPER_CYAN` | |
| `INK_YELLOW` | `PAPER_YELLOW` | |
| `INK_WHITE` | `PAPER_WHITE` | |
| `BRIGHT` | | the ink *and* the paper are brighter: not one of them alone |
| `FLASH` | | the ink and the paper change places all the time |

![The colours of the ZX, normal and bright](img/03-colours.png)

- An ink or a paper that you do not write is black.
- The words are in capitals.
- Where the attribute is all that the line has (`ATTR`, `DEFAULT_BG_ATTR`) you can put blanks around
  the `|`. Where it is the value of an argument you cannot: `GAMEAREA_ATTR=INK_WHITE|PAPER_BLACK`.
  If you put them there, only the first word is taken, and there is no error.
- The `COLOR` of an enemy, of the hero or of the bullets is only an ink: `COLOR=INK_RED`. The paper
  is the one of the cells that they pass over.

**On the CPC** there are no attributes: each pixel can have any of the few colours of the palette.
You write the same lines, and RAGE1 looks for the CPC colour of each ZX one. See
[Colour](14-COLOUR.md) and [The Amstrad CPC](17-CPC.md).

### `FG_` and `BG_`

In two directives, `DEFAULT_BG_ATTR` and the `GAMEAREA_ATTR` of `COLOR`, there are other names for
the same colours, which do not sound so much like a Spectrum: `FG_` (foreground) for the ink and
`BG_` (background) for the paper. `BRIGHT_` can go inside the name:

```
	DEFAULT_BG_ATTR	FG_BRIGHT_CYAN | BG_BLACK
```

It is the same as `INK_CYAN | BRIGHT | PAPER_BLACK`, also on the CPC, and there is nothing to gain
or lose in using them. **They do not work anywhere else**: with `ATTR FG_RED | BG_BLACK` in a BTile,
the build stops later, in the C compiler, with `error 20: Undefined identifier 'FG_RED'`.

## Graphics

There are two ways of giving the graphic of a BTile or a sprite. You can draw it in the file, with
two characters for each pixel, `##` where there is ink and `..` where there is not:

```
	PIXELS	..####..####....
	PIXELS	##############..
	PIXELS	..##########....
```

Or you can take it from a PNG image, giving the place and the size, in pixels, of the piece that you
want:

```
	PNG_DATA	FILE=game_data/png/stairs.png XPOS=0 YPOS=0 WIDTH=24 HEIGHT=32
```

The first is good for very small things, and the second for all the rest: you draw all the graphics
in one or two images, with your image editor. The whole explanation is in [BTiles](05-BTILES.md) and
[Sprites](06-SPRITES.md). If the image is a whole set of BTiles, or the map of the game, RAGE1 can
also write the `.gdata` files for you: see [Drawing the map with MAPGEN](15-MAPGEN.md).

## Patches: changing what is already defined

A patch is a block that opens again something that another file has defined, to add to it or to
change it. It is useful when you cannot, or do not want to, touch that other file:

- the file is made by a tool, such as the screens that MAPGEN makes from an image. You put the
  enemies and the items of the screen in a patch, and when you make the map again they are not lost
- the change is for [one machine only](#files-for-one-machine-only-overlays)

This one adds an enemy to the screen `Screen01`:

```
// game_data/patches/map/Screen01.gdata
PATCH_SCREEN NAME=Screen01
	ENEMY	NAME=Ghost3 SPRITE=GhostPNG MOVEMENT=LINEAR \
		XMIN=8 YMIN=8 XMAX=232 YMAX=159 \
		INITX=50 INITY=108 DX=1 DY=2 \
		SPEED_DELAY=1 ANIMATION_DELAY=25 \
		BOUNCE=1 COLOR=INK_GREEN
END_SCREEN
```

A patch begins with a `PATCH_` line and ends with the same `END_` line as the block that it changes.
Its file goes in the directory of `patches/` for its kind. All the patches are read after all the
other files.

| Patch | Changes | Its directory |
|---|---|---|
| `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` | the configuration | `patches/game_config/` |
| `PATCH_BTILE NAME=<name>` ... `END_BTILE` | a BTile | `patches/btiles/` |
| `PATCH_SPRITE NAME=<name>` ... `END_SPRITE` | a sprite | `patches/sprites/` |
| `PATCH_SCREEN NAME=<name>` ... `END_SCREEN` | a screen | `patches/map/` |
| `PATCH_HERO NAME=<name>` ... `END_HERO` | the hero | `patches/heroes/` |

`NAME=` is in capitals here, and it must be the name of something that exists. `PATCH_GAME_CONFIG`
has no name, as there is only one configuration. Do not write a `NAME` directive inside a
`PATCH_BTILE`, `PATCH_SPRITE`, `PATCH_SCREEN` or `PATCH_HERO`: a patch cannot give another name to a
thing.

Inside a patch you write the same directives as in the block. The question is always the same: does
a line *replace* the one that was there, or is it *added* to it? It depends on the patch.

### `PATCH_SCREEN`

Almost all is added:

| Directive | In a patch |
|---|---|
| `OBSTACLE`, `DECORATION`, `HARMFUL` | Added. They are drawn after those of the screen, so over them |
| `ENEMY`, `ITEM`, `CRUMB`, `HOTZONE` | Added |
| `HERO`, `BACKGROUND`, `TITLE`, `DATASET` | The line replaces the one of the screen |
| `DEFINE` | Added. If its `DIGRAPH` is already defined, it replaces that one |
| `SCREEN_DATA` | A new drawing of the whole game area: see below |

A line with the name of an obstacle that the screen already has does not replace it: you get both.

`SCREEN_DATA` lines draw the game area with pairs of characters (see [Screens](07-SCREENS.md)). In a
patch they are a drawing of their own: there must be as many as the game area has rows, and they can
use the `DEFINE` lines of the screen and those of the patch. What they draw is added to the screen,
over all the rest.

### `PATCH_BTILE` and `PATCH_SPRITE`

The result is the same as if you had written the lines of the patch in the original block, in place
of the ones that they change:

| Directive | In a patch |
|---|---|
| `ROWS`, `COLS`, `FRAMES`, `DATASET`, `REAL_PIXEL_WIDTH`, `REAL_PIXEL_HEIGHT` | Replaces the value |
| `PIXELS`, `ATTR`, `MASK`, `CPC_PNG_DATA` | The lines of the patch replace *all* the lines of that kind. You cannot change only one of the 16 rows of a graphic |
| `PNG_DATA` in a BTile | Replaces the pixels and the attributes, also if these were in `ATTR` lines |
| `PNG_DATA` in a sprite | Replaces the pixels |
| `PNG_MASK` in a sprite | Replaces the mask |
| `SEQUENCE` | Replaces the one with the same `NAME`; if there is none, it is added |

This heart is blue in place of red, and the rest of it does not change:

```
PATCH_BTILE NAME=Live
	ATTR	INK_BLUE | PAPER_BLACK | BRIGHT
END_BTILE
```

And this makes the hero of `games/minimal` walk up with four steps, and not two:

```
PATCH_SPRITE NAME=Hero
	SEQUENCE	NAME=WalkUp FRAMES=0,1,0,1
END_SPRITE
```

After a patch the BTile or sprite must still be right: if you change its size, you must also give
all its pixels and colours again.

### `PATCH_HERO`

Each directive replaces the one of the hero, *with all its arguments*. If you only want to change
the lives, you must still say with which BTile they are drawn:

```
PATCH_HERO NAME=Hero
	LIVES	NUM_LIVES=5 BTILE=Live
	HSTEP	1
END_HERO
```

Two directives need more care, because in a patch the values that you leave out do *not* take their
defaults:

- `DAMAGE_MODE`: write `HEALTH_MAX`, `ENEMY_DAMAGE` and `IMMUNITY_PERIOD`, all three.
- `BULLET`: a patch can change the shot of a hero that already has one from the start of the game,
  and must say `INITIALLY_ENABLED=1`; without it the hero cannot shoot. A patch cannot give a shot
  to a hero that has none, nor make the hero find the weapon in the game (`WEAPON_ITEM`) if it was
  not so before. For those, replace the whole file of the hero in an overlay.

### `PATCH_GAME_CONFIG`

| Directive | In a patch |
|---|---|
| `SCREEN`, `DEFAULT_BG_ATTR`, the `*_AREA`, `COLOR`, `CUSTOM_CHARSET`, `GFX_BACKEND`, `BIN_TARGET`, `CPC_MODE`, `CPC_PALETTE`, and all others with only one line in the configuration | The line replaces the old one, with all its arguments: `GAME_AREA TOP=2` alone is an error, as the other three sides are missing |
| `LOADING_SCREEN` | On the CPC it replaces the old one, but if that one had `WAIT_ANY_KEY=1` the game still waits for the key. **On the ZX a patch cannot change the picture**: write the line in the configuration itself, or in a whole configuration file in the overlay |
| `SOUND`, `CPC_SOUND_MAP`, `CPC_COLOR_MAP` | Replaces only the events, or the colours, that the patch names |
| `TRACKER` | Replaces only the arguments that the patch gives. `TYPE` must always be there |
| `GAME_FUNCTION` | Replaces the function of that `TYPE`. If the old one is in a codeset (`CODESET=`), it must still exist in your code. `TYPE=CUSTOM` is added |
| `TRACKER_SONG`, `CRUMB_TYPE` | Added. The name must be new: one that is already there is an error |
| `SINGLE_USE_BLOB` | Not in a patch: the build only sees the ones that are in `game_config/Game.gdata` |
| `BINARY_DATA` | Added |

`games/tutorial` has this one for the ZX Spectrum 128K, which adds the music:

```
PATCH_GAME_CONFIG
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song FX_CHANNEL=1 FX_VOLUME=16
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
	TRACKER_FXTABLE	FILE=game_data/music/soundfx.asm
END_GAME_CONFIG
```

### What a patch cannot do

- **Take something out.** There is no way to remove an obstacle, an enemy or a sound with a patch.
  If it is for one machine, replace the whole file in an overlay.
- **Change a rule.** There is no `PATCH_RULE`, as rules have no name. You can *add* rules: a file
  with normal `BEGIN_RULE` blocks, in `flow/` or in `patches/flow/`. If a rule names something that a
  patch adds (a hotzone, an enemy, a song), it must be in `patches/flow/`: `flow/` is read before.
- **Define the thing.** `PATCH_BTILE NAME=Foo` is an error if there is no BTile `Foo`.

## Files for one machine only: overlays

The same game can be built for several machines. What is different in one of them goes in a
directory with the name of the machine, beside `game_data/`: `zx48/`, `zx128/`, `cpc464/` or
`cpc6128/`. Inside, the directories are the same as in the game:

```
mygame/
    game_data/
        game_config/Game.gdata                      PLATFORM zx48
        btiles/Tree.gdata
        png/title.png
    game_src/
        menu.c
        keys.h
    cpc464/
        game_data/
            patches/game_config/cpc464.gdata        added
            btiles/Tree.gdata                       in place of the one of the game
        game_src/
            keys.h                                  in place of the one of the game
```

When the game is built for that machine, these files are copied over the ones of the game: **a file
with the same path replaces the one of the game, and a file with a new path is added**. For the
other machines, it is as if the directory did not exist.

To choose the machine, say it in the build:

```
make build                      # the one of PLATFORM in Game.gdata: zx48
make build PLATFORM=cpc464      # with the files of cpc464/ over the others
```

For a machine that is not the one in `Game.gdata`, there must be a `game_data` directory in the
overlay: in this way the game says that it is ready for that machine. An overlay with only
`game_src` is not enough. If all that you have to say is that, a patch like this one is a good
start:

```
// cpc464/game_data/patches/game_config/cpc464.gdata
PATCH_GAME_CONFIG
	CPC_MODE		1
	CPC_SCREEN_POSITION	LEFT=4
	CPC_PALETTE		0,3,13,24
END_GAME_CONFIG
```

You do not write `PLATFORM` in it: the build already knows.

There are three ways of using an overlay:

- **A patch.** The best for small changes, as you write only what is different. The one for the ZX
  Spectrum 128K of `games/tutorial` puts each screen in a dataset:

  ```
  // zx128/game_data/patches/map/datasets.gdata
  PATCH_SCREEN NAME=Bedroom
  	DATASET		0
  END_SCREEN

  PATCH_SCREEN NAME=Garden
  	DATASET		1
  END_SCREEN
  ```

- **A file in place of another**, when there is something to take out, or when almost all is
  different. The new file must be complete, as the old one is not read at all. `games/default_jsp`
  has a whole `Game.gdata` for the CPC 464, without the ZX loading screen. It is also the way for
  images, songs and C files. A file with nothing but a comment in it takes the old one out of the
  game.
- **A new file**, for something that only that machine has: `games/tutorial` adds a rule with a
  sound effect of the 128K in `zx128/game_data/flow/Music.gdata`.

`games/overlay_shadow` is the smallest example of all: its heart is red in the game, and yellow in
the file that `zx128/` puts in its place.

One small file for each thing makes overlays easier: you replace one tree, and not all the BTiles.

## When datagen finds an error

`make build` first reads all the `.gdata` files. If there is something wrong it stops there, after a
few seconds:

```
Reading configuration...
Adding default build features...
Reading input data files...
Syntax error: build/game_data/btiles/Live.gdata, line 3: 'ROW	1' not recognized (BTILE section)
make[2]: *** [Makefile.common:478: data] Error 25
make[1]: *** [Makefile:201: build] Error 2
```

The lines that begin with `make` only say that the build has stopped. The one that matters is **the
one before them**. It says:

- the file: `build/game_data/...` is the copy that the build has made of your `game_data/...`.
  Correct yours, not the copy. If the machine has an overlay, the file can be the one of the overlay
- the line: for a long line cut with `\`, the last of its pieces
- what datagen has read, and in which kind of block it was

The messages are in the terminal, but not in the file `build.log` that the build leaves in your
game.

There are three kinds of errors, and it helps to know which one you have.

### Errors in one line

datagen stops at the first one: when you correct it, there may be another. All the "Syntax error"
messages are of this kind, and those that begin with the name of a directive, or of the block, and
say the file and the line:

```
Syntax error: build/game_data/btiles/Live.gdata, line 2: 'NAME	Árbol' not recognized (BTILE section)
PATCH_BTILE: build/game_data/patches/btiles/heart.gdata, line 1: 'Lives' is not the name of an existing BTILE
```

"not recognized" means that this line cannot be in this block: the directive is not well written, or
belongs to another kind of block, or what goes after it is not what it wants.

### Errors in a block

They come out at the `END_` line, when datagen has the whole block and something is missing in it,
or left over. They stop the build too. They say the name of the thing, but not always the file:

```
Btile 'Live' should have 8 PIXELS elements
```

### Errors between blocks

At the end, when all has been read, datagen looks at whether the pieces fit. Here it does not stop
at the first error: it shows them all, and then how many they are.

```
Running consistency checks...
Screen 'Screen01': undefined btile 'Lives'
Hero 'Hero': LIVES: undefined BTILE 'Lives'
*** 2 errors were found in configuration
```

"undefined" means that a name is used and nobody has defined it: it is not written in the same way
in the two places, or the file that defines it is not in its directory.

Read them from the first one. One mistake can make several errors: a BTile without its `END_BTILE`
does not exist, so it is also "undefined" in all the screens that use it.

### Warnings that do not stop the build

A line like these, after "Generating game data...", is a mistake in your files, though the build
goes on:

```
Use of uninitialized value in sprintf at .../lib/RAGE/Datagen/Screens.pm line 285.
Argument "0x10" isn't numeric in sprintf at .../lib/RAGE/Datagen/Screens.pm line 285.
```

The first says that an argument is missing, or not well written (`COLUMN=` and not `COL=`, `ROW = 8`
and not `ROW=8`), and that it counts as 0. The second, that a number is not a number, or that it is
in hexadecimal where it cannot be. The file that they name is one of RAGE1, not one of yours, but
its name helps: `Screens.pm` is about a screen, `Entities.pm` about the hero or the items. Look at
the last things that you wrote.

### Errors of the C compiler

datagen copies some words into the C code as you wrote them: colours, the names of flags, events and
sounds, the names of your functions. If one is not right, the error comes later, from the compiler,
and talks about a file that you have not written:

```
build/generated/game_data.c:72: error 20: Undefined identifier 'FG_RED'
```

Look for that word in your `.gdata` files.

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `Syntax error: ... not recognized (... section)` | The directive is not of this block, is not in capitals, or there are two in one line | Compare it with the chapter of that block |
| `... not recognized (global section)` | There is a directive outside of any block, or something after `BEGIN_SCREEN` in its line | Put it inside; the name goes in a `NAME` line |
| `BTILE: ..., line 1: BEGIN_BTILE without END_BTILE` | The block is not closed in its file | Add its `END_` line |
| `Syntax error: ... '\' line continuation at the end of the file` | The last line of the file ends in `\` | Take it out |
| `duplicate BTILE name 'Tree01'` | Two blocks with the same name; perhaps you copied a file | Change one of the names |
| `a HERO is already defined, there can be only one` | There are two `BEGIN_HERO`; perhaps an overlay adds a file with another name, and does not replace the first | Give both files the same path |
| `undefined btile '"Tree01"'` | The value has quotes | Take them out |
| Something is in row 0 or column 0, and should not be | Its argument is not well written, or is in hexadecimal | See [Arguments](#arguments) and [Numbers](#numbers) |
| After you cut a line in two, an argument has a wrong value | There is no blank before the `\`, so two arguments are now one | Put a blank there |
| `MODE=MONO` with a paper that is black, and not the one you wrote | There are blanks in `GAMEAREA_ATTR` | `GAMEAREA_ATTR=INK_WHITE\|PAPER_BLUE` |
| A file that you have added has no effect | It is not in one of the directories that are read | See [Files](#files) |
| `** Error: game '...' does not declare an overlay for platform 'cpc464'` | There is no `cpc464/game_data/` | Create it, with a patch as in [the example](#files-for-one-machine-only-overlays) |

## See also

- `games/default`: a patch of a screen, in `game_data/patches/map/`
- `games/tutorial`: overlays with patches, for `zx128` and `cpc464`
- `games/default_jsp`: overlays that replace whole files
- [All the directives](19-REFERENCE.md), in tables
- [What a game is made of](02-GAME-LAYOUT.md)

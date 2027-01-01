# Drawing the map with MAPGEN

[Manual](README.md) · previous: [Colour](14-COLOUR.md) · next: [Memory](16-MEMORY.md)

You can write the screens of your game by hand, with one line for each wall, as in
[Screens](07-SCREENS.md). Or you can draw the whole map as one picture in an image editor, and
let a tool, MAPGEN, write the screens for you: the walls, the items, the doors, and the rules that
take the hero from one screen to the next. This chapter explains how to prepare the images, how to
run the tool, and how to add the rest by hand.

![The map of games/mapgen: six screens in one image](img/15-map.png)

(The blue lines and the names are not in the image. They show where each screen is.)

## In short

You need two PNG images, and a text file for each one:

| File | What it is |
|---|---|
| `test-tiles.png` | The **tileset**: the graphics that you use to build the map |
| `test-tiles.tiledef` | A list of the graphics in the tileset: name, position and size |
| `map.png` | The **map**: all the screens, side by side, drawn with those graphics |
| `map.mapdef` | A list of the screens: name, title, and where the hero starts |

Put the four in `game_data/png/`. Then, in the directory of your game:

```
rage1/tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
	--game-area-top 1 --game-area-left 1 \
	--hero-sprite-width 16 --hero-sprite-height 16 \
	--auto-hotzones --generate-check-map \
	--game-data-dir game_data \
	game_data/png/test-tiles.png game_data/png/map.png
```

MAPGEN writes the BTiles, the screens and the rules into `game_data`, as ordinary GDATA files, and
you build the game as always. This is the second screen of the map above, in the game:

![The Corridor screen of games/mapgen, running](img/zx-mapgen-3.png)

The files of the examples are those of `games/mapgen`, where the map has a longer name.

## Step 1: the tileset

Draw your scenery in a PNG, on a grid of **cells** of 8x8 pixels. A **BTile** is a graphic made of
one or more cells (see [BTiles](05-BTILES.md)). This is `test-tiles.png` enlarged, with the numbers
of its columns and rows of cells:

![The tileset with its grid of cells](img/05-tiles.png)

- Use the 15 colours of the ZX, and no more than two in each cell. The rules are in
  [BTiles](05-BTILES.md). For the CPC you can [draw with its colours](#the-colours-on-the-cpc).
- Paint the background in pure black.
- You can have several tilesets, each one with its `.tiledef`.

### The .tiledef file

It has the same name as the PNG, with `.tiledef` instead of `.png`, and is in the same directory.
Each line is a BTile:

```
# name          row col width height type
candy           0 0 2 2 item
candy_holder    0 2 2 2 decoration
desk            0 12 4 3 obstacle
bed             4 0 5 3 obstacle
wall_1x1        4 5 1 1 obstacle
wall_4x2        4 5 4 2 obstacle
redpill         4 9 1 1 crumb type=RedPill
```

| Field | Needed? | What it is |
|---|---|---|
| name | yes | Letters, digits and `_`. It cannot be repeated in the file |
| row, col | yes | The top left cell. The first cell of the image is 0 0 |
| width, height | yes | The size in cells. **The width goes first** |
| type | no | What it is on the map: see below. Default `obstacle` |
| `type=<name>` | for a crumb | The name of its `CRUMB_TYPE` in the game configuration |

The types are:

| Type | What MAPGEN writes on the screen | More about it |
|---|---|---|
| `obstacle` | `OBSTACLE` | [Screens](07-SCREENS.md) |
| `decoration` | `DECORATION` | [Screens](07-SCREENS.md) |
| `harmful` | `HARMFUL` | [Screens](07-SCREENS.md) |
| `item` | `ITEM` | [Items and crumbs](10-ITEMS.md) |
| `crumb` | `CRUMB` | [Items and crumbs](10-ITEMS.md) |

Fields are separated by blanks. Empty lines are ignored, and also all that follows a `#`.

Two BTiles can share cells, as `wall_1x1` and `wall_4x2` above. MAPGEN tries the largest ones
first, and a large BTile takes less memory than many small ones.

## Step 2: the map

Draw all the screens in one PNG, side by side, as in the first picture of this chapter. Copy the
graphics from the tileset and paste them **on the grid of 8x8 pixels**. The width of the map must be
a multiple of the width of a screen, and the height a multiple of its height. With screens of 24x16
cells, that is, 192x128 pixels, a map of 3x2 screens has 576x256 pixels.

- The empty space is pure black (`000000`), or transparent, which MAPGEN reads as black.
- Nothing else can be on the map: no text, no retouched pixels, no enemies. Each cell that is not
  black must be equal to a cell of the tileset, also in its colours.
- You can mirror or rotate a graphic when you paste it. MAPGEN recognises it, and writes the BTile
  that is needed. With `--cpc-colors` it [must be in a tileset](#the-colours-on-the-cpc).
- A graphic must be whole inside one screen. If the border between two screens cuts it, its cells are
  placed as obstacles, whatever its type.
- An all-black screen is not a screen of the game: nothing is written for it. A screen that only has
  hotzones drawn on it is not one either.

> An **obstacle** of fewer than 6 cells (a chair of 2x2, for example) is not looked for whole. It is
> placed as separate BTiles of one cell. It looks the same in the game. The other types are looked
> for whole at any size. And because any cell of the tileset can be recognised by itself, a cell
> without a line in the `.tiledef` is an obstacle too.

### Drawing the map with Tiled

[Tiled](https://www.mapeditor.org/) is a free map editor, and it makes this step much easier than an
image editor: you choose graphics of your tilesets and paint with them, always on the grid. MAPGEN
does not read Tiled's own files: you export the map as a PNG image. The names below are those of Tiled 1.12.

1. **Make the map**: *File > New > New Map...*, with orientation `Orthogonal`, a `Fixed` size, and
   tiles of 8 px x 8 px. The size of the map is in cells and counts all its screens: 3x2 screens of
   24x16 cells are 72x32 tiles.
2. **Add each tileset**: *File > New > New Tileset...*, of type `Based on Tileset Image`. The image
   is the same PNG that you give to MAPGEN. The tiles are of 8 px x 8 px, `Margin` and `Spacing` are 0,
   and `Use transparent color` is off.
3. **Draw** on a tile layer. In the *Tilesets* view, drag over all the cells of a graphic, and place it
   with the *Stamp Brush* (`B`). `X` and `Y` mirror it, and `Z` rotates it: MAPGEN recognises it, but [not
   with `--cpc-colors`](#the-colours-on-the-cpc). Leave the empty space without tiles: it is transparent in
   the image, and MAPGEN reads it as black.
4. **Export the image**: *File > Export As Image...*, to `game_data/png/map.png`, with `Use current
   zoom level` and `Draw tile grid` off. The image must have the exact size of the map: 72x32 tiles are
   576x256 pixels. A layer that is hidden in Tiled, for example one with the doors, is not in the image,
   and nothing tells you: show all the layers before you export.
5. **Run MAPGEN** on that image, as in [step 4](#step-4-run-mapgen).

To see where each screen ends, go to *Edit > Preferences*, `Interface`, and set the `Major grid` to the
size of a screen, here 24 by 16 tiles. Those lines of the grid are stronger. They are not in the image.

**The hotzones that you draw** (see [below](#doors-that-you-draw)) can be tiles too. Make a PNG of
8x8 pixels, all in the colour of the hotzones (`00FF00`), and add it to Tiled as one more
tileset. Paint the doors with it on a layer of their own, on top of the others. **Don't give that PNG to
MAPGEN**, and don't put that cell in your tilesets, or it is taken for a BTile. The rectangles of
Tiled's object layers don't work for this: they are not filled with a plain colour.

**From the command line**, `tmxrasterizer`, a tool that comes with Tiled, makes the same image without
opening the editor:

```
QT_QPA_PLATFORM=offscreen tmxrasterizer --no-smoothing map.tmx game_data/png/map.png
```

`map.tmx` is the map as Tiled saves it. `QT_QPA_PLATFORM=offscreen` is for a computer without a
screen, such as a server. The hidden layers are left out here too. You can put the command
[in the Makefile](#running-it-from-the-makefile).

### The .mapdef file

It gives a name and other data to each screen. It has the same name as the map, with `.mapdef`
instead of `.png`. Each line is a screen:

```
# row col values
0 0 name=StartScreen title=The_Start hero.startup_xpos=28 hero.startup_ypos=28
0 1 name=Corridor title=The_Corridor hero.startup_xpos=28 hero.startup_ypos=28
1 0 hero.startup_xpos=58 hero.startup_ypos=58
```

| Field | Needed? | What it is |
|---|---|---|
| row, col | yes | The position of the screen on the map, in screens. The first is 0 0 |
| `name=` | no | The name of the screen. Without it, `AutoScreen_<row>_<column>`: `AutoScreen_001_000` |
| `title=` | no | The title that the game shows. Write `_` for each space |
| `hero.startup_xpos=`, `hero.startup_ypos=` | **yes** | Where the hero starts on that screen, in pixels. The build stops if a screen has none |
| `dataset=` | in 128K games | The number of the dataset, the group of screens in memory: see [Memory](16-MEMORY.md) |
| `<key>=<value>` | no | Any other pair is written on the screen as a line `KEY value` |
| `<line>.<key>=<value>` | no | Pairs with the same word before the dot are written in one line: `LINE KEY=value KEY=value` |

- A value cannot have spaces in it, and there are none around the `=`. MAPGEN stops if it finds a word
  without `=`.
- Don't use a screen name twice: MAPGEN stops if two screens have the same one.
- Empty lines are ignored, and also all that follows a `#`.

The file is optional for MAPGEN, but the game needs the position of the hero, so in practice you
always write it, with a line for each screen that is not empty.

## Step 3: the doors

A **hotzone** is an invisible rectangle that does something when the hero is over it (see
[Screens](07-SCREENS.md)). A door between two screens is two hotzones, one on each side, and two
[rules](11-RULES.md) that take the hero to the other side. MAPGEN makes them all, in one of
two ways.

### Automatic doors: --auto-hotzones

With `--auto-hotzones`, a door is a **hole in the wall between two screens**: a part of the border
with no obstacle at either side. You draw nothing. This is the hole between `StartScreen` and `Corridor`, enlarged:

![The hole between two screens, with a hotzone at each side of the border, and the two places where the hero appears](img/15-door.png)

- In green, the two hotzones, 8 pixels wide, one at each side of the border (the blue line).
- In yellow, where the hero appears when he goes to the right. He is just outside the other hotzone,
  so he does not come back at once. In magenta, where he appears when he goes to the left.
- He keeps his height: going left or right only changes his X, and going up or down only his Y.

What closes a hole is an **obstacle**. The floor can have decorations, items or crumbs: the door is made
all the same. A floor tile must be a `decoration` in its `.tiledef`: the cells that are not there are
obstacles.

MAPGEN makes a door only **where the hero fits**:

- The hole must be as large as the hero, or more.
- On the other side, the place where he appears must be free: the width of the hotzone plus the size of the
  hero, 24 pixels from the border for a hero of 16. Don't put obstacles there, nor `harmful` BTiles. If
  only a part is free, the door is only there.
- **The best door has the same hole in the walls of the two screens.** If only one of them has a wall, the
  hero can come to the border from beside the hole. Then MAPGEN makes the hotzone shorter, so that he
  only goes through where he fits. For that, the hole must be 3 cells or more for a hero of 2 (in
  pixels, twice the hero less 9).

When it cannot do it well, MAPGEN gives a [warning](#common-mistakes) with the place. Each way
of a door is looked at on its own: if he can go but not come back, the warning is about the way back.

There is no automatic door where you have [drawn a hotzone](#doors-that-you-draw) next to the border. If you
don't want a door, close the wall with an obstacle.

### Doors that you draw

You can also draw a hotzone on the map: a filled rectangle of bright green (`00FF00`), or of the
colour that you give in `--hotzone-color`. This works with and without `--auto-hotzones`.

![A map with a green rectangle on each border between two screens](img/demo-map-3x2-screens-24x16-with-switch-zones.png)

| You draw it | You get |
|---|---|
| Across the border of two screens | A door: a hotzone on each side, and the two rules |
| Inside one screen | A hotzone without rules. You write the rules: a trap, a switch, a stair to another floor... |
| Over more than two screens | An error |

- It can start at any pixel, not only on the grid. Its smallest size is 4x4 pixels, and its largest,
  one screen. MAPGEN stops if it finds a smaller one.
- Keep the hotzones that you draw apart from each other. Two that touch can come out as one, or
  with other sizes, and one that is too small and touches a larger one is ignored with no message.
- The rest of the cells that it touches must be black.
- The green rectangle in the middle of the second screen is a hotzone inside one screen.
- A door needs 5 pixels or more on each side of the border: the hero is not over a narrower one. And it
  takes him to the other side also if there is a wall in the way, or an obstacle where he appears. MAPGEN warns you of both things,
  but it writes the door as you drew it.
- A hotzone on a screen without BTiles, or across the border with one, is left out. MAPGEN tells you
  which one.
- Your graphics can have bright green: the pixels of a BTile are never part of a hotzone. But if a
  tileset has cells of only bright green and black, a cell of a hotzone can be equal to one of them,
  and MAPGEN takes it for that BTile, not for the hotzone. Then choose another colour for
  the hotzones with `--hotzone-color`, one that you don't use in any graphic. MAPGEN warns you if the
  cell is all green, but not if it has some black.

## Step 4: run MAPGEN

**Run it from the directory of your game**, and write the names of the images from there, beginning
with `game_data/`. MAPGEN writes these names as they are in the BTiles, and the build looks for them
from the directory of the game.

Give it the map and all the tilesets, in any order. The image without a `.tiledef` is the map.

### Required options

| Option | What it is |
|---|---|
| `--screen-cols <n>` | Width of each screen of the map, in cells, 1 to 80: see [below](#the-size-of-the-screens) |
| `--screen-rows <n>` | Height of each screen of the map, in cells, 1 to 25 |
| `--game-area-top <n>` | First row of the game area, 0 to 24: the same as `TOP` of `GAME_AREA` |
| `--game-area-left <n>` | First column of the game area, 0 to 79: the same as `LEFT` of `GAME_AREA` |
| `--hero-sprite-width <n>` | Width of the hero's sprite, in pixels: its `COLS` x 8 |
| `--hero-sprite-height <n>` | Height of the hero's sprite, in pixels: its `ROWS` x 8 |
| `--game-data-dir <dir>` | Where to write the files, usually `game_data` |

The game area is the part of the screen where the game happens. You set it in the
[game configuration](04-GAME-CONFIG.md). The screens of the map must fit in it. If you change the
game area or the size of the hero, run MAPGEN again.

### The size of the screens

A screen of the map can be as large as the screen of the machine:

| Machine | Columns x rows, at most |
|---|---|
| ZX | 32x24 |
| CPC, modes `1`, `1_MONO` and `1_IMASK` | 40x25 |
| CPC, mode `2` | 80x25 |
| CPC, modes `0` and `0_IMASK` | 20x25 |

- With `CPC_SCREEN_POSITION`, the CPC has fewer: take `LEFT` from the columns and `TOP` from the rows
  (see [The Amstrad CPC](17-CPC.md#cpc_screen_position-where-the-game-is-on-the-screen)).
- MAPGEN does not know the machine, so it accepts up to 80x25 always. It is the build that checks
  the sizes. `GAME_AREA` must fit on the screen of the machine. If the screens of the map are larger
  than that screen, the build stops. If they are larger only than `GAME_AREA`, it goes on, with a
  warning for each thing that has nothing in it: **look at the warnings**, because those things will
  not be seen. What is only partly out of it is cut, and there is no warning.
- **A game for the ZX and the CPC** can have one map for both, with screens that fit on the smaller
  one: up to 32x24, or up to 20 columns if the CPC game is in mode 0.
- Or it can have a map for each machine. Run MAPGEN a second time with the map of the CPC, its sizes,
  and `--game-data-dir cpc464/game_data`: the files go to the
  [overlay](17-CPC.md#one-game-for-the-zx-and-the-cpc-overlays) of the CPC 464. Give the screens the
  same names in the two `.mapdef` files, so that those of the CPC take the place of the others.

### The colours on the CPC

A map and its tilesets can be drawn in two ways for the CPC:

| You draw with | Option | Modes | In each cell |
|---|---|---|---|
| The 15 colours of the ZX | none | `1`, `1_IMASK`, `1_MONO`, `2` | 2 colours |
| The 27 colours of the CPC | `--cpc-colors` | `0`, `0_IMASK`, `1`, `1_IMASK` | any colours of the palette |

**With the colours of the ZX**, the same map works for the ZX and the CPC. MAPGEN writes the ZX art
(`PNG_DATA`), and in the modes `1` and `1_IMASK` you choose the colours with
[`CPC_COLOR_MAP`](17-CPC.md#cpc_color_map-which-cpc-colour-is-each-zx-colour). MAPGEN turns any other colour into
the nearest one of the ZX, and then it can take two tiles for the same one. The modes `0` and `0_IMASK` don't
draw this art.

**With `--cpc-colors`**, MAPGEN writes CPC art,
[`CPC_PNG_DATA`](17-CPC.md#art-for-the-cpc-cpc_png_data):

- **Choose the palette first**, and draw the map and all the tilesets only with its colours. Their RGB values are in
  [the table of the CPC colours](17-CPC.md#what-changes-if-you-know-the-zx): each of red, green and blue is `00`,
  `80` or `FF`. MAPGEN takes any other value as the nearest one, with a warning. It does not look at the palette:
  the build stops if a colour is not in it.
- The empty space of the map is black, as always. The game shows it in the colour of pen 0.
- **Each graphic must be in a tileset as it is on the map.** MAPGEN does not rotate or mirror them, because
  `CPC_PNG_DATA` cannot do it. To use them rotated or mirrored, make another tileset with them, and give it to
  MAPGEN too. These tools write it, with its `.tiledef`, in the directory where you run them:

```
cd game_data/png
../../rage1/tools/tileset-rotate.sh -r tiles.png	# to the right, in tiles_rr.png (-l: to the left)
../../rage1/tools/tileset-mirror.sh -h tiles.png	# left and right, in tiles_mh.png (-v: up and down)
```

- A graphic that is in no tileset is an error. One that has only bright green and black can look like a
  hotzone. If you have graphics like that, choose another colour for the hotzones with `--hotzone-color`, one that
  you don't use in any graphic.
- `--coalesce-tiny-btiles` cannot be used with it, because its BTiles are in no tileset. [To save
  memory](#to-save-memory), put larger BTiles in the `.tiledef`, or use `--auto-tileset-btiles`.
- `--hotzone-color` and `--auto-hotzone-bgcolor` are among the 27 colours too.
- The ZX and the modes `1_MONO` and `2` don't draw CPC art. If the game is also for them, it needs two maps: see
  [above](#the-size-of-the-screens).

### Optional ones

| Option | Default | What it does |
|---|---|---|
| `--auto-hotzones` | no | Makes doors in the holes between screens |
| `--auto-hotzone-bgcolor <RRGGBB>` | any | Makes doors only in the holes that are all of this colour |
| `--auto-hotzone-width <n>` | 8 | Width of the automatic hotzones, in pixels, on each side of the border: 5 or more |
| `--hotzone-color <RRGGBB>` | `00FF00` | The colour of the hotzones that you draw |
| `--cpc-colors` | no | The map and the tilesets have the colours of the CPC: see [above](#the-colours-on-the-cpc) |
| `--generate-check-map` | no | Draws an image with all that was recognised: see [below](#step-5-look-at-the-check-map) |
| `--coalesce-tiny-btiles` | no | Joins neighbour BTiles of one cell into larger ones, to save memory: see [below](#to-save-memory) |
| `--auto-tileset-btiles` | no | Also looks for parts of the BTiles of the tileset: see [below](#to-save-memory) |
| `--generate-btile-report <file>` | no | Writes a text file with the BTiles that each screen uses, and how many times |
| `--use-tileset-cache` | no | Reads the prepared tilesets from a file, to go faster: see [below](#to-go-faster-with-large-tilesets) |
| `--update-tileset-cache` | no | Writes that file |
| `--tileset-cache-file <file>` | `mapgen-tileset-cache.gz` | The name of that file |

The colours must be among the 15 of the ZX (their table is in [BTiles](05-BTILES.md)), or the 27 of the CPC with
`--cpc-colors`. You can write
them in capitals or in lower case: `00FF00` or `00ff00`.

## Step 5: look at the check map

With `--generate-check-map` you get `game_data/check/<map>-check-map.png`, the map as MAPGEN
understood it:

![The check map of games/mapgen](img/15-check-map.png)

| Outline | What it is |
|---|---|
| White | A screen |
| Red | A BTile: obstacle, decoration or harmful |
| Blue | An item |
| Yellow | A crumb |
| Green | A hotzone |

Compare it with your map. Look for a door that is missing, a door that you did not want (a hole in a
wall), and large things that are cut into many small squares, which take more memory.

## What MAPGEN writes

| File, in `--game-data-dir` | What is in it |
|---|---|
| `btiles/auto_<name>.gdata` | One BTile. Only those that the map uses |
| `map/<screen>.gdata` | One screen |
| `flow/<screen>.gdata` | The rules of the doors of that screen |
| `check/<map>-check-map.png` | The check map |

A screen looks like this (some lines are left out):

```
BEGIN_SCREEN
	NAME	Corridor
	DATASET	0
	HERO	STARTUP_XPOS=28 STARTUP_YPOS=28
	TITLE	"The Corridor"
	OBSTACLE	NAME=GeneratedBTile_39	BTILE=test_tiles_r0_wall_4x2	ROW=8 COL=1 ACTIVE=1 CAN_CHANGE_STATE=0
	CRUMB	NAME=GeneratedBTile_45	TYPE=RedPill ROW=10 COL=17
	HOTZONE	NAME=GeneratedHotzone_0	X=8 Y=24 PIX_WIDTH=8 PIX_HEIGHT=32
END_SCREEN
```

And the rule of a door:

```
BEGIN_RULE
	SCREEN	StartScreen
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_0
	DO	WARP_TO_SCREEN DEST_SCREEN=Corridor DEST_HERO_X=16
END_RULE
```

- BTiles are named after the file and the line of the `.tiledef`: `test_tiles_r0_bed` is `bed` of
  `test-tiles.png`. A mirrored or rotated one has another code in the middle, for example `r0mv` or
  `r1`. One cell alone is named after its position: `test_tiles_r0_cell_r004c005`.
- `GAME_CONFIG` must have a `CRUMB_TYPE` for each type of crumb. If one is missing, MAPGEN tells
  you the line that you have to add:

```
	CRUMB_TYPE	NAME=RedPill BTILE=test_tiles_r0_redpill
```

- An item takes the name of its BTile, and all the items of a game must have different names. So
  the same item can be only once on the whole map.

## Adding things by hand

Enemies, backgrounds and most of the rules are not on the map. **Don't write them in the generated
files: MAPGEN writes those again each time.** Put them in files of yours:

**Things on a screen**, in a patch. `PATCH_SCREEN` adds lines to a screen that is already defined.
For example, in `game_data/patches/map/StartScreen.gdata`:

```
PATCH_SCREEN NAME=StartScreen
	ENEMY	NAME=Ghost1	SPRITE=Ghost COLOR=INK_MAGENTA \
		MOVEMENT=LINEAR XMIN=24 YMIN=88 XMAX=160 YMAX=88 INITX=60 INITY=88 DX=1 DY=0 \
		SPEED_DELAY=1 ANIMATION_DELAY=10 BOUNCE=1
	BACKGROUND	BTILE=Floor ROW=3 COL=3 WIDTH=18 HEIGHT=12 PROBABILITY=40
END_SCREEN
```

A patch can have any line of a screen: `ENEMY`, `BACKGROUND`, `HOTZONE`, `OBSTACLE`... More in
[The GDATA files](03-GDATA-FILES.md). The position of the hero cannot be added in this way: it must
be in the `.mapdef`.

**Rules**, in any file of `game_data/flow/` that does not have the name of a screen, for example
`game_data/flow/MyRules.gdata`. A rule that names something of a patch, such as a hotzone that you
have added in `game_data/patches/map/`, must go in `game_data/patches/flow/`: the files of `flow/` are
read before the patches.

**BTiles and whole screens** of yours, in files with other names in `game_data/btiles/` and
`game_data/map/`. The game can have both kinds of screens.

MAPGEN never deletes a file. If you change the name of a screen or take it out of the map, delete its
old files in `map/` and `flow/` yourself, or the old screen will still be in the game. The same goes
for the files `btiles/auto_*` that are no longer used, though these do no harm.

## Running it from the Makefile

If your game was made with `make new-game`, write a file `Makefile.custom` in its directory. The
`Makefile` of the game reads it:

```
# writes the screens from the map image
map:
	$(RAGE1DIR)/tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
		--game-area-top 1 --game-area-left 1 \
		--hero-sprite-width 16 --hero-sprite-height 16 \
		--auto-hotzones --generate-check-map \
		--game-data-dir game_data \
		game_data/png/test-tiles.png game_data/png/map.png
.PHONY: map
```

Then `make map` writes the screens and `make build` builds the game. The lines under `map:` must
begin with a tab. If you want each `make build` to run MAPGEN first, add this line:

```
build: map
```

If you draw the map [with Tiled](#drawing-the-map-with-tiled), these lines make the image again when
`map.tmx` or the tileset changes, before MAPGEN runs:

```
map: game_data/png/map.png
game_data/png/map.png: map.tmx game_data/png/test-tiles.png
	QT_QPA_PLATFORM=offscreen tmxrasterizer --no-smoothing map.tmx $@
```

## To save memory

Each BTile that is placed on a screen takes memory, and a map drawn by hand has many pieces of one
cell. Two options help:

- `--coalesce-tiny-btiles` takes the obstacles of one cell that are left, and joins those that form
  a rectangle of 6 cells or more into a new BTile, called `synth_<map>_<number>`. In
  `games/mapgen`, the screens go from about 60 to 120 BTiles each to about 20 to 50. This is
  the one to try first.
- `--auto-tileset-btiles` also looks for any part of 6 cells or more of each BTile of the `.tiledef`.
  It finds large pieces that you did not list, but MAPGEN is slower.

The game looks the same with them. `--generate-btile-report` shows what each screen uses. And you can
always add larger BTiles to the `.tiledef`: a wall of 4x2 instead of 1x1.

## To go faster with large tilesets

Before it looks at the map, MAPGEN prepares all the BTiles, in all their positions. If this takes
long, keep the result in a file:

```
rage1/tools/mapgen.pl --use-tileset-cache --update-tileset-cache (the other options and files)
```

The first time, the file does not exist: you see a warning, MAPGEN does all the work, and writes it.
The next times it reads it. **It does not notice that you changed or added a tileset or a
`.tiledef`: delete the file when you do.** A file made with `--cpc-colors` is not used without
it, nor the other way round: you see a warning.

## BTILEGEN: only the BTiles

If you want to place your BTiles by hand, but not to write their definitions, there is a smaller tool,
`btilegen.pl`. It reads the same tilesets and `.tiledef` files, and prints a BTile for each line:

```
rage1/tools/btilegen.pl game_data/png/test-tiles.png > game_data/btiles/tiles.gdata
```

This is the result for the line `bed 4 0 5 3 obstacle`:

```
BEGIN_BTILE
	NAME	bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/test-tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

- You can give it several PNG files. Each one needs its `.tiledef`.
- Run it from the directory of the game too, for the same reason.
- It ignores the types: you decide what each BTile is when you place it.
- For [CPC art](#the-colours-on-the-cpc), add `--cpc-colors`: it writes `CPC_PNG_DATA` instead of `PNG_DATA`.
- You don't need it for MAPGEN, which writes its own BTiles.

## Common mistakes

| What you see | Cause | What to do |
|---|---|---|
| The list of options (`Usage: ...`) | A required option is missing or misspelt, or there are fewer than two images | Check the options |
| `--screen-cols must be in 1-80 range` (or another option) | A value out of its range | Correct it |
| `** Error: all PNG files except the main map must have associated .tiledef files`, and a list | A tileset without `.tiledef`, or with another name | Give it one with the same name, in the same directory |
| `** Error: there is no main map: all PNG files have an associated .tiledef file` | You gave no map | Add the map. It must not have a `.tiledef` |
| `--hotzone-color must be one of the 15 ZX colors` (or `--auto-hotzone-bgcolor`) | The colour is not one of the ZX, or is not written as `RRGGBB` | Take it from the table in [BTiles](05-BTILES.md) |
| `--hotzone-color must be one of the 27 CPC colors` (or `--auto-hotzone-bgcolor`) | The same, with `--cpc-colors` | Each of its parts is `00`, `80` or `FF` |
| `--coalesce-tiny-btiles can not be used with --cpc-colors` | Its BTiles are in no tileset | Take it out: see [The colours on the CPC](#the-colours-on-the-cpc) |
| `** WARNING: game_data/png/map.png: color 7F7F10 is not a CPC color` | With `--cpc-colors`, a colour that the CPC does not have | Nothing, if the colour that it says is right. If not, change it in the image |
| `** Error: dimensions of PNG map file ... are not a multiple of 8` | The size of the map is wrong | Make it an exact number of cells |
| `** Error: cell columns of PNG map file ... (72) must be a multiple of screen width (30 columns)` (or rows) | `--screen-cols` or `--screen-rows` is wrong, or the map is | Correct the one that is wrong |
| `--auto-hotzone-width must be 5 or more: the hero is not over a narrower HOTZONE` (or `112 or less: the hero must fit in the screen next to the HOTZONE`) | The automatic hotzones would be too narrow, or too wide for the screen | Use 8, which is the default |
| `** Error: The following main map cells (row,col) could not be identified as BTILEs:` and `Cell (2,23) (pixel x=184,y=16) matches no BTILE` | A graphic is out of the grid, has other colours, or is not in the tileset; or a hotzone has another colour | Go to that pixel of the map in your editor. If there are many, the whole graphic is probably moved by some pixels. With `--cpc-colors`, a graphic that is rotated or mirrored must be in a tileset [like that](#the-colours-on-the-cpc) |
| `** Error: The areas of the HOTZONE color at the following main map cells (row,col) are too small for a HOTZONE` and `Cell (4,5) (pixel x=42,y=33)` | A hotzone is smaller than 4x4 pixels or is not filled, or there are loose pixels of its colour; or a part of it is [equal to a cell of a tileset](#doors-that-you-draw) | Go to that pixel of the map in your editor, and make it larger or delete it, or use another `--hotzone-color` |
| `** WARNING: BTILE tiles_r0_cell_r000c004, first found at cell (3,3) (pixel x=24,y=24), has cells filled with the HOTZONE color` | A graphic has cells all of the colour of the hotzones. If you drew a hotzone there, it, or a part of it, was [taken for that BTile](#doors-that-you-draw) | Use another `--hotzone-color`. If it is a graphic and not a hotzone, there is nothing to do |
| `** WARNING: Hotzone (56,16)-(71,31) left out: no BTILEs in screen (0,1)` | You drew a hotzone on an empty screen, or across the border with one. The numbers are pixels of the map, and the row and the column of the screen | Draw something on that screen, or delete the hotzone |
| `** WARNING: No automatic HOTZONE from screen (0,0) to (0,1), at pixels y=8..87 of the map: an obstacle or harmful BTILE is less than 24 pixels away from the border, and the hero needs that space` | There is a hole, but no free place for the hero, so there is no door that way | Take the obstacle away from the border, or close the hole |
| `** WARNING: The hero can go through a wall or land on an obstacle or harmful BTILE when he goes from screen (0,0) to (0,1), at pixels y=40..55 of the map` | The hole is too narrow, and only one of the screens has a wall, so the hero can go through from beside the hole. Or a hotzone that you drew takes him through a wall or to an obstacle | Make the hole of the size that the message says, or put the same wall on the two screens. If you drew it, move the hotzone or the obstacle |
| `** WARNING: Hotzone (124,40)-(127,55) has only 4 pixels at a side of the border` | You drew a door that is too narrow on one side, and the hero cannot go through it that way | Draw it with 8 pixels on each side |
| `** Error: Hotzone (..)-(..) covers more than 2 screens` | A rectangle on a corner of four screens | Draw one for each border |
| `** Error: screen(0,7): column 7 is outside of the map (max allowed: 2)` | A line of the `.mapdef` has a wrong position | Correct it. They are screens, not cells, and start at 0 |
| `...mapdef:2: row must be an integer value` (or column) | A line of the `.mapdef` does not begin with the row and the column | Correct it |
| `...mapdef:2: 'Hall': metadata syntax error, both key and value are needed` | A word without `=` in the `.mapdef`, often because of a space in a value | Write `<key>=<value>`, and `_` for each space of a title |
| `...mapdef: screens (0,0) and (0,1) have the same name 'Hall'` | Two lines of the `.mapdef` have the same `name=` | Change one |
| `...tiledef:1: height must be an integer value`, `'wall' is not a valid BTILE type`, `BTILE name 'a' is duplicated (previous: line 1)`, `metadata syntax error, both key and value are needed` | A wrong line in the `.tiledef` | Correct it |
| `TILEDEF: Definition '...' is not compatible with PNG file ...` | The BTile is partly outside the image | Check the row, the column and the size. The width goes before the height |
| `ATTENTION!  Some CRUMB_TYPE configuration is missing` | The configuration has no such crumb | Copy the line that it shows into `GAME_CONFIG` |
| `There are no files .../game_config/*.gdata, will not check CRUMB_TYPE definitions!` | A warning: `--game-data-dir` is not the one of the game | Correct the directory, or check the crumbs yourself |

When you build the game:

| What you see | Cause | What to do |
|---|---|---|
| `build/games/mygame/game_data/png/test-tiles.png not found` | You ran MAPGEN from another directory | Run it from the directory of the game |
| `Screen 'Stairs' has no Hero` | The screen has no `hero.startup_xpos` and `hero.startup_ypos` | Add them in the `.mapdef` |
| `duplicate ITEM name` | The same item is twice on the map | Leave one. For things that repeat, use a crumb |
| A screen that you renamed is still in the game | MAPGEN does not delete the old files | Delete them |
| The changes that you made on a screen are gone | You wrote them in a generated file | Use a `PATCH_SCREEN` |
| The hero appears in a wall when he changes screen | There is a wall just beyond the door, where he appears, and MAPGEN gave a warning about it | Look at the [warnings](#common-mistakes), and leave free the size of the hero next to each hotzone |
| `OBSTACLE: ... COL=32 is out of the screen, COL must be 0..31`, or `HOTZONE: ... is out of the screen`, in the files that MAPGEN wrote | The screens of the map are larger than the screen of the machine | Make them the same size as `GAME_AREA`: see [The size of the screens](#the-size-of-the-screens) |
| `Warning: OBSTACLE: ... nothing of it is in the GAME_AREA`, in the files that MAPGEN wrote | The screens of the map are larger than `GAME_AREA`: the rest will not be seen | Make them the same size: see [The size of the screens](#the-size-of-the-screens) |
| All is some cells away from its place | `--game-area-top` or `--game-area-left` is not that of `GAME_AREA` | Correct it, and run MAPGEN again |
| A tileset has changed and the map has not | An old file of `--use-tileset-cache` | Delete it |

## See also

- `games/mapgen`: the map of this chapter. From the directory of RAGE1, `make build-mapgen` runs
  BTILEGEN and MAPGEN, and builds it
- `games/tutorial`: the images of its house, and the page
  [Generating the map](../tutorial/TUT070-MAP.md) of the tutorial, which does it by hand and with
  MAPGEN
- [BTiles](05-BTILES.md), [Screens](07-SCREENS.md), [Rules](11-RULES.md)
- Design documents: [MAPGEN](../design/MAPGEN.md), [MAPGEN design](../design/MAPGEN-DESIGN.md),
  [BTILEGEN](../design/BTILEGEN.md)

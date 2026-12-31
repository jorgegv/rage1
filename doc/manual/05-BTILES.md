# BTiles: the graphics of the scenery

[Manual](README.md) · previous: [The game configuration](04-GAME-CONFIG.md) ·
next: [Sprites](06-SPRITES.md)

A BTile ("big tile") is a graphic that stays where you put it: a brick, a tree, a door, a key
on the floor. You draw it once, give it a name, and then place it by that name as many times
as you want. This chapter explains how to draw BTiles, as text or from a PNG image, and how to
animate them. How to place them is in [Screens](07-SCREENS.md) and
[Items and crumbs](10-ITEMS.md).

![The first screen of games/default: the trees, the grass, the stairs, the pills and the border are BTiles](img/zx-default-start.png)

## In short

A **cell** is a square of 8x8 pixels. The screen of the ZX is a grid of 32x24 cells, and each
cell can show only two colours: the **ink** (the drawing) and the **paper** (the background).
A BTile is a rectangle of cells, so you say how many rows and columns of cells it has, which
pixels are ink, and the two colours of each cell:

```
BEGIN_BTILE
	NAME	Star
	ROWS	1
	COLS	1

	PIXELS	......####......
	PIXELS	......####......
	PIXELS	################
	PIXELS	..############..
	PIXELS	....########....
	PIXELS	..############..
	PIXELS	..####....####..
	PIXELS	####........####

	ATTR	INK_YELLOW | PAPER_BLACK | BRIGHT
END_BTILE
```

Or you draw it in an image editor, and say where it is in the PNG file:

```
BEGIN_BTILE
	NAME	Table
	ROWS	3
	COLS	4
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=96 YPOS=0 WIDTH=32 HEIGHT=24
END_BTILE
```

Then a screen can place it, for example as an obstacle:

```
	OBSTACLE	NAME=Table1	BTILE=Table	ROW=8 COL=10
```

BTiles go in files of `game_data/btiles/`, one or several in each file.

## What you can use a BTile for

| Use | Directive | Chapter |
|---|---|---|
| Something the hero cannot walk through | `OBSTACLE` | [Screens](07-SCREENS.md) |
| Something only to look at | `DECORATION` | [Screens](07-SCREENS.md) |
| Something that hurts the hero | `HARMFUL` | [Screens](07-SCREENS.md) |
| A pattern that fills an area | `BACKGROUND` | [Screens](07-SCREENS.md) |
| Something to pick up | `ITEM`, `CRUMB_TYPE` | [Items and crumbs](10-ITEMS.md) |
| The icon that is drawn for each life | `LIVES` | [The hero](08-HERO.md) |
| Anything that your own code draws | | [Your own code](12-GAME-FUNCTIONS.md) |

What the BTile does in the game is decided where you place it, not here. The same BTile can be
an obstacle on one screen and a decoration on another.

## All the directives

| Directive | Needed? | What it is |
|---|---|---|
| [`NAME`](#name-rows-and-cols) | yes | The name of the BTile |
| [`ROWS`, `COLS`](#name-rows-and-cols) | yes | Its size, in cells |
| [`PIXELS`](#drawing-as-text-pixels-and-attr) | yes, or a PNG | One line of pixels |
| [`ATTR`](#drawing-as-text-pixels-and-attr) | yes, or a PNG | The colours of one cell |
| [`PNG_DATA`](#drawing-in-a-png-png_data) | no | Takes pixels and colours from a PNG image |
| [`FRAMES`](#animated-btiles-frames-and-sequence) | no | How many pictures it has; default 1 |
| [`SEQUENCE`](#animated-btiles-frames-and-sequence) | no | An order in which to show the frames |
| [`DATASET`](#dataset-btiles-that-only-your-code-uses) | no | An extra place in memory for the BTile |
| [`CPC_PNG_DATA`](#art-for-the-cpc-cpc_png_data-cpc-only) | no | Another drawing for the CPC, in more colours |

## NAME, ROWS and COLS

```
	NAME	Tree01
	ROWS	3
	COLS	2
```

| Directive | Needed? | What it is |
|---|---|---|
| `NAME` | yes | Letters, digits and `_`, without spaces. Two BTiles cannot have the same name |
| `ROWS` | yes | Height in cells (8 pixels each) |
| `COLS` | yes | Width in cells |

The tree of `games/default` is 3 rows by 2 columns, that is, 16x24 pixels. This is how it is made
up, with the colours of each of its six cells:

![The tree enlarged: 3 rows and 2 columns of cells, each with its own two colours](img/05-btile.png)

## Drawing as text: PIXELS and ATTR

### PIXELS

Each `PIXELS` line is one line of pixels, from top to bottom. **Each pixel is two characters**, so
that the drawing keeps its shape in the text editor:

- `##` is an ink pixel
- `..` is a paper pixel

A line has the whole width of the BTile: 16 characters for each column. There must be 8 lines for
each row. So a BTile of 3 rows and 2 columns has 24 lines of 32 characters.

Only the characters `#` and `.` are accepted. If the two characters of a pixel are different, the
pixel is ink.

### ATTR

The two colours of a cell are its **attribute**. Give one `ATTR` line for each cell: the
first row from left to right, then the second row, and so on. The tree needs six lines:

```
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_GREEN | PAPER_BLACK | BRIGHT
	ATTR	INK_GREEN | PAPER_BLACK
	ATTR	INK_GREEN | PAPER_BLACK | BRIGHT
	ATTR	INK_RED | PAPER_BLACK
	ATTR	INK_RED | PAPER_BLACK | BRIGHT
```

| Part | What it is |
|---|---|
| `INK_x` | The colour of the ink pixels |
| `PAPER_x` | The colour of the paper pixels |
| `BRIGHT` | The brighter version of both colours. Leave it out for the normal ones |
| `FLASH` | The ink and the paper change places all the time, by themselves. Leave it out for a still cell |

Where `x` is `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` or `WHITE`. Join the
parts with `|`. `BRIGHT` applies to both colours of the cell: you cannot have a bright ink on a
normal paper.

In a game of one colour (`COLOR MODE=MONO`), the attributes of the BTiles are not used. See
[Colour](14-COLOUR.md).

## Drawing in a PNG: PNG_DATA

`PNG_DATA` takes a rectangle of a PNG image, and gets from it both the pixels and the colours. You
write no `PIXELS` and no `ATTR`. One image can hold all the BTiles of the game, and also the
sprites. This is the image of `games/mapgen` (the `tiles.png` of `games/tutorial` is the same,
but without the bricks and the pill), enlarged, with the number of each column and row of
cells (multiply it by 8 to get the pixel):

![A PNG with toys, furniture and bricks, all in the same image](img/05-tiles.png)

```
BEGIN_BTILE
	NAME	Bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | The PNG file, from the directory of the game: `game_data/png/<name>.png` |
| `XPOS`, `YPOS` | yes | The top left pixel of the rectangle. The first pixel of the image is 0,0 |
| `WIDTH` | yes | Width of the rectangle in pixels. It must be `COLS` x 8 |
| `HEIGHT` | yes | Height in pixels. It must be `ROWS` x 8, or `ROWS` x 8 x `FRAMES` if it is [animated](#animated-btiles-frames-and-sequence) |
| `PNG_HMIRROR` | no | `1`: mirror the image, left to right |
| `PNG_VMIRROR` | no | `1`: mirror the image, top to bottom |
| `PNG_ROTATE` | no | `0` to `3`: turn the image this many quarter turns to the left (counter-clockwise). Default 0 |

The rectangle can start at any pixel, but it is good to draw your BTiles on a grid of 8x8 pixels:
you will see each cell as the game sees it, and `XPOS` and `YPOS` are then multiples of 8.

### Which colours to use

The PNG should use only the 15 colours of the ZX:

| Colour | Normal | With `BRIGHT` |
|---|---|---|
| Black | `000000` | `000000` |
| Blue | `0000C0` | `0000FF` |
| Red | `C00000` | `FF0000` |
| Magenta | `C000C0` | `FF00FF` |
| Green | `00C000` | `00FF00` |
| Cyan | `00C0C0` | `00FFFF` |
| Yellow | `C0C000` | `FFFF00` |
| White | `C0C0C0` | `FFFFFF` |

`tools/ZX-Spectrum.gpl` is a palette with these colours for GIMP and other image editors. Any
other colour is taken as the nearest one of the table (a normal white drawn as `D7D7D7`, as many
programs do, works). A transparent pixel counts as black. One that is only partly transparent
counts with its own colour, as if it were solid.

### How the ink and the paper are found

datagen, the tool that reads the GDATA files, looks at the colours in each cell of 8x8 pixels:

| The cell has | Paper | Ink |
|---|---|---|
| Black and another colour | black | the other colour |
| Two colours, none of them black | the colour with fewer pixels | the colour with more pixels |
| One colour | black | that colour, in all the pixels |
| Only black | black | black |
| Three colours or more | as above, with the two that count | those pixels, **and all the pixels of the other colours** |

The cell is `BRIGHT` if either of its two colours is a bright one. So don't mix a normal and a
bright colour in a cell: both will be bright.

With three colours or more you get a warning like this one, and that cell looks wrong. Look for a
cell where two things of different colours touch:

```
Warning: color #FFFF00 (YELLOW)  detected but ignored
```

### Your own colours for a PNG

You can write `ATTR` lines together with `PNG_DATA`. The pixels come from the image, and the
colours from your lines. This is an example of `games/default`:

```
BEGIN_BTILE
	NAME	PNGTest
	ROWS	2
	COLS	3
	PNG_DATA	FILE=game_data/png/btile.png XPOS=8 YPOS=8 WIDTH=24 HEIGHT=16
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_RED | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
	ATTR	INK_BLUE | PAPER_WHITE | BRIGHT
END_BTILE
```

### Mirrored and rotated BTiles

A drawing can give you several BTiles. This is the bed, with each of the transformations:

![The bed as it is, mirrored both ways, and rotated one, two and three quarter turns](img/05-transform.png)

**The whole image is transformed first, and then the rectangle is cut out.** So `XPOS`, `YPOS`,
`WIDTH` and `HEIGHT` are those of the drawing in the transformed image, not in the file. You can
transform the image in your image editor and read the position there, or work it out:

| Transformation | `XPOS` | `YPOS` | `WIDTH`, `HEIGHT` |
|---|---|---|---|
| `PNG_HMIRROR=1` | image width - `XPOS` - `WIDTH` | the same | the same |
| `PNG_VMIRROR=1` | the same | image height - `YPOS` - `HEIGHT` | the same |
| `PNG_ROTATE=1` | `YPOS` | image width - `XPOS` - `WIDTH` | swapped (and `ROWS` and `COLS` too) |
| `PNG_ROTATE=2` | image width - `XPOS` - `WIDTH` | image height - `YPOS` - `HEIGHT` | the same |
| `PNG_ROTATE=3` | image height - `YPOS` - `HEIGHT` | `XPOS` | swapped (and `ROWS` and `COLS` too) |

(The names in the table are the values that the drawing has in the file.) For example,
`tiles.png` is 192 pixels wide, and the bed is at `XPOS=0`. In the mirrored image it is
at 192 - 0 - 40 = 152:

```
BEGIN_BTILE
	NAME	BedMirrored
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=152 YPOS=32 WIDTH=40 HEIGHT=24 PNG_HMIRROR=1
END_BTILE
```

If you give several of them, the image is rotated first, then mirrored left to right, and then top
to bottom.

> In a sprite the arguments have other names (`HMIRROR`, `VMIRROR`) and work in another way. Each
> one is an error in the other.

## Animated BTiles: FRAMES and SEQUENCE

A fire, a clock or a waterfall needs several pictures, called **frames**. Give their number in
`FRAMES`, and then the `PIXELS` and the `ATTR` lines of all of them, one frame after another. This
is the fire of `games/default`, with two frames of one cell:

![The two frames of the fire](img/05-frames.png)

```
BEGIN_BTILE
	NAME	AnimatedFire
	ROWS	1
	COLS	1
	FRAMES	2

	// 8 PIXELS lines for frame 0, and 8 more for frame 1 (not shown here)

	ATTR	INK_RED | PAPER_BLACK | BRIGHT
	ATTR	INK_RED | PAPER_BLACK

	SEQUENCE	NAME=FireSeq FRAMES=1,0
END_BTILE
```

| Directive | Needed? | What it is |
|---|---|---|
| `FRAMES` | no | Number of frames, 1 to 255. Default 1 |

A **sequence** is a list of frames, in the order in which they are shown. When it ends, it starts
again.

| Argument of `SEQUENCE` | Needed? | What it is |
|---|---|---|
| `NAME` | yes | Letters, digits and `_`. A BTile can have several sequences, each with its name |
| `FRAMES` | yes | Frame numbers separated by commas, **without spaces**. The first frame is 0 |

You can repeat frames in a sequence, for example `FRAMES=0,1,2,1`.

For a BTile you must always write the sequence yourself; there is none by default (sprites do have
one). The frames in the list must exist: with `FRAMES 2` they are 0 and 1.

To see the BTile move, name the sequence where you place it, and give the two speeds:

```
	OBSTACLE	NAME=Fire	BTILE=AnimatedFire ROW=18 COL=2 SEQUENCE=FireSeq ANIMATION_DELAY=5 SEQUENCE_DELAY=2
```

The three arguments go together, and are explained in [Screens](07-SCREENS.md). Without them, the
BTile shows its frame 0. Items, crumbs, the life icon and the `BACKGROUND` always show frame 0.

### Frames from a PNG

Draw the frames **one below the other**, and take them all with one `PNG_DATA`: its height is
`ROWS` x 8 x `FRAMES`. For two frames of 8x8 pixels:

```
BEGIN_BTILE
	NAME	Flame
	ROWS	1
	COLS	1
	FRAMES	2
	PNG_DATA	FILE=game_data/png/flame.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=16
	SEQUENCE	NAME=Burn	FRAMES=0,1
END_BTILE
```

Only one `PNG_DATA` line counts in a BTile: if there are more, the last one replaces the others.
(In a sprite it is the opposite, each line adds a frame.)

## DATASET: BTiles that only your code uses

A **dataset** is a group of screens with all that they need, which a 128K game brings into memory
when the hero enters one of them. The part of the game that is always in memory is called
`home`. In a 48K game all is in `home`. [Memory](16-MEMORY.md) explains it all.

You don't usually write this directive. datagen puts each BTile in the datasets of the screens
that use it, and the BTiles of items, crumbs and lives in `home`.

You need it when **no screen uses the BTile**, only your own code; for example, a logo in the
menu. If a BTile is not used in any screen, item, crumb or life icon, datagen leaves it out of
the game. Write `DATASET home` to keep it:

```
BEGIN_BTILE
	NAME	Logo
	DATASET	home
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=32 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

| Value | What it does |
|---|---|
| `home` | The BTile is always in memory, and your code can draw it at any time |
| a dataset number | The BTile is also put in that dataset, besides those that need it |

In your C code, a BTile that is in `home` is called `BTILE_` and its name in capitals: here,
`BTILE_LOGO`. See [Your own code](12-GAME-FUNCTIONS.md). Write `DATASET home` in 48K games too: it
is what keeps the BTile in the game.

## Art for the CPC: CPC_PNG_DATA (CPC only)

The CPC can use the BTiles that you drew for the ZX. But it can also show more colours in each
cell, up to 4 in its video mode 1 and up to 16 in mode 0. `CPC_PNG_DATA` gives a BTile another
drawing, only for the CPC:

```
PATCH_BTILE	NAME=Live
	CPC_PNG_DATA	FILE=game_data/png/cpc_art.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8
END_BTILE
```

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | The PNG file, as in `PNG_DATA` |
| `XPOS`, `YPOS` | yes | The top left pixel of the rectangle |
| `WIDTH`, `HEIGHT` | yes | Its size in pixels. The whole BTile needs `COLS` x 8 by `ROWS` x 8 x `FRAMES` |

There are no other arguments: this art cannot be mirrored or rotated. If you write several
`CPC_PNG_DATA` lines, their rectangles are put one below the other, in order, so the frames can be
anywhere in the image.

It depends on the video mode of the game, `CPC_MODE`:

| `CPC_MODE` | `CPC_PNG_DATA` | `PIXELS` and `ATTR`, or `PNG_DATA` |
|---|---|---|
| `1`, `1_IMASK` | optional; it replaces the ZX drawing | needed if there is no `CPC_PNG_DATA` |
| `0`, `0_IMASK` | needed | not used |
| `1_MONO`, `2` | not used | needed |
| (a ZX game) | not used | needed |

- Draw it with CPC colours: each of the three components (red, green, blue) is `00`, `80` or `FF`.
  Any other colour is taken as the nearest one, with a warning. A transparent pixel counts as black.
- Each colour must be in the palette of the game, `CPC_PALETTE`. If it is not, the build stops:
  datagen never takes a similar colour in its place.
- Without `CPC_PALETTE`, datagen chooses the palette: the colours of `DEFAULT_BG_ATTR`, and the
  2 most used of the rest (14 in mode 0). If your art needs others, write a `CPC_PALETTE`.
- If a game is for both machines, put the `CPC_PNG_DATA` in a `PATCH_BTILE` in the directory for the
  CPC, for example `cpc464/game_data/patches/btiles/`, as above. The ZX never sees it.

[The Amstrad CPC](17-CPC.md) explains the video modes, the palette and those directories.

## Changing a BTile with a patch

`PATCH_BTILE NAME=<name>` ... `END_BTILE` changes some directives of a BTile that is already
defined, for example to give it other colours in one version of the game. See
[The GDATA files](03-GDATA-FILES.md).

## Size limits and memory

- A BTile must fit in the game area, the part of the screen where the game happens
  (see [Screens](07-SCREENS.md)).
- Only the first 256 BTiles that you place on a screen can be animated.

Memory is the most scarce thing in these machines. This is what a BTile takes on the ZX:

| What | Bytes |
|---|---|
| The pixels of each **different** cell | 8 |
| Each cell of each frame | 3 |
| Each time you place it on a screen | 6 |

The pixels of two equal cells are stored only once, even if they are in different BTiles or have
different colours. So:

- Build large things from cells that repeat: a wall of 8x4 cells made with the same brick takes
  the pixels of one brick.
- Draw on the 8x8 grid. The same brick, moved by one pixel, is another cell.
- One BTile of 4x2 cells placed once takes less than eight BTiles of 1x1 placed one by one.
- On the CPC, a cell takes 16 bytes in mode 1 and 32 in mode 0.
- In a 128K game, a cell that several datasets use is stored in each of them. `SHARED_BTILE_CELLS`
  stores it only once: see [Memory](16-MEMORY.md).

## Common mistakes

In these messages, `T` stands for the name of your BTile.

| What you see | Cause | What to do |
|---|---|---|
| `Btile has no NAME`, `Btile 'T' has no ROWS`, `... no COLS`, `... no PIXELS` | A needed directive is missing | Add it |
| `Btile 'T' has no ATTR or PNG_ATTRS` | There are `PIXELS` but no colours | Add an `ATTR` line for each cell |
| `Btile 'T' should have 24 PIXELS elements` | The number of `PIXELS` lines is wrong | Write `ROWS` x 8 lines for each frame |
| `Btile 'T' should have 6 ATTR elements` | The number of `ATTR` lines is wrong | Write `ROWS` x `COLS` lines for each frame |
| `Btile 'T' should have 6 elements in PNG_ATTR` | `WIDTH` and `HEIGHT` are not the size of the BTile | `WIDTH` is `COLS` x 8, `HEIGHT` is `ROWS` x 8 x `FRAMES` |
| `Btile 'T': PIXELS lines should be of length 16 (COLS x 16), not 14` | A `PIXELS` line is too long or too short | Write `COLS` x 16 characters |
| `Syntax error: <file>, line 5: 'PIXELS ##xx............' not recognized (BTILE section)` | A character that is not `#` or `.` | Correct that line |
| `BTILE: <file>, line 2: duplicate BTILE name 'Live'` | Two BTiles with the same name | Change one of them |
| `BTILE: <file>, line 1: BEGIN_BTILE without END_BTILE` | `END_BTILE` is missing | Add it |
| `PNG_DATA: ... could not load PNG file build/game_data/png/nope.png` | `FILE` is wrong | Write the path from the game directory, beginning with `game_data/` |
| `PNG_DATA: ... PNG file ... is 72x24, the region 16x16 at 400,0 does not fit` | The rectangle is outside the image, or a part of it is | Check the position. If the image is mirrored or rotated, see [above](#mirrored-and-rotated-btiles) |
| `PNG_DATA: ... PNG_ROTATE must be a number from 0 to 3, not '4'` | `PNG_ROTATE` is wrong | Use 0 to 3 |
| `Warning: color #... detected but ignored` | A cell with three colours or more | Leave two colours in each cell |
| `OBSTACLE: ... Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY` | One of the three is missing where you place it | Give the three, or none |
| `PATCH_BTILE: <file>, line 1: 'Nope' is not the name of an existing BTILE` | You patch a BTile that does not exist | Check the name |
| `ATTR: ... the value must be a number, or names joined by '\|': ...` | A colour that does not exist (`INK_ORANGE`), or a name that begins with `FG_` or `BG_` | Use the eight names of [`ATTR`](#attr) |
| `DATASET: ... the value must be a number or 'home', not 'HOME'` | Capitals | `home` in lower case, or a number |
| The C compiler does not know `BTILE_LOGO` | No screen uses the BTile | Add `DATASET home` |
| `PNG_DATA: ... unknown argument HMIRROR` | It is the name that sprites use | In a BTile it is `PNG_HMIRROR` |
| When a sprite passes over the BTile, the background changes colour, not the drawing | In a cell without black, the colour with more pixels is the ink, and here it is the background | Use black as the background |
| `SEQUENCE: ... 'S': there is no frame 2: with FRAMES 2 they are 0..1` | A sequence names a frame that does not exist | Frames go from 0 to `FRAMES` - 1 |

And for the CPC:

| What you see | Cause | What to do |
|---|---|---|
| `BTile 'T': CPC_PNG_DATA game_data/png/x.png: colour ff8000 (firmware colour 15) is not in the palette (firmware colours 0,20,6,24)` | The art uses a colour that the palette lacks | Change the art, or add the colour to `CPC_PALETTE` |
| `CPC_PNG_DATA: ... colour c00000 is not a CPC colour (each component 00, 80 or FF), taken as firmware colour 6` | A warning: a colour that the CPC does not have | Use CPC colours in the PNG |
| `BTile 'T': CPC_PNG_DATA gives 4x8 pixels, it needs 8x8 (COLS*8 x ROWS*8*FRAMES)` | The rectangles don't cover the BTile | Correct `WIDTH` and `HEIGHT`, or add the lines that are missing |
| `CPC_PNG_DATA: ... PNG file ... is 8x8, the region 8x8 at 4,0 does not fit` | The rectangle is partly outside the image | Correct the position or the size |
| `CPC_PNG_DATA: ... unknown argument PNG_ROTATE` | It has no transformations | Draw it already turned |
| `BTile 'T': CPC_MODE 0 draws CPC art only, and it has none: give it CPC_PNG_DATA` | Mode 0 cannot use the ZX drawing | Give it a `CPC_PNG_DATA` |
| `Btile 'T' has no PIXELS and ATTR: a ZX game draws the ZX art, its CPC_PNG_DATA is drawn only on a CPC in CPC_MODE 1, 1_IMASK, 0 and 0_IMASK` | The BTile has only CPC art, and this game needs the other | Add `PIXELS` and `ATTR`, or `PNG_DATA` |

## See also

- `games/default`: BTiles drawn as text (`Tree01`, `Rock01`), from a PNG (`PNGTest`, `Stairs`), and
  animated (`AnimatedFire`, `AnimatedClock`)
- `games/tutorial`: all its BTiles come from PNG images; and the page
  [Big Tiles](../tutorial/TUT060-BTILES.md) of the tutorial
- `games/minimal_jsp_cpc_mode0`, `games/minimal_jsp_cpc_mode1`: `CPC_PNG_DATA`
- [Drawing the map with MAPGEN](15-MAPGEN.md): BTiles and screens from two images, without writing
  them by hand
- [Sharing of BTile cells](../design/SHARED-BTILE-CELLS.md), the design document

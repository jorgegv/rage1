_[Versión en español](es/TUT060-BTILES.md)_

# Create the decorations

Our bedroom has a title, but nothing else.  In this chapter we draw the
walls of the house, the furniture and the trees of the garden, and we
furnish the bedroom with them.

## BTiles

Everything on a screen that does not move is a **BTile** (a "big tile"): a
graphic made of one or more character cells (8 x 8 pixels each), like the
life icon of [chapter 4](TUT040-HERO.md).  A BTile is defined once, and
then placed on as many screens and as many times as we want: our house has
a single wall BTile, which makes all the walls of the four screens.

On a screen, a BTile can be placed as:

- an **obstacle**: the hero cannot walk through it, he has to go round it
  (the walls, the furniture, the trees);
- a **decoration**: just a drawing, the hero walks over it (we will use
  some in [chapter 10](TUT100-RULES.md));
- the **background**: a BTile repeated over a part of the screen, behind
  everything else (the floor).

## Drawing BTiles in a PNG file

As with the hero, the graphics of the BTiles come from PNG files.  The
furniture and the toys are in `tiles.png`:

![tiles.png](../../games/tutorial/game_data/png/tiles.png)

and the wall brick, the floor speckles, the life icon and the tree are in
`house.png` (the last one, on red, is the bubble that Marcos will shoot):

![house.png](../../games/tutorial/game_data/png/house.png)

Unlike the sprites, BTiles take their colours from the PNG file.  The
Spectrum gives each character cell two colours, the ink and the paper, and
RAGE1 takes them from the PNG: in each 8 x 8 cell, the two colours used
become its ink and its paper (black is preferred as the paper).  So the
rules for drawing a BTile are:

- use only the 15 Spectrum colours: black (`000000`), the 7 normal
  colours, with each RGB component `00` or `C0` (red is `C00000`, white
  `C0C0C0`), and the 7 bright ones, with each component `00` or `FF`
  (bright red is `FF0000`).  Any other colour is taken as the nearest
  Spectrum colour.  A cell is bright if one of its two colours is;
- use at most two colours in each 8 x 8 cell of the BTile, counted from
  its top left corner.  If datagen finds more, it warns you, and the extra
  colours are lost.

A ZX Spectrum palette loaded in your image editor (GIMP can load one)
makes this much easier.

### The other way: drawing with characters

BTiles (and sprites) can also be drawn with characters, directly in the
`.gdata` files: `##` for an ink pixel and `..` for a paper pixel, in
`PIXELS` lines, and the colours of each cell in `ATTR` lines.  The
template game does it, and so did Famargon with its wall.  This is the
beginning of Famargon's wall, the same 2 x 2 cells brick as ours:

```
BEGIN_BTILE
	NAME	Wall2x2
	ROWS	2
	COLS	2

	PIXELS	................................
	PIXELS	########..##############..######
	PIXELS	########..##############..######
	PIXELS	########..##############..######
	PIXELS	................................
	...
	ATTR	INK_RED | PAPER_WHITE
	...
END_BTILE
```

It needs 16 `PIXELS` lines and 4 `ATTR` lines for this small brick, and you
cannot see what you are drawing.  It may be fine for a tiny graphic, but it
is much clumsier than drawing it in an image editor, so the tutorial game
uses PNG files for everything.  The syntax is in
[DATAGEN.md](../design/DATAGEN.md), section "BTILE data".

## Defining the BTiles

I put the BTiles in a few files in `game_data/btiles/`, grouped by what
they are.  As with the hero, copy them from the tutorial game:

```
cp rage1/games/tutorial/game_data/btiles/House.gdata game_data/btiles/
cp rage1/games/tutorial/game_data/btiles/Furniture.gdata game_data/btiles/
cp rage1/games/tutorial/game_data/btiles/Garden.gdata game_data/btiles/
```

`House.gdata` has the wall and the floor:

```
// the house: a 2x2 brick wall, and the floor speckles that BACKGROUND
// scatters over the rooms
BEGIN_BTILE
	NAME	Wall
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE

BEGIN_BTILE
	NAME	Floor
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

`ROWS` and `COLS` are the size of the BTile in cells, and `PNG_DATA` takes
its pixels and colours from a rectangle of the PNG file, as for the hero's
frames: `XPOS` and `YPOS` are its top left corner, and `WIDTH` and
`HEIGHT` its size in pixels (`COLS` x 8 and `ROWS` x 8).  There is no
`FGCOLOR` here: the colours come from the PNG.

`Furniture.gdata` has the bed (5 x 3 cells), the table (4 x 3), and two
chairs (2 x 2), one facing each way; for instance:

```
BEGIN_BTILE
	NAME	Bed
	ROWS	3
	COLS	5
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=0 YPOS=32 WIDTH=40 HEIGHT=24
END_BTILE
```

and `Garden.gdata` has the tree, 2 x 3 cells from `house.png`, which we
will plant in the garden in the next chapter.

## Furnishing the bedroom

Now we place the BTiles on the bedroom.  In
`game_data/map/Bedroom.gdata`, replace the test decoration (the
`DECORATION NAME=Test` line) with these lines:

```
	// furniture
	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=ChairRight	BTILE=ChairRight	ROW=15 COL=6
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8
	OBSTACLE	NAME=ChairLeft	BTILE=ChairLeft	ROW=15 COL=12
```

Each `OBSTACLE` line places a BTile (`BTILE`) on the screen, with its top
left corner at the cell `ROW`, `COL`.  These are cells of the whole
Spectrum screen, like the screen areas of the [previous
chapter](TUT050-SCREENS.md): the game area starts at row 1 and column 1.
Each obstacle has its own `NAME` in the screen, which the rules use to
refer to it (we will see that in chapter 10).  A `DECORATION` line has the
same arguments.

Then the floor.  It is drawn with a `BACKGROUND` line:

```
	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
```

It fills a rectangle of the screen, here the whole game area (30 x 20
cells from row 1 and column 1), with the BTile `Floor`.  But a floor fully
covered with speckles would be too busy: `PROBABILITY` is the chance that
each `Floor` BTile is drawn, from 0 (never) to 255 (always).  With 20,
only some of them are, here and there.  The background is drawn first,
and the other BTiles over it.

And finally the walls.  We could place each wall brick with an `OBSTACLE`
line, but we would need dozens of them.  Instead, we can draw the whole
game area with characters: each cell of the game area is two characters in
a `SCREEN_DATA` line, and a `DEFINE` line says which BTile each pair of
characters (a "digraph") stands for:

```
	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                        "
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
```

There must be one `SCREEN_DATA` line for each row of the game area (20),
each one with two characters for each column (60), and two spaces are an
empty cell.  Unlike the `ROW` and `COL` of the obstacles, the
`SCREEN_DATA` lines cover just the game area: their first line is row 1 of
the screen, and their first column is column 1.  Since our wall BTile is 2
x 2 cells, each brick is a square of four `WW`: two in a line and two in
the next one; a brick drawn incompletely stops the build with an error.
The walls are two cells thick all round the room, and the gap in the right
wall (4 rows high) is the door to the hallway, which we will open in the
next chapter.

I put the `DEFINE` and `SCREEN_DATA` lines at the end of the screen,
after all the other lines, so that the long block of walls does not hide
the rest.

All the ways to place BTiles on a screen are in
[DATAGEN.md](../design/DATAGEN.md), section "SCREEN data".

## The furnished bedroom

This is now our `game_data/map/Bedroom.gdata`, without the
`SCREEN_DATA` lines that we have just seen:

```
// Marcos's bedroom: the start screen
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	// furniture
	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=ChairRight	BTILE=ChairRight	ROW=15 COL=6
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8
	OBSTACLE	NAME=ChairLeft	BTILE=ChairLeft	ROW=15 COL=12

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20

	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	...
END_SCREEN
```

Build and run the game:

```
make build
make run
```

![The furnished bedroom](img/060-bedroom.png)

Marcos is in a real room now: he cannot walk through the walls, the bed,
the table or the chairs.  The only way out is the door on the right, but
it leads nowhere yet.  That's for the next chapter.

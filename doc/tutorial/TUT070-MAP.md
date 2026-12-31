_[Versión en español](es/TUT070-MAP.md)_

# Design the map and move between screens

We have a furnished bedroom with a door, but the door leads nowhere.  In
this chapter we build the rest of the house: the hallway, the living room
and the garden, and we make the doors take Marcos from one screen to the
next.

## The map in RAGE1

In RAGE1 there is no map grid: the map is just the set of screens of the
game, and the screens are connected by us, one door at a time.  Each door
needs two things:

- a **hotzone** on the screen: a rectangle that does something when the
  hero walks into it.  A hotzone is not drawn: it is just a zone of the
  screen;
- a **rule** that says what happens then: here, move the hero to another
  screen.

So the map can have any shape we want, as long as we connect every door
correctly.  (There is another way, which we will see at the end of this
chapter: drawing the whole map as one picture and letting a tool, mapgen,
make the screens and connect the doors for us.)  This is our map, from
[chapter 3](TUT030-STORY.md):

```
+---------------+---------------+
|   Bedroom     |   Hallway     |
|   (start)     |   ball        |
|   toy places  |   ghost       |
|               >               |
+---------------+-------v-------+
|   Garden      |   LivingRoom  |
|   shovel      <   truck       |
|   2 bees      |   ghost       |
|   trees       |               |
+---------------+---------------+
```

The bedroom and the garden have one door each; the hallway and the living
room have two.  The arrows show the way through each door from one screen
to the next, and there is a door back on the other side.

## The other three screens

The three new screens are built like the bedroom in the previous chapters:
a title, walls drawn with `SCREEN_DATA` lines, the floor and some
obstacles.  The tutorial game has them in `games/tutorial/game_data/map/`,
but they also have the toys and the enemies, which we have not defined
yet.  So copy them, and then delete from each one its `ITEM` and `ENEMY`
lines (we will add them back in chapters [8](TUT080-ENEMIES.md) and
[9](TUT090-INVENTORY.md)):

```
cp rage1/games/tutorial/game_data/map/Hallway.gdata game_data/map/
cp rage1/games/tutorial/game_data/map/LivingRoom.gdata game_data/map/
cp rage1/games/tutorial/game_data/map/Garden.gdata game_data/map/
```

This is the hallway, `game_data/map/Hallway.gdata`, once its `ITEM` and
`ENEMY` lines are deleted:

```
// the hallway: the ball, and a ghost floating up and down
BEGIN_SCREEN
	NAME		Hallway
	TITLE		"THE HALLWAY"
	HERO		STARTUP_XPOS=56 STARTUP_YPOS=88

	// door west, to Bedroom; door south, to LivingRoom
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE		NAME=DoorSouth	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20

	DEFINE		NAME=Wall	DIGRAPH=WW	BTILE=Wall	TYPE=OBSTACLE
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"                            WWWW                        WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                    WWWWWWWWWWWW                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWW                                                    WWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWW                WWWWWWWWWWWWWWWWWWWW"
	SCREEN_DATA	"WWWWWWWWWWWWWWWWWWWWWWWW                WWWWWWWWWWWWWWWWWWWW"
END_SCREEN
```

It has a door in the left wall, to the bedroom, and a wider one in the
bottom wall, to the living room; the walls in the middle are a column, an
obstacle to walk round.  When Marcos comes into the hallway, he appears
where the door puts him (see below), not at the position of the `HERO`
line: that is where he appears again if he loses a life in this screen,
so every screen needs one (see [chapter 8](TUT080-ENEMIES.md)).

The living room is the same kind of screen, with a door at the top and a
door on the left.  The garden has no floor speckles; instead, it has three
trees, the `Tree` BTile that we defined in the [previous
chapter](TUT060-BTILES.md):

```
	OBSTACLE	NAME=Tree1	BTILE=Tree	ROW=4 COL=12
	OBSTACLE	NAME=Tree2	BTILE=Tree	ROW=14 COL=18
	OBSTACLE	NAME=Tree3	BTILE=Tree	ROW=13 COL=8
```

## The doors: hotzones

Each door of the hallway has a `HOTZONE` line.  A hotzone has a `NAME` in
its screen (the rules refer to it by this name), a position and a size.
With nothing more, it is always active.  The position and the size
can be given in cells (`ROW`, `COL`, `WIDTH`, `HEIGHT`) or, as here, in
pixels (`X`, `Y`, `PIX_WIDTH`, `PIX_HEIGHT`), on the whole Spectrum screen
as the hero's start position.

The hero cannot leave the game area, so each hotzone is a thin strip at
the edge of the game area, in the gap of the wall.  For the door on the
left of the hallway, the gap is in the rows 9 to 12 of the screen (the
`SCREEN_DATA` lines 9 to 12, as the game area starts at row 1), that is,
pixels 72 to 103.  So the hotzone starts at `X=8` (column 1, the first
column of the game area), `Y=72`, and is 8 pixels wide and 32 pixels high.
The door at the bottom is the same, on the last row of the game area: row
20, `Y=160`.

The bedroom needs a hotzone for its door too.  Add it to
`game_data/map/Bedroom.gdata`, before the `BACKGROUND` line:

```
	// door east, to Hallway
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

It is on column 30, the last one of the game area: `X=240`.

## The doors: rules

Now the rules.  Rules are the scripting language of RAGE1: each rule says
**when** it is checked, what it **checks**, and what it **does** if all
its checks are true.  They go in `.gdata` files in a new directory,
`game_data/flow/`, and I put the rules of each screen in a file named
after it.  Create the directory:

```
mkdir game_data/flow
```

and the rule for the bedroom's door, in `game_data/flow/Bedroom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

- `SCREEN`: the screen where the rule is used.  The engine only checks the
  rules of the screen where the hero is.
- `WHEN`: when the rule is checked.  `GAME_LOOP` is in every iteration of
  the game loop, many times per second.  Be careful with these rules: the
  more there are, the slower the game.  Doors are the typical use for them.
- `CHECK`: the condition: `HERO_OVER_HOTZONE DoorEast` is true when any
  part of Marcos is over the hotzone `DoorEast` of this screen.  A rule can have several
  `CHECK` lines, and then all of them must be true.
- `DO`: the action: `WARP_TO_SCREEN` moves the hero to the screen
  `DEST_SCREEN`.  `DEST_HERO_X` and `DEST_HERO_Y` are his new position;
  if one of them is not given, that coordinate stays as it was.  A rule can
  have several `DO` lines.

So when Marcos walks into the door of the bedroom, he appears in the
hallway at `X=24`, just inside its left door, at the same height.  Be
careful not to put the hero over a hotzone of the destination screen: he
would be sent somewhere else at once.  Here, `X=24` leaves a cell between
Marcos and the hallway's `DoorWest` hotzone, which ends at pixel 15.

The other screens have the same kind of rules.  `game_data/flow/Hallway.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=208
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorSouth
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_Y=24
END_RULE
```

`game_data/flow/LivingRoom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	LivingRoom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorNorth
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_Y=128
END_RULE

BEGIN_RULE
	SCREEN	LivingRoom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Garden DEST_HERO_X=208
END_RULE
```

and `game_data/flow/Garden.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_X=24
END_RULE
```

Going west, the hero appears at `X=208`, near the right wall (he is 16
pixels wide); going south, at `Y=24`, under the top wall, and going north
at `Y=128`, over the bottom wall (he is 24 pixels high).

These are our first rules; there will be many more in the next chapters.
The rules, their checks and their actions are in
[Rules](../manual/11-RULES.md), in the manual, with
[the recipe for doors](../manual/11-RULES.md#go-from-one-screen-to-the-next-and-back).

## Exploring the house

Build and run the game once more:

```
make build
make run
```

Marcos can now walk all over the house: through the door on the right of
the bedroom to the hallway, down to the living room, left to the garden,
and back.  The doors on the sides are 32 pixels high, and Marcos is 24:
he has to be well in front of a door to go through it, or the wall stops
him.  This is the hallway, just after coming in from the bedroom:

![The hallway](img/070-hallway.png)

## The other way: generating the map with mapgen

We built our four screens by hand: the walls with `SCREEN_DATA` lines, the
furniture with `OBSTACLE` lines, and for each door two hotzones, one on
each side, and a rule for each hotzone, with their coordinates worked out
one by one.  For four screens this is fine, and it is the best way to learn
what each line does.  But a game with twenty or fifty screens needs
hundreds of these lines, and they must all agree: move a door, and its two
hotzones and its two rules must move with it.

RAGE1 has a tool for this: **mapgen** (`tools/mapgen.pl`).  We draw the
whole map as one PNG picture, with all the screens side by side, and mapgen
writes the `.gdata` files of the screens for us:

- the BTiles of each screen, found in the picture;
- a hotzone on each side of every door between two neighbouring screens;
- the rules that take the hero through each door to the next screen.

mapgen writes ordinary `.gdata` files, like ours, so both ways make the
same kind of game.  My advice: with 3 or 4 screens, define them by hand, as
we did; with more, use mapgen.  Our game keeps its hand-made screens, but
it has all the files needed to make the same house with mapgen, so let's
try it.  The manual explains mapgen in [Drawing the map with
MAPGEN](../manual/15-MAPGEN.md).

### The BTiles: TILEDEF files

mapgen recognises the BTiles on the map by their graphics, so it needs the
PNG files of the BTiles, and for each one a TILEDEF file: a file with the
same name and the extension `.tiledef`, in the same directory, which lists
its BTiles, one per line.  These are ours, `game_data/png/house.tiledef`:

```
# the BTiles of house.png, for mapgen (doc/design/MAPGEN.md):
# name, row, column, width and height (in cells, from 0), and type
Wall	0 0 2 2 obstacle
Tree	0 6 2 3 obstacle
```

and `game_data/png/tiles.tiledef`:

```
# the BTiles of tiles.png, for mapgen (doc/design/MAPGEN.md):
# name, row, column, width and height (in cells, from 0), and type
Table		0 12 4 3 obstacle
ChairRight	0 16 2 2 obstacle
ChairLeft	0 18 2 2 obstacle
Bed		4 0 5 3 obstacle
```

Each line has the name of a BTile, its position in the PNG file (row and
column) and its size (width and height), all in cells and counting from 0,
and its type (`obstacle`, `decoration`, `item`...).  So `Bed 4 0 5 3
obstacle` is the 5 x 3 cells from row 4, column 0 of `tiles.png`: the same
rectangle as the `PNG_DATA` line of our `Bed` BTile (`XPOS=0 YPOS=32
WIDTH=40 HEIGHT=24`), counted in cells.  Lines starting with `#` are
comments.

mapgen looks for whole BTiles only when they have 6 cells or more (here,
the bed, the table and the tree).  Smaller ones, like our 2 x 2 wall brick
and chairs, are placed cell by cell, as obstacles of 1 x 1 cells cut from
the PNG file.  That is only for `obstacle` BTiles: those of the other
types (`decoration`, `item`, `crumb` and `harmful`) mapgen looks for whole
at any size, so that they keep their type.

### The map

The map is one PNG file with all the screens, each exactly the size of the
game area (30 x 20 cells: 240 x 160 pixels), side by side as in the game.
Our house is 2 x 2 screens, so its map, `game_data/png/map.png`, is 480 x
320 pixels:

![map.png](../../games/tutorial/game_data/png/map.png)

It is drawn by copying and pasting the BTiles from their PNG files, in an
image editor with an 8 x 8 pixel grid: each BTile must be pasted on the
grid, and nothing else may be drawn, or mapgen will not recognise it.  The
empty space is black.  With many screens, the free map editor
[Tiled](https://www.mapeditor.org/) makes this much easier: the manual
explains [how to draw the map with
it](../manual/15-MAPGEN.md#drawing-the-map-with-tiled).

The doors are just holes in the walls: with the option `--auto-hotzones`,
mapgen looks for black holes across the border between two screens, and
makes a door of each one.  (The other way is to draw each door on the map
as a green rectangle, `00FF00`, across the border: see [the
manual](../manual/15-MAPGEN.md#doors-that-you-draw).)

The map has no floor: the floor speckles are scattered at random by a
`BACKGROUND` line, which mapgen cannot take from a picture, and on the map
they would also block the holes of the doors.  We will add the floor
later.

### The screens: the MAPDEF file

The names, the titles and the hero's start positions of the screens go in
a MAPDEF file, with the name of the map and the extension `.mapdef`:
`game_data/png/map.mapdef`:

```
# the screens of map.png, for mapgen (doc/design/MAPGEN.md): row and column of the
# screen in the map (from 0), and its settings (an _ in the title is a space)
0 0 name=Bedroom title=MARCOS'S_BEDROOM hero.startup_xpos=120 hero.startup_ypos=88
0 1 name=Hallway title=THE_HALLWAY hero.startup_xpos=56 hero.startup_ypos=88
1 0 name=Garden title=THE_GARDEN hero.startup_xpos=120 hero.startup_ypos=88
1 1 name=LivingRoom title=THE_LIVING_ROOM hero.startup_xpos=120 hero.startup_ypos=88
```

Each line gives the row and the column of a screen in the map, counting
from 0, and then its settings: `name`, `title` (with `_` for the spaces,
since the spaces separate the settings), and `hero.startup_xpos` and
`hero.startup_ypos`, which become its `HERO` line.  A screen that is not in
the file gets a name made from its row and column, like
`AutoScreen_001_000`.

### Running mapgen

Copy the four files to your game:

```
cp rage1/games/tutorial/game_data/png/house.tiledef game_data/png/
cp rage1/games/tutorial/game_data/png/tiles.tiledef game_data/png/
cp rage1/games/tutorial/game_data/png/map.png game_data/png/
cp rage1/games/tutorial/game_data/png/map.mapdef game_data/png/
```

and run mapgen in the game directory (it is a single command):

```
rage1/tools/mapgen.pl --screen-cols 30 --screen-rows 20 \
	--game-area-top 1 --game-area-left 1 \
	--hero-sprite-width 16 --hero-sprite-height 24 \
	--auto-hotzones --generate-check-map \
	--game-data-dir mapgen_data \
	game_data/png/house.png game_data/png/tiles.png game_data/png/map.png
```

- `--screen-cols` and `--screen-rows`: the size of a screen, in cells: our
  game area.
- `--game-area-top` and `--game-area-left`: the top left cell of the game
  area, because the positions in the `.gdata` files are on the whole
  Spectrum screen, as in ours.
- `--hero-sprite-width` and `--hero-sprite-height`: the size of Marcos, in
  pixels, so that mapgen puts him, on the other side of a door, just out of
  its hotzone.
- `--auto-hotzones`: find the doors, as we have seen.
- `--generate-check-map`: draw a check map, which we will see below.
- `--game-data-dir`: where to write the files, in the `map`, `flow`,
  `btiles` and `check` directories inside it.  Here it is a new directory,
  `mapgen_data`, because mapgen would overwrite our own
  `map/Bedroom.gdata` and `flow/Bedroom.gdata`, and the rest.
- Then the PNG files: the ones with a TILEDEF file are BTiles, and the one
  without is the map.

mapgen tells what it finds and what it writes:

```
...
Warning: color #000000 (BLACK)  detected but ignored
...
-- Screen (0,0): matched 2 BTILEs, 184 tiny 1x1 BTILEs
-- Screen (0,1): matched 0 BTILEs, 192 tiny 1x1 BTILEs
-- Screen (1,0): matched 3 BTILEs, 176 tiny 1x1 BTILEs
-- Screen (1,1): matched 0 BTILEs, 172 tiny 1x1 BTILEs
Adding automatic HOTZONEs...
Scanning HOTZONEs...
-- Identified 3 global HOTZONEs
-- 3 HOTZONEs were split between screens
-- 6 HOTZONEs were identified
Generating Check-Map file...
-- Check-Map file mapgen_data/check/map-check-map.png was created
Generating Screen GDATA files...
-- File mapgen_data/map/Bedroom.gdata for screen 'Bedroom' was created
-- File mapgen_data/map/Garden.gdata for screen 'Garden' was created
-- File mapgen_data/map/Hallway.gdata for screen 'Hallway' was created
-- File mapgen_data/map/LivingRoom.gdata for screen 'LivingRoom' was created
Generating BTile GDATA files...
-- File mapgen_data/btiles/auto_house_r0_cell_r000c000.gdata for BTILE 'house_r0_cell_r000c000' was created
-- File mapgen_data/btiles/auto_house_r0_Tree.gdata for BTILE 'house_r0_Tree' was created
...
-- File mapgen_data/btiles/auto_tiles_r0_Bed.gdata for BTILE 'tiles_r0_Bed' was created
Generating Flow GDATA files...
-- File mapgen_data/flow/Bedroom.gdata: for screen 'Bedroom' was created
-- File mapgen_data/flow/Garden.gdata: for screen 'Garden' was created
-- File mapgen_data/flow/Hallway.gdata: for screen 'Hallway' was created
-- File mapgen_data/flow/LivingRoom.gdata: for screen 'LivingRoom' was created
MAPGEN Execution successful!
```

(The `...` stand for lines left out here.)  The warning, printed 8 times,
is harmless: it comes from the bubble in `house.png`, a cell with three
colours, which is a sprite and not a BTile; mapgen reads every cell of the
PNG files anyway.  The 3 doors of the house make 6 hotzones, one on each
side of each door.

### What mapgen makes

This is the beginning and the end of `mapgen_data/map/Hallway.gdata`:

```
BEGIN_SCREEN
	NAME	Hallway
	HERO	STARTUP_XPOS=56 STARTUP_YPOS=88
	TITLE	"THE HALLWAY"
	OBSTACLE	NAME=GeneratedBTile_0	BTILE=house_r0_cell_r000c000	ROW=1 COL=1 ACTIVE=1 CAN_CHANGE_STATE=0
	OBSTACLE	NAME=GeneratedBTile_1	BTILE=house_r0_cell_r000c000	ROW=1 COL=2 ACTIVE=1 CAN_CHANGE_STATE=0
	...
	OBSTACLE	NAME=GeneratedBTile_191	BTILE=house_r0_cell_r000c000	ROW=20 COL=30 ACTIVE=1 CAN_CHANGE_STATE=0
	HOTZONE	NAME=GeneratedHotzone_0	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE	NAME=GeneratedHotzone_1	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8
END_SCREEN
```

The walls are 192 `OBSTACLE` lines, one for each cell, all with the BTile
`house_r0_cell_r000c000`: the first cell of `house.png`, which is the
first cell of the wall brick (the names of the generated BTiles start with
the name of their PNG file).  And the two hotzones are exactly our
`DoorWest` and `DoorSouth`, the same position and size, which we worked
out by hand earlier in this chapter.

`mapgen_data/flow/Hallway.gdata` has the rules of the two doors:

```
// Hotzone 'GeneratedHotzone_0' screen-warp rule
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_0
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=224
END_RULE

// Hotzone 'GeneratedHotzone_1' screen-warp rule
BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE GeneratedHotzone_1
	DO	WARP_TO_SCREEN DEST_SCREEN=LivingRoom DEST_HERO_Y=16
END_RULE
```

They are our rules, but mapgen works out where Marcos appears: going west,
at `X=224`, so that his right side (224 + 16 = 240) touches the hotzone of
the bedroom's door, which starts at `X=240`; going south, at `Y=16`, just
under the hotzone of the living room's door (from 8 to 15).  We chose 208
and 24, one cell further in; both work.

And this is the check map, `mapgen_data/check/map-check-map.png`: the
BTiles that mapgen recognised are outlined in red, and the hotzones in
green.  Each door is two hotzones, one on each side of the border:

![The check map](img/070-mapgen-check-map.png)

It is the quickest way to check that every door got its hotzones.  As for
the BTiles, mapgen must recognise every cell of the map: if a cell is not
in any BTile PNG file (say, a stray pixel, or a BTile pasted off the
grid), it stops and says where it is, e.g.:

```
** Error: The following main map cells (row,col) could not be identified as BTILEs:
  Cell (7,7) (pixel x=56,y=56) matches no BTILE
```

### Using the generated files

In a game made with mapgen, the files go straight into the game, with
`--game-data-dir game_data`, and each time the map changes we run mapgen
again, which writes them again.  So the generated files are never edited
by hand: what the map does not have goes in other files.

- The BTiles: mapgen writes its own (`btiles/auto_*.gdata`), so our
  hand-made BTiles that it replaces become redundant and should be
  removed: `Bed`, `Table`, `ChairRight` and `ChairLeft` (all of
  `Furniture.gdata`), `Tree` (all of `Garden.gdata`) and `Wall` (in
  `House.gdata`, which keeps `Floor`).
- The rules: mapgen only writes the flow files named after the screens,
  like `flow/Hallway.gdata`, so our own rules go in other flow files.
- What we add to the screens, like the floor: a `PATCH_SCREEN` block adds
  lines to a screen that is defined in another file (we will use it again
  in [chapter 13](TUT130-BUILD128.md)).  Its files go in the directory
  `game_data/patches/map/`.  For the floor, a file
  `game_data/patches/map/Floor.gdata` with:

  ```
  // the floor speckles of the rooms, which the map does not have
  PATCH_SCREEN NAME=Bedroom
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN

  PATCH_SCREEN NAME=Hallway
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN

  PATCH_SCREEN NAME=LivingRoom
  	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
  END_SCREEN
  ```

  The enemies and the items of the next chapters would go in patches too
  (see [`PATCH_SCREEN`](../manual/03-GDATA-FILES.md#patch_screen) in the manual).

I built a copy of our game in this way: the screens and the door rules
made by mapgen, plus this floor patch.  Marcos goes through every door,
both ways, as in our game; here he has just come back to the living room
from the garden:

![The living room of the generated house](img/070-mapgen-livingroom.png)

The price is memory.  The generated walls are one `OBSTACLE` for each
cell, where ours are one for each brick of 2 x 2 cells, and that copy of
the game needed 3286 more bytes than ours (`make mem`, from [chapter
2](TUT020-SKELETON.md)).  The option `--coalesce-tiny-btiles` joins these
1 x 1 cells into bigger BTiles: with it, the bedroom has 15 `OBSTACLE`
lines instead of 186, and the copy needed 1477 more bytes than ours.

RAGE1 also has a test game made with mapgen, `games/mapgen`, with a map of
3 x 2 screens: `make build-mapgen`, in the RAGE1 directory, runs mapgen on
it and builds it.

The house is ready, but it is too quiet.  In the next chapter we bring in
the ghosts and the bees.

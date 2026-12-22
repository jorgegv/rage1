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
correctly.  This is our map, from [chapter 3](TUT030-STORY.md):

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
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	// door west, to Bedroom; door south, to LivingRoom
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32 ACTIVE=1
	HOTZONE		NAME=DoorSouth	X=104 Y=160 PIX_WIDTH=64 PIX_HEIGHT=8 ACTIVE=1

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
its screen (the rules refer to it by this name), a position and a size,
and `ACTIVE=1`: it is active from the start of the game.  The position and
the size can be given in cells (`ROW`, `COL`, `WIDTH`, `HEIGHT`) or, as
here, in pixels (`X`, `Y`, `PIX_WIDTH`, `PIX_HEIGHT`), on the whole
Spectrum screen as the hero's start position.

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
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32 ACTIVE=1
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
[DATAGEN.md](../DATAGEN.md), section "FLOWGEN", and the recipe for doors
in [RECIPES.md](../RECIPES.md), section "Jumping from one screen to
another".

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

The house is ready, but it is too quiet.  In the next chapter we bring in
the ghosts and the bees.

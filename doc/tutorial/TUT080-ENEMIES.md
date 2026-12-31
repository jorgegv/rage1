_[Versión en español](es/TUT080-ENEMIES.md)_

# Add some enemies

Our house has four rooms now, and Marcos can walk all over it, but it is a
very quiet house.  Too quiet for an adventure!  As the story says, at night
ghosts float along the hallway and the living room, and bees buzz around
the garden.  In this chapter we add them, and we also give Marcos his soap
bubble gun, so that he can defend himself.

An enemy in RAGE1 has two parts:

- A **sprite**: its graphics, with its animation frames and sequences.  It
  is defined once, in `game_data/sprites`, as we did with Marcos in
  [chapter 4](TUT040-HERO.md).

- An **`ENEMY` line** in each screen where the enemy appears, in
  `game_data/map`: where it is, how it moves and how fast, its colour and
  which animation sequences it uses.

So one sprite can be used by many enemies: our two ghosts share the
`Ghost` sprite, and our two bees share the `Bee` sprite.

## Copying the sprites

This chapter needs three new sprites: the ghost, the bee and Marcos's
soap bubble.  The bee's file is long, so, as with Marcos in [chapter
4](TUT040-HERO.md), copy the three of them from the tutorial game.  In the
game directory, type:

```
cp rage1/games/tutorial/game_data/sprites/Ghost.gdata game_data/sprites/
cp rage1/games/tutorial/game_data/sprites/Bee.gdata game_data/sprites/
cp rage1/games/tutorial/game_data/sprites/Bubble.gdata game_data/sprites/
```

Let's see what is in them.

## The ghost sprite

The ghost comes from Famargon's `sprite.png`, which I copied to
`game_data/png/` as all the other graphics.  It has 2 frames of 16x16
pixels, drawn in black, with the mask in red.  This is
`game_data/sprites/Ghost.gdata`:

```
// the ghost: 16x16 pixels, 2 frames
// graphics: black pixels are drawn (in the enemy's COLOR), red pixels are the mask
BEGIN_SPRITE
	NAME	Ghost
	ROWS	2
	COLS	2
	FRAMES	2

	PNG_DATA	FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
	PNG_MASK	FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000

	PNG_DATA	FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
	PNG_MASK	FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000
END_SPRITE
```

It works just like Marcos's sprite: `ROWS` and `COLS` give its size in
character cells (2x2 cells are 16x16 pixels), `FRAMES` says how many
frames it has, and each frame is a `PNG_DATA` line (the pixels of colour
`FGCOLOR` are drawn) and a `PNG_MASK` line (the pixels of colour
`MASKCOLOR` are the mask).  Notice that here the drawn colour is black
(`FGCOLOR=000000`), while Marcos is drawn in white: you choose the colour
that suits your PNG file.  The colour the enemy has on the screen is not
the one in the PNG: it is given by the enemy's `COLOR` (see below).

The ghost has no `SEQUENCE` lines: a sprite always has a sequence called
`Main`, with all its frames in order, and the ghost needs nothing else: it
just wobbles between its two frames.

As with the hero, you could also draw the sprite with `PIXELS` and `MASK`
lines, one line of text per row of pixels (see the example in the "SPRITE
data" section of [DATAGEN.md](../design/DATAGEN.md)).  It works, but it is much
clumsier than drawing in an image editor and exporting a PNG file, and it
makes the `.gdata` files very long.  I always use PNG files.

## The bee sprite

The bee is a bit more interesting.  It comes from Famargon's
`sprites-enemigos.png` ("enemy sprites", in Spanish), which has 4 frames of
a bee flying to the left.  But our bees fly to the right too, and I did not
want to draw the same frames again, mirrored.  RAGE1 can do it for me: the
`HMIRROR=1` argument of `PNG_DATA` and `PNG_MASK` flips the graphic
horizontally.  This is `game_data/sprites/Bee.gdata` (I left out frames 1
to 3 and 5 to 7, which are the same lines with other `XPOS` values):

```
// the bee: 16x16 pixels, 4 frames flying left; the same frames mirrored
// (HMIRROR=1) fly right
BEGIN_SPRITE
	NAME	Bee
	ROWS	2
	COLS	2
	FRAMES	8

	// frames 0-3: flying left
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000
	...

	// frames 4-7: flying right, mirrored
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF HMIRROR=1
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000 HMIRROR=1
	...

	SEQUENCE	NAME=FlyLeft	FRAMES=0,1,2,3
	SEQUENCE	NAME=FlyRight	FRAMES=4,5,6,7
END_SPRITE
```

So the sprite has 8 frames, and two animation sequences, `FlyLeft` and
`FlyRight`, which we will use when we place the bees in the garden.

## Placing the ghosts

Now we put a ghost in the hallway.  An enemy is placed with an `ENEMY`
line in the screen's `.gdata` file.  Add this one to
`game_data/map/Hallway.gdata`, after the `HERO` line:

```
	ENEMY		NAME=HallGhost	SPRITE=Ghost	COLOR=INK_WHITE	MOVEMENT=LINEAR XMIN=184 YMIN=24 XMAX=184 YMAX=136 INITX=184 INITY=40 DX=0 DY=1 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

It is a long line, so let's see it bit by bit:

- `NAME=HallGhost`: every enemy has its own name.  It does not need to be
  the sprite's name.
- `SPRITE=Ghost`: the sprite we have just defined.
- `COLOR=INK_WHITE`: the colour of the enemy on the Spectrum, one of the
  `INK_*` colours.
- `MOVEMENT=LINEAR`: the enemy moves in a straight line, `DX` pixels
  horizontally and `DY` pixels vertically at each step.  Our ghost moves 1
  pixel down at each step (`DX=0 DY=1`).
- `XMIN`, `YMIN`, `XMAX`, `YMAX`: the rectangle where the enemy moves, in
  screen pixels (the same coordinates as the hero's position and the
  hotzones of [chapter 7](TUT070-MAP.md)).  When the enemy reaches an edge
  of the rectangle, it turns round.  Our ghost has `XMIN=XMAX=184`, so it
  goes up and down a vertical line, from Y=24 to Y=136.
- `INITX`, `INITY`: where the enemy is when Marcos enters the screen.
- `SPEED_DELAY`: how many frames (1/50 s each) the enemy waits between two
  steps.  1 is the fastest.
- `ANIMATION_DELAY`: how many frames each animation frame is shown.  25
  means that the ghost changes its frame twice per second: a slow,
  ghostly wobble.
- `BOUNCE=1`: the enemy also turns round when it hits an obstacle (the
  walls, the furniture).  With `BOUNCE=0` it goes through obstacles.

The ghost in the living room is the same, but it floats left and right
(`DX=1 DY=0`, `YMIN=YMAX=120`), and it is cyan.  Add it to
`game_data/map/LivingRoom.gdata`, after the `HERO` line:

```
	ENEMY		NAME=RoomGhost	SPRITE=Ghost	COLOR=INK_CYAN	MOVEMENT=LINEAR XMIN=24 YMIN=120 XMAX=216 YMAX=120 INITX=180 INITY=120 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

All the `ENEMY` arguments are described in the "SCREEN data" section of
[DATAGEN.md](../design/DATAGEN.md).

## Placing the bees

The bees in the garden fly left and right, and they must look the way
they fly: `FlyRight` when they go right and `FlyLeft` when they go left.
RAGE1 changes the sequence for us when the enemy turns round.  Add these
lines to `game_data/map/Garden.gdata`, after the trees:

```
	// the bees fly over the trees (BOUNCE=0), and turn round at the ends
	// of their way: FlyRight while X grows, FlyLeft while it falls
	ENEMY		NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
	ENEMY		NAME=Bee2	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=128 XMAX=216 YMAX=128 INITX=60 INITY=128 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
```

The new arguments are:

- `SEQUENCE_A`, `SEQUENCE_B`: the two animation sequences of the enemy.
- `CHANGE_SEQUENCE_HORIZ=1`: when the enemy turns round horizontally, it
  switches between the two: sequence A while X grows (flying right),
  sequence B while X falls (flying left).  There is also
  `CHANGE_SEQUENCE_VERT`, for enemies that go up and down.
- `INITIAL_SEQUENCE`: the sequence at the start.  Our bees start flying to
  the right (`DX` is positive), so it is `FlyRight`.

The bees have `BOUNCE=0`: they fly over the trees instead of turning round
when they reach one, as bees do.  And they are faster than the ghosts: the
first one moves 2 pixels at each step, and they flap their wings every 4
frames.

## What happens when an enemy touches Marcos

Nothing else is needed: the engine moves the enemies, animates them, and
checks if one touches Marcos.  When it does, Marcos loses one of the lives
that we gave him in [chapter 4](TUT040-HERO.md) (`LIVES NUM_LIVES=3`),
and he and the enemies of the screen go back to their start positions:
the enemies to their `INITX` and `INITY`, and Marcos to the
`STARTUP_XPOS` and `STARTUP_YPOS` of the screen's `HERO` line.  This is
why every screen of our game has a `HERO` line, and not only the first
one.  When he loses his last life, the game is over.

The enemies also go back to their start positions each time Marcos enters
their screen.

## Marcos's bubble gun

Marcos is not defenceless: he has a toy gun that shoots soap bubbles.  The
bubble is a sprite like the others, 8x8 pixels, with a single frame, cut
from `house.png`.  This is `game_data/sprites/Bubble.gdata`:

```
// the soap bubble that Marcos shoots: 8x8 pixels, 1 frame
BEGIN_SPRITE
	NAME	Bubble
	ROWS	1
	COLS	1
	FRAMES	1

	PNG_DATA	FILE=game_data/png/house.png XPOS=64 YPOS=0 WIDTH=8 HEIGHT=8 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/house.png XPOS=64 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF0000
END_SPRITE
```

A bullet sprite must be 1x1 cell.  To give the gun to Marcos, replace
the template's `BULLET` line of his hero definition (the one with
`SPRITE=Bullet01`, from [chapter 4](TUT040-HERO.md)), in
`game_data/heroes/Marcos.gdata`, with this one:

```
	BULLET		SPRITE=Bubble DX=3 DY=3 DELAY=0 MAX_BULLETS=2 RELOAD_DELAY=10 COLOR=INK_WHITE
```

- `SPRITE=Bubble`: the bullet's sprite.
- `DX`, `DY`: how many pixels the bubble moves at each step, horizontally
  and vertically.
- `DELAY`: the frames between two steps of the bubble (0: it moves at every
  frame).
- `MAX_BULLETS=2`: at most two bubbles on the screen at the same time.
- `RELOAD_DELAY=10`: Marcos must wait at least 10 frames between two shots.
- `COLOR=INK_WHITE`: the bubbles are white, like Marcos (his `COLOR`, from
  [chapter 4](TUT040-HERO.md)), over any cell.

Nothing uses the template's bullet sprite now.  You can leave it, but I
prefer to delete it:

```
rm game_data/sprites/Bullet01.gdata
```

Marcos shoots with SPACE, in the direction he faces.  A bubble flies until
it hits an enemy, an obstacle or the edge of the game area.  An enemy hit
by a bubble is gone for the rest of the game, even if Marcos leaves the
screen and comes back.  The `BULLET` line has more options (a different
frame for each direction, a weapon that must be found first, autofire):
see the "HERO data" section of [DATAGEN.md](../design/DATAGEN.md).

## Let's play

Build the game and run it, from your game directory:

```
make build
make run
```

(The game of this tutorial is in the RAGE1 directory, so there it is
`make build target_game=games/tutorial`, and then `make run`.)

Walk to the hallway and say hello to the ghost, and then go down to the
living room and to the garden.  This is the garden, with the two bees and
a bubble on its way:

![The garden, with the two bees and a soap bubble](img/080-garden.png)

Now the house is a dangerous place.  But there is still nothing to do in
it!  In the next chapter we will scatter Marcos's toys around the house.

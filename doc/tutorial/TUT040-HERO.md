_[Versión en español](es/TUT040-HERO.md)_

# Design the hero

The hero is the character the player moves around the game.  In RAGE1 the
hero is made of two parts, each in its own file:

- a **sprite**, in `game_data/sprites/`: the graphics, that is, the
  animation frames and the animation sequences, and
- the **hero** itself, in `game_data/heroes/`: which sprite it uses, how it
  moves, how many lives it has, and what it shoots.

Our hero is Marcos.  In this chapter we replace the template's hero with
him, drawn from a PNG file, and give him his lives.

## Sprites and JSP

A sprite is a graphic that moves over the background without destroying
it.  Our game draws its sprites with the JSP library (we selected it in
[chapter 2](TUT020-SKELETON.md) with `GFX_BACKEND JSP`); a ZX game can use
SP1 instead, but nothing in this chapter changes with the library: the
sprite files are the same for both.  See the
[introduction](TUT000-INTRO.md) for the differences between them.

A sprite has a size in character cells (8 x 8 pixels each), and one or
more **frames**: the drawings that the engine shows one after another to
animate it.  Each frame has two parts:

- the **pixels**: the points of the drawing, which are drawn in the
  sprite's colour, and
- the **mask**: the points of the sprite's rectangle which are
  transparent, where the background shows through.

The points that are neither pixels nor mask are left empty, in the paper
colour, over the background: they make the outline of the sprite, so that
it can be seen over any background.

## Copying the graphics

All the graphics of the tutorial game are PNG files in
`games/tutorial/game_data/png/` in the RAGE1 directory.  Our game has its
own copy of RAGE1 as its `rage1` directory (see [chapter
2](TUT020-SKELETON.md)), so we can copy them from there into a new
`game_data/png` directory of our game.  In the game directory, type:

```
mkdir game_data/png
cp rage1/games/tutorial/game_data/png/*.png game_data/png/
```

We will use the five files in this chapter and the next ones.  The hero
comes from `marcos-sprites.png`, which holds all the frames of Marcos:

![Marcos's frames](../../games/tutorial/game_data/png/marcos-sprites.png)

Each frame is 16 x 24 pixels.  The drawing is in white and the mask in red,
and black is the outline.  The top row has the 6 frames of Marcos walking
right and the 6 of him walking up; the bottom row has the 6 frames walking
left (from right to left) and the 6 walking down.  The last two frames of
each row are the steady frames, which we will see below.

You can draw your own graphics with any image editor that saves PNG files
(GIMP, for instance).  Drawing them in only a few colours makes things
easier: here, white for the pixels and red for the mask.

## The sprite

Our sprite is `game_data/sprites/Marcos.gdata`.  It is long, because it
has 28 frames, so copy it from the tutorial game instead of typing it:

```
cp rage1/games/tutorial/game_data/sprites/Marcos.gdata game_data/sprites/
```

and remove the template's hero sprite, which we do not need any more:

```
rm game_data/sprites/Hero.gdata
```

This is the beginning of the file:

```
// Marcos, the hero: 16x24 pixels (2 columns, 3 rows of cells)
// graphics: white pixels are drawn, red pixels are the mask (transparent)
BEGIN_SPRITE
	NAME	Marcos
	ROWS	3
	COLS	2
	FRAMES	28

	// WalkRight: frames 0-5
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	...
```

- `NAME`: the name of the sprite.  The hero refers to the sprite by this
  name.
- `ROWS` and `COLS`: the size of the sprite in character cells: 3 rows and
  2 columns are 24 x 16 pixels.
- `FRAMES`: the number of frames.
- Each frame is a `PNG_DATA` line and a `PNG_MASK` line.  Both take the
  same rectangle of the PNG file: `XPOS` and `YPOS` are the pixel
  coordinates of its top left corner, and `WIDTH` and `HEIGHT` its size.
  `PNG_DATA` takes as pixels the points of the colour `FGCOLOR` (`FFFFFF`,
  white, as an RGB hex value), and `PNG_MASK` takes as mask the points of
  the colour `MASKCOLOR` (`FF0000`, red).  The frames are numbered from 0 in
  the order of the lines.

The file name in `FILE` is relative to the game directory: our PNG files are in
`game_data/png/`.  As you can see, there is no need for a PNG file for each
frame, nor for each sprite: you can put all your graphics in a single PNG
and take every frame from its own rectangle.

At the end of the file come the animation sequences:

```
	SEQUENCE	NAME=WalkRight	FRAMES=0,1,2,3,4,5
	SEQUENCE	NAME=WalkLeft	FRAMES=6,7,8,9,10,11
	SEQUENCE	NAME=WalkUp	FRAMES=12,13,14,15,16,17
	SEQUENCE	NAME=WalkDown	FRAMES=18,19,20,21,22,23
END_SPRITE
```

A sequence is a list of frames, which the engine shows in a loop while the
sequence is running.  Marcos has one for each direction.  Frames 24 to 27,
the steady frames, are in no sequence: the hero uses them when he stops.

The full syntax of sprites is in [DATAGEN.md](../DATAGEN.md), section
"SPRITE data".

## The hero

Now the hero.  Replace the template's hero file,
`game_data/heroes/Hero01.gdata`, with a new one,
`game_data/heroes/Marcos.gdata`:

```
rm game_data/heroes/Hero01.gdata
```

```
BEGIN_HERO
	NAME		Marcos
	SPRITE		Marcos
	COLOR		INK_WHITE
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
	ANIMATION_DELAY	3
	HSTEP		2
	VSTEP		2
	LIVES		NUM_LIVES=3 BTILE=Life
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3
END_HERO
```

- `SPRITE`: the sprite we have just defined.
- `COLOR`: the hero's colour, white, the ink of the screen.  Without it,
  Marcos would take the ink of each cell he walks over, and on a cell drawn
  in black on black (the floor has some, as we will see in chapter 6) he
  would vanish behind a black square.
- `SEQUENCE_UP`, `SEQUENCE_DOWN`, `SEQUENCE_LEFT`, `SEQUENCE_RIGHT`: the
  animation sequence for each direction in which the hero walks.
- `STEADY_FRAMES`: the frame shown when the hero stops, after walking in
  each direction: he keeps looking the way he was going.
- `ANIMATION_DELAY`: the time between two frames of the animation, in
  screen frames (1/50 of a second).
- `HSTEP`, `VSTEP`: how many pixels the hero moves at each step,
  horizontally and vertically: his speed.
- `LIVES`: Marcos starts with 3 lives, and each life is shown in the
  lives area of the screen with the BTile `Life` (below).
- `BULLET`: what the hero shoots.  For now this is the template's line,
  with the template's bullet sprite `Bullet01`; Marcos gets his soap
  bubbles in [chapter 8](TUT080-ENEMIES.md).

All the hero settings are in [DATAGEN.md](../DATAGEN.md), section "HERO
data".

## The lives

The lives are drawn with a **BTile**, a static graphic made of character
cells.  We will see BTiles in detail in [chapter 6](TUT060-BTILES.md); for
now we need just one, the life icon, which is in `house.png` (a smiling
face, the third 16 x 16 square).  Copy its file, and remove the template's
life BTile:

```
cp rage1/games/tutorial/game_data/btiles/Life.gdata game_data/btiles/
rm game_data/btiles/Live.gdata
```

This is `game_data/btiles/Life.gdata`:

```
// the life icon, drawn once per life in the LIVES_AREA
BEGIN_BTILE
	NAME	Life
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/house.png XPOS=32 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

The template's screen uses the old life BTile as a decoration, to show how
to put a BTile on a screen.  Its BTile is gone, so in
`game_data/map/Screen01.gdata` change `BTILE=Live` to `BTILE=Life` in this
line:

```
        DECORATION      NAME=Test    BTILE=Life ROW=16 COL=18 ACTIVE=1 CAN_CHANGE_STATE=0
```

(We cannot just delete the line: every screen must have at least one
BTile, and datagen, the RAGE1 tool that reads the `.gdata` files during the
build, stops the build with "Screen 'Screen01' has no Btiles" otherwise.)

Our icon is 2 cells high, and the template's lives area is only one line
high, at the bottom of the screen.  So in `game_data/game_config/Game.gdata`
change the `LIVES_AREA` line to make it two lines high, and 8 columns wide
(room for 4 icons):

```
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
```

We will see the screen areas in the next chapter.

## Let's see him

Build the game and run it:

```
make build
make run
```

Marcos is now the hero, with his three lives at the bottom left of the
screen (and a fourth smiling face in the game area: the test
decoration).  Walk him around with Q, A, O and P: he turns to each direction,
and looks that way when he stops.

![Marcos in the template's screen](img/040-hero.png)

The screen is still the empty screen of the template.  In the next chapter
we start building the house.

# Sprites: the graphics that move

[Manual](README.md) · previous: [BTiles](05-BTILES.md) · next: [Screens](07-SCREENS.md)

A sprite is a graphic that moves over the scenery without erasing it: the hero, an enemy, a
bullet. You draw it, as text or in a PNG image, say which parts of it are transparent, and give
it several pictures if you want it to be animated. This chapter explains how to draw sprites.
How they move is in [The hero](08-HERO.md) and [Enemies](09-ENEMIES.md).

![The garden of games/tutorial: Marcos, in the corner, and the two bees are sprites](img/zx-tutorial-garden.png)

## In short

This is the ghost of `games/tutorial`. It has 2 rows and 2 columns of **cells** (squares of 8x8
pixels), that is, 16x16 pixels, and 2 pictures, called **frames**:

```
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

In the image, the black pixels are the ghost and the red ones are transparent. There are two lines
for each frame: `PNG_DATA` takes the drawing and `PNG_MASK` the transparent part.

Sprites go in files of `game_data/sprites/`, one or several in each file.

## Who uses a sprite

| Who | Where you name the sprite | Size |
|---|---|---|
| The hero | `SPRITE` of the [hero](08-HERO.md) | any |
| An enemy | `SPRITE=` of the `ENEMY` line on a [screen](09-ENEMIES.md) | any |
| The hero's bullets | `SPRITE=` of `BULLET`, in the [hero](08-HERO.md) | always 1 row by 1 column |

Several enemies can use the same sprite, each with its own colour. A sprite that nobody uses is
left out of the game, so it takes no memory. You don't have to say where a sprite is stored in a
128K game: datagen, the tool that reads the GDATA files, puts it where it is needed.

## All the directives

| Directive | Needed? | What it is |
|---|---|---|
| [`NAME`](#name-rows-cols-and-frames) | yes | The name of the sprite |
| [`ROWS`, `COLS`](#name-rows-cols-and-frames) | yes | Its size, in cells |
| [`FRAMES`](#name-rows-cols-and-frames) | yes | How many frames it has |
| [`PIXELS`](#drawing-as-text-pixels-and-mask) | yes, or a PNG | One line of pixels |
| [`MASK`](#drawing-as-text-pixels-and-mask) | yes, or a PNG | One line of the mask |
| [`PNG_DATA`](#drawing-in-a-png-png_data-and-png_mask) | no | Takes the pixels from a PNG image |
| [`PNG_MASK`](#drawing-in-a-png-png_data-and-png_mask) | no | Takes the mask from a PNG image |
| [`SEQUENCE`](#animation-frames-and-sequence) | no | An order in which to show the frames |
| [`CPC_PNG_DATA`](#art-for-the-cpc-cpc_png_data-cpc-only) | no | Another drawing for the CPC, in more colours |
| [`REAL_PIXEL_WIDTH`, `REAL_PIXEL_HEIGHT`](#real_pixel_width-and-real_pixel_height-bullets-on-the-zx) | no | The real size of a bullet |

## NAME, ROWS, COLS and FRAMES

```
	NAME	Marcos
	ROWS	3
	COLS	2
	FRAMES	28
```

| Directive | Needed? | What it is |
|---|---|---|
| `NAME` | yes | Letters, digits and `_`, without spaces |
| `ROWS` | yes | Height in cells (8 pixels each) |
| `COLS` | yes | Width in cells |
| `FRAMES` | yes | Number of frames, 1 to 255. Write `FRAMES 1` if it is not animated |

Draw up to the edges of this rectangle if you want. When a sprite is between two cells it needs one
more row and one more column on the screen, but RAGE1 adds them itself. You don't have to leave
anything empty.

The rectangle is also the size that the game uses for movement: a hero of 3 rows by 2 columns is
16 pixels wide and 24 high when he tries to go through a door, although his drawing is thinner.

## The mask

A sprite is a rectangle, but a ghost is not. The **mask** says which pixels of the rectangle are
transparent. The pixels that are neither in the drawing nor in the mask are **solid**: they cover
the background.

![A ghost: the drawing, its pixels, its mask, the result over a brick wall, and the result without a mask](img/06-mask.png)

In the last picture nothing is transparent, and the ghost carries a white box around it. In the
one before it you see the wall through the corners, but not through the eyes, which are not in the
mask. (The bricks behind the ghost are blue because of [the colour rules](#the-colour-of-a-sprite)
of the ZX.)

These are the four combinations for each pixel:

| In the drawing (`PIXELS`) | In the mask (`MASK`) | You see |
|---|---|---|
| yes | no | the sprite, in its colour |
| no | no | the paper (background) colour of the cell: it covers what is behind |
| no | yes | what is behind the sprite |
| yes | yes | the sprite, in its colour. Don't do this if your game is also for the CPC, see below |

A sprite looks better with an outline of solid pixels, one pixel wide, around it: it stays clear
over any background.

## Drawing as text: PIXELS and MASK

Each line is one line of pixels, from top to bottom, and **each pixel is two characters**:

| | In `PIXELS` | In `MASK` |
|---|---|---|
| `##` | a pixel of the drawing | a transparent pixel |
| `..` | nothing | not transparent |

This is a bullet of `games/default`, a ball of 5x5 pixels in a sprite of one cell:

```
BEGIN_SPRITE
	NAME	Bullet01
	ROWS	1
	COLS	1
	FRAMES	1

	PIXELS	..######........
	PIXELS	##....####......
	PIXELS	##..######......
	PIXELS	##########......
	PIXELS	..######........
	PIXELS	................
	PIXELS	................
	PIXELS	................

	MASK	##......########
	MASK	..........######
	MASK	..........######
	MASK	..........######
	MASK	##......########
	MASK	################
	MASK	################
	MASK	################
END_SPRITE
```

- A line has 16 characters for each column of the sprite.
- There are `ROWS` x 8 lines of `PIXELS` for each frame, and the same number of `MASK`.
- With several frames, write the lines of frame 0, then those of frame 1, and so on. You can write
  the `PIXELS` and the `MASK` of a frame together, and then those of the next, as in
  `games/default/game_data/sprites/Ghost01.gdata`.

## Drawing in a PNG: PNG_DATA and PNG_MASK

Draw all your sprites in one or several PNG images, and use one colour for the drawing, another one
for the transparent part, and any other one for the solid part. A usual choice is white for
the drawing, black for the outline, and red for the mask. This is the image of Marcos, the hero of
`games/tutorial`, enlarged, with the number of each frame:

![The 28 frames of Marcos, in white, black and red](img/06-frames.png)

And this is how frame 0 and frame 1 are taken from it:

```
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
	PNG_DATA	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/marcos-sprites.png XPOS=16 YPOS=0 WIDTH=16 HEIGHT=24 MASKCOLOR=FF0000
```

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | The PNG file, from the directory of the game: `game_data/png/<name>.png` |
| `XPOS`, `YPOS` | yes | The top left pixel of the rectangle. The first pixel of the image is 0,0 |
| `WIDTH` | yes | Width of the rectangle in pixels: `COLS` x 8 |
| `HEIGHT` | yes | Height in pixels: `ROWS` x 8 for one frame |
| `FGCOLOR` | yes, in `PNG_DATA` | The colour of the drawing, `RRGGBB` in hexadecimal |
| `MASKCOLOR` | yes, in `PNG_MASK` | The colour of the transparent part, `RRGGBB` in hexadecimal |
| `HMIRROR` | no | `1`: mirror the frame, left to right |
| `VMIRROR` | no | `1`: mirror the rectangle, top to bottom. If it has several frames, their order is reversed too |

- **Each line adds one frame**, in the order in which you write them. The frames can be anywhere in
  the image, and even in different images.
- You can also draw the frames one below the other, and take them all with one `PNG_DATA` and one
  `PNG_MASK`. Then `HEIGHT` is `ROWS` x 8 x the number of frames.
- `FGCOLOR` and `MASKCOLOR` must be colours of the ZX: `000000`, or components of only `00` and
  `C0` (normal colours), or of only `00` and `FF` (bright ones). Each pixel of the image is taken as
  the nearest of them before it is compared. The [table](05-BTILES.md) in the chapter of BTiles has
  them all.
- These colours only separate the parts of the drawing. They are not the colour of the sprite in the
  game.
- Transparent pixels of the PNG do not count as transparent. Paint them with the colour of the mask.

### Mirrored frames

If your character walks to the left as he walks to the right, draw him only once. The bees of
`games/tutorial` have 4 frames that fly left. The same 4, mirrored, fly right:

```
	// frame 0: flying left
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000

	// frame 4: the same, flying right
	PNG_DATA	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 FGCOLOR=FFFFFF HMIRROR=1
	PNG_MASK	FILE=game_data/png/sprites-enemigos.png XPOS=0 YPOS=0 WIDTH=16 HEIGHT=16 MASKCOLOR=FF0000 HMIRROR=1
```

`XPOS` and `YPOS` are the same as without the mirror: only the rectangle is mirrored. Write the
mirror in both lines, `PNG_DATA` and `PNG_MASK`. A mirrored frame saves you drawing, but not
memory: it takes as much as any other.

> In a BTile the arguments have other names (`PNG_HMIRROR`, `PNG_VMIRROR`, `PNG_ROTATE`). In a
> sprite they are an error, and it cannot be rotated.

## The colour of a sprite

On the ZX the colours belong to the cells of the screen, two for each cell: the **ink** and the
**paper**. A sprite has no colours of its own: when it enters a cell, it can change the ink of that
cell. So the colour is not given here, but where the sprite is used, with `COLOR` of the
[hero](08-HERO.md), of `BULLET`, or of each [enemy](09-ENEMIES.md):

```
	ENEMY	NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW \
		MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 \
		SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0
```

Only the ink changes; the paper and the brightness of the cell stay. And it changes in **all the
cells** that the rectangle of the sprite touches, also where the sprite is transparent. This is
Marcos, whose colour is white, next to a wall of red and white bricks:

![Marcos in a corner: the bricks in the cells around him have become white](img/06-clash.png)

It happens in all the games of the ZX. To make it less visible, keep the floor clear where things
move, use a black paper, or give the sprite the ink of the scenery. A hero without `COLOR` takes the
ink that each cell has. More in [Colour](14-COLOUR.md).

`ATTR` lines are only for BTiles: in a sprite they are an error.

## Animation: FRAMES and SEQUENCE

A **sequence** is a list of frames, in the order in which they are shown. When it ends, it starts
again.

```
	SEQUENCE	NAME=FlyLeft	FRAMES=0,1,2,3
	SEQUENCE	NAME=FlyRight	FRAMES=4,5,6,7
```

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | Letters, digits and `_`. Not `Main` |
| `FRAMES` | yes | Frame numbers separated by commas, **without spaces**. The first frame is 0 |

You can repeat frames (`FRAMES=0,1,2,1`), or use the same frame in several sequences. The
frames must exist: with `FRAMES 8` they are 0 to 7.

Every sprite has a sequence called `Main` without writing it: all its frames, from the first to the
last. The name is reserved, so you cannot define it. If that order is all you need, write no
`SEQUENCE`.

Each user of a sprite has its own way of naming the sequences:

| Who | How it chooses the frame |
|---|---|
| The hero | One sequence for each direction (`SEQUENCE_UP`, `SEQUENCE_DOWN`, `SEQUENCE_LEFT`, `SEQUENCE_RIGHT`), and one frame for standing still in each (`STEADY_FRAMES`) |
| An enemy | `Main`, or the one in `INITIAL_SEQUENCE`. It can change between two, `SEQUENCE_A` and `SEQUENCE_B`, when it turns |
| A bullet | It is not animated. It has one frame for each direction: `SPRITE_FRAME_UP`, `SPRITE_FRAME_DOWN`, `SPRITE_FRAME_LEFT`, `SPRITE_FRAME_RIGHT`; without them, frame 0 |

Marcos has four sequences of six frames, and frames 24 to 27 for standing still:

```
	SEQUENCE	NAME=WalkRight	FRAMES=0,1,2,3,4,5
	SEQUENCE	NAME=WalkLeft	FRAMES=6,7,8,9,10,11
	SEQUENCE	NAME=WalkUp	FRAMES=12,13,14,15,16,17
	SEQUENCE	NAME=WalkDown	FRAMES=18,19,20,21,22,23
```

And his hero definition uses them like this:

```
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
```

The speed of the animation is also there, in `ANIMATION_DELAY`. See [The hero](08-HERO.md) and
[Enemies](09-ENEMIES.md).

## Art for the CPC: CPC_PNG_DATA (CPC only)

The CPC can use the sprites that you drew for the ZX, in one colour. `CPC_PNG_DATA` gives a sprite
another drawing, only for the CPC, with up to 4 colours in its video mode 1 and up to 16 in mode 0:

```
PATCH_SPRITE	NAME=Bullet01
	CPC_PNG_DATA	FILE=game_data/png/bullet.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8 MASKCOLOR=FF00FF
END_SPRITE
```

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | The PNG file, as in `PNG_DATA` |
| `XPOS`, `YPOS` | yes | The top left pixel of the rectangle |
| `WIDTH`, `HEIGHT` | yes | Its size in pixels. The whole sprite needs `COLS` x 8 by `ROWS` x 8 x `FRAMES` |
| `MASKCOLOR` | yes | The colour of the transparent pixels, `RRGGBB` in hexadecimal. The same in all the lines of the sprite |

There are no other arguments: these frames cannot be mirrored. Several lines are put one below the
other, in order, so you can write one line for each frame. One line gives both the drawing and the
mask.

It depends on the video mode of the game, `CPC_MODE`:

| `CPC_MODE` | `CPC_PNG_DATA` | `PIXELS` and `MASK`, or `PNG_DATA` and `PNG_MASK` |
|---|---|---|
| `1`, `1_IMASK` | optional; it replaces the ZX drawing | needed if there is no `CPC_PNG_DATA` |
| `0`, `0_IMASK` | needed | not used |
| `1_MONO`, `2` | not used | needed |
| (a ZX game) | not used | needed |

- The colours must be CPC colours (components `00`, `80` or `FF`) and be in the palette of the game,
  as in [BTiles](05-BTILES.md).
- Transparent pixels of the PNG count as black, not as transparent. Paint them with the `MASKCOLOR`.
- In modes `1_IMASK` and `0_IMASK`, pen 0 (the first colour of the palette) is always transparent
  in a sprite. If your drawing uses it, you get a warning, and see the background through it.
- In modes `1` and `1_IMASK`, a sprite without `CPC_PNG_DATA` cannot have a pixel in both `PIXELS`
  and `MASK`: datagen stops, and tells you which pixel.

[The Amstrad CPC](17-CPC.md) explains the video modes and the palette, and how to keep the
`PATCH_SPRITE` in a directory that only the CPC build reads.

## REAL_PIXEL_WIDTH and REAL_PIXEL_HEIGHT: bullets on the ZX

A bullet takes a whole cell, but its drawing is often smaller. If you say its real size, the ZX
draws the bullet in fewer cells most of the time, and the game goes faster:

```
	REAL_PIXEL_WIDTH	5
	REAL_PIXEL_HEIGHT	5
```

| Directive | Needed? | What it is |
|---|---|---|
| `REAL_PIXEL_WIDTH` | no | Width of the drawing in pixels, from the left edge. Default: the whole width |
| `REAL_PIXEL_HEIGHT` | no | Height of the drawing in pixels, from the top edge. Default: the whole height |

- Draw the bullet against the top left corner of its cell, as `Bullet01` above. What is beyond the
  real size may be cut.
- They are only used for the sprite of the hero's bullets, and only with the sprite library SP1, the
  usual one on the ZX. With JSP, the one that the CPC uses, they do nothing. The library is chosen
  with `GFX_BACKEND`: see [The game configuration](04-GAME-CONFIG.md).
- They don't change what the bullet hits.

## Changing a sprite with a patch

`PATCH_SPRITE NAME=<name>` ... `END_SPRITE` changes some directives of a sprite that is already
defined. See [The GDATA files](03-GDATA-FILES.md).

## Size limits and memory

- The sprite of a bullet must have 1 row and 1 column.
- A sprite can have at most 31 columns, and it must fit in the game area, the part of the
  screen where the game happens. In practice, 2x2 and 3x2 are common sizes. The larger the sprite,
  the slower the game.

Sprites take much more memory than BTiles, because the mask is also stored, and nothing is shared
between frames. On the ZX, each frame takes 16 x (`ROWS` + 1) x `COLS` bytes:

| Size | A frame | 8 frames |
|---|---|---|
| 1x1 | 32 bytes | 256 bytes |
| 2x2 | 96 bytes | 768 bytes |
| 3x2 (rows x columns) | 128 bytes | 1024 bytes |

- On the CPC a frame takes the same in modes `1_MONO` and `2`, the double in mode `1`, and four times
  as much in mode `0`. In `1_IMASK` and `0_IMASK` it takes half of what it takes in `1` and `0`.
- A frame used twice in a sequence is stored once. For a walk of four steps, `FRAMES=0,1,2,1` needs
  only three frames.
- See [Memory](16-MEMORY.md) if your game does not fit.

## Common mistakes

In these messages, `T` stands for the name of your sprite.

| What you see | Cause | What to do |
|---|---|---|
| `Sprite 'T' has no ROWS`, `... no COLS`, `... no FRAMES` | A needed directive is missing | Add it. `FRAMES` is needed also when it is 1 |
| `Sprite 'T' has no PIXELS`, `Sprite 'T' has no MASK` | A half of the drawing is missing | Add `PIXELS` and `MASK`, or `PNG_DATA` and `PNG_MASK` |
| `Sprite 'T' should have 16 PIXELS elements`, `Sprite 'T' should have 8 MASK elements` | The number of lines is wrong: a frame is missing, or `HEIGHT` is wrong | Give `ROWS` x 8 lines for each of the `FRAMES`, or one `PNG_DATA` and one `PNG_MASK` for each |
| `Sprite 'T': PIXELS lines should be of length 32 (COLS x 16), not 30` (or `MASK`) | A line is too long or too short, or `WIDTH` is wrong | Write `COLS` x 16 characters, or `WIDTH` = `COLS` x 8 |
| `SEQUENCE: ... 'FlyRight': there is no frame 8: with FRAMES 8 they are 0..7` | A sequence names a frame that does not exist | Frames go from 0 to `FRAMES` - 1 |
| `Sprite 'T': SEQUENCE name 'Main' is reserved and should not be used` | You defined `Main` | Give it another name, or take it out if it has all the frames in order |
| `SPRITE: <file>, line 2: duplicate SPRITE name 'T'` | Two sprites with the same name | Change one of them |
| `Syntax error: ... 'DATASET home' not recognized (SPRITE section)`, `... 'ATTR INK_RED' not recognized ...` | A sprite has no `DATASET` and no `ATTR` | Take the line out |
| `Syntax error: ... 'TYPE MASK' not recognized (SPRITE section)` | There is no `TYPE` directive (some old examples have it in a comment) | Take the line out |
| `ENEMY: ... ENEMY Bee1: sequence specified with SEQUENCE_A is not defined: sprite 'Bee' has no sequence 'Fly'` | The enemy names a sequence that its sprite does not have | Check the name, also its capitals |
| `PNG_DATA: ... missing FGCOLOR argument`, `PNG_MASK: ... missing MASKCOLOR argument` | The colour is not there, or is in the wrong line | `FGCOLOR` is for `PNG_DATA`, `MASKCOLOR` for `PNG_MASK` |
| `PNG_DATA: ... could not load PNG file build/game_data/png/nope.png` | `FILE` is wrong | Write the path from the game directory, beginning with `game_data/` |
| `PNG_DATA: ... PNG file ... is 256x128, the region 16x16 at 4800,0 does not fit` | The rectangle is outside the image, or a part of it is | Correct that line |
| `PNG_DATA: ... FGCOLOR must be a colour of the ZX, RRGGBB in hexadecimal: ..., not 'D7D7D7'` (or `MASKCOLOR`) | Not a colour of the ZX | Use the nearest one of the ZX |
| `PATCH_SPRITE: ... is not the name of an existing SPRITE` | You patch a sprite that does not exist | Check the name |
| The sprite is not seen, or it is a solid box | `FGCOLOR` or `MASKCOLOR` is not the colour in the image | Look at the colour in the image editor, and use the nearest one of the ZX |
| There is a box around the sprite | The transparent pixels are not in the mask | Paint them with the colour of `MASKCOLOR` |
| The drawing looks left and the hole of the mask looks right | `HMIRROR=1` is in only one of the two lines | Write it in both |
| `PNG_DATA: ... unknown argument PNG_HMIRROR` | It is the name that BTiles use | In a sprite it is `HMIRROR` |
| The bullet is cut at its right or bottom edge | `REAL_PIXEL_WIDTH` or `REAL_PIXEL_HEIGHT` is too small, or the drawing is not in the top left corner | Correct them, or take them out |

And for the CPC:

| What you see | Cause | What to do |
|---|---|---|
| `Sprite 'Bullet01': frame 0, row 0, column 1: pixel set in both PIXELS and MASK, which CPC_MODE 1 cannot draw (...): clear it in one of them` | A pixel is in the drawing and in the mask | Take it out of `MASK`. The ZX shows the same |
| `Sprite 'Bullet01': frame 0: 32 opaque pixels in pen 0, which CPC_MODE 1_IMASK draws transparent (the first at row 0, column 4)` | A warning: solid pixels in the first colour of the palette | Use another colour, or another order in `CPC_PALETTE` |
| `CPC_PNG_DATA: ... missing MASKCOLOR argument` | It is always needed in a sprite | Add it |
| `CPC_PNG_DATA: ... MASKCOLOR must be a colour RRGGBB in hexadecimal, not 'RED'` | It is not six hexadecimal digits | Correct it |
| `... MASKCOLOR must be the same in all the CPC_PNG_DATA lines of a sprite` | Two lines have different ones | Use one colour |

The errors about the size, the palette and the colours of the art are the same as those of
[BTiles](05-BTILES.md).

## See also

- `games/default`: sprites as text (`Ghost01`, `Bullet01`) and from a PNG (`GhostPNG`, `Bullet02`, a
  knife with a frame for each direction)
- `games/tutorial`: the hero with four walks (`Marcos`), mirrored frames (`Bee`), and the page
  [The hero](../tutorial/TUT040-HERO.md) of the tutorial
- `games/minimal_jsp_cpc_mode0`, `games/minimal_jsp_cpc_mode1`: `CPC_PNG_DATA`
- [The hero](08-HERO.md), [Enemies](09-ENEMIES.md), [Colour](14-COLOUR.md)

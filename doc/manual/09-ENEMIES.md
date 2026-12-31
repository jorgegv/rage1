# Enemies

[Manual](README.md) · previous: [The hero](08-HERO.md) · next: [Items and crumbs](10-ITEMS.md)

An enemy is a sprite that moves by itself in a screen and hurts the hero when it touches him. You
put each one with an `ENEMY` line in its [screen](07-SCREENS.md). This chapter explains how to make
it move, turn, appear and die.

![The hallway of the tutorial game, with a ghost](img/zx-tutorial-hallway.png)

## In short

This is the ghost in the picture. It goes up and down, one pixel at a time:

```
	ENEMY		NAME=HallGhost	SPRITE=Ghost COLOR=INK_WHITE MOVEMENT=LINEAR XMIN=184 YMIN=24 XMAX=184 YMAX=136 INITX=184 INITY=40 DX=0 DY=1 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1
```

An `ENEMY` is one directive with many arguments. You can write it in one long line, or cut it with a
`\` at the end of each piece (see [The GDATA files](03-GDATA-FILES.md)). Its arguments can go in any
order, and are these:

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | a name for this enemy; rules use it. It can be different from the name of the sprite |
| `SPRITE` | yes | the [sprite](06-SPRITES.md) to draw. Many enemies can share one |
| `COLOR` | yes | its colour, one of the eight `INK_...`: see [Colour](#colour) |
| `ACTIVE` | no | 1 (default): it is there from the start. 0: a rule must make it appear |
| `MOVEMENT` | yes | how it moves. There is only one way now: `LINEAR` |
| `XMIN`, `YMIN`, `XMAX`, `YMAX` | yes | the box where it moves, in pixels: see [The box](#the-box) |
| `INITX`, `INITY` | yes | where it starts, in pixels. It must be inside the box |
| `DX`, `DY` | yes | the pixels it moves each time, across and down: see [Movement](#movement) |
| `SPEED_DELAY` | yes | how long between moves, in 1/50 of a second. 1 is the fastest |
| `BOUNCE` | no | 1: it turns round at obstacles. 0 (default): it goes over them |
| `ANIMATION_DELAY` | yes | how long each frame is shown, in 1/50 of a second |
| `SEQUENCE_DELAY` | no | the pause before the animation starts again, in 1/50 of a second. 1 by default |
| `INITIAL_SEQUENCE` | no | the animation it starts with. `Main` by default |
| `SEQUENCE_A`, `SEQUENCE_B` | no | the animations for each direction. `Main` by default |
| `CHANGE_SEQUENCE_HORIZ`, `CHANGE_SEQUENCE_VERT` | no | 1: change between A and B when it turns. 0 by default |

The build stops if one of the needed arguments is missing, if a name is misspelt, or if a value
cannot be right. The message gives the arguments that there are.

## The box

An enemy moves inside a box, and turns round when it gets to a side. The box is for the **top left
corner** of the sprite, not for all of it:

![The box of an enemy: the solid line is for its top left corner, the dashed line is all that it covers](img/09-enemy-box.png)

The ghost in the picture has `XMIN=8 YMIN=8 XMAX=232 YMAX=159`. The solid line is the box: its
corner never leaves it. The dashed line is all the space that it can cover, because its picture
goes 16 pixels more to the right and down.

So, to keep an enemy inside a room, take its size from the right and bottom sides:

- `XMIN` and `YMIN` are the first pixel of the room.
- `XMAX` is the last pixel of the room, plus 1, minus the width of the sprite. `YMAX` is the same
  with its height.

For a 16x16 sprite in the default game area, whose columns are 1 to 30 (pixels 8 to 247), `XMAX`
can be up to `248 - 16 = 232`, as in the ghost of the picture. With 233, at its right end it would go
1 pixel over the edge of the game area.

If the enemy doesn't move in one direction, write its position in both limits. The ghost of the
hallway has `DX=0`, and its `XMIN`, `XMAX` and `INITX` are all 184:

![The way of the ghost in the hallway](img/09-enemy-vertical.png)

## Movement

`DX` is how many pixels it moves across each time, and `DY` how many down. A positive number goes
right or down; a negative one, left or up. They go from -128 to 127, and the sign only says how it
starts: it changes at each turn.

`SPEED_DELAY` is how long it waits between moves, in 1/50 of a second:

| `DX` | `SPEED_DELAY` | Speed |
|---|---|---|
| 1 | 1 | 50 pixels a second |
| 2 | 1 | 100 pixels a second |
| 1 | 2 | 25 pixels a second |
| 4 | 4 | 50 pixels a second, but in jumps |

Use small steps and short delays for a smooth movement. 0 in `SPEED_DELAY` means 256, about 5
seconds between moves.

Here are the kinds of movement that you can make with this. To keep the lines short, the last
arguments are left out: put `ANIMATION_DELAY=10 BOUNCE=0`, for example, in all of them.

**Horizontal**: `DY=0`, and the same number in `YMIN`, `YMAX` and `INITY`.

```
	ENEMY	NAME=Guard SPRITE=Ghost COLOR=INK_RED MOVEMENT=LINEAR XMIN=80 YMIN=16 XMAX=160 YMAX=16 INITX=80 INITY=16 DX=2 DY=0 SPEED_DELAY=1
```

**Vertical**: `DX=0`, and the same number in `XMIN`, `XMAX` and `INITX`.

```
	ENEMY	NAME=Lift SPRITE=Ghost COLOR=INK_CYAN MOVEMENT=LINEAR XMIN=16 YMIN=96 XMAX=16 YMAX=152 INITX=16 INITY=96 DX=0 DY=1 SPEED_DELAY=2
```

**Diagonal**: both numbers. It bounces on the four sides of its box, like a ball. With different
numbers its way is harder to guess.

```
	ENEMY	NAME=Bat SPRITE=Ghost COLOR=INK_MAGENTA MOVEMENT=LINEAR XMIN=64 YMIN=112 XMAX=200 YMAX=152 INITX=80 INITY=120 DX=1 DY=2 SPEED_DELAY=1
```

**Still, but animated**: both 0. It is a good fire or a plant that bites, and it hurts like any
other enemy.

```
	ENEMY	NAME=Fire SPRITE=Ghost COLOR=INK_YELLOW MOVEMENT=LINEAR XMIN=216 YMIN=120 XMAX=216 YMAX=120 INITX=216 INITY=120 DX=0 DY=0 SPEED_DELAY=1
```

If a still thing doesn't need to be killed, an animated `HARMFUL` BTile does the same and costs
less: see [Screens](07-SCREENS.md).

### Obstacles: BOUNCE

An enemy always turns round at the sides of its box. `BOUNCE` says what it does at the obstacles
that it finds before that:

- `BOUNCE=0`: it goes over them, as a ghost or a bee.
- `BOUNCE=1`: it turns round, as if it were a side of the box.

With `BOUNCE=1` it looks for obstacles only at the corners of its sprite. An enemy of 2
cells or more can go over a small obstacle that is in the middle of its side.

`BOUNCE=0` needs less work from the machine. If the way of the enemy is clear, use it.

## Animation

The animation of an enemy goes on all the time, also if it doesn't move. A **sequence** is a named
list of the frames of a sprite, and each sprite has one called `Main` with all its frames, in
order. It is the one used if you don't say another, so for most enemies this is enough:

```
	... ANIMATION_DELAY=10
```

- `ANIMATION_DELAY` is how long each frame is shown. 10 is 5 frames a second.
- `SEQUENCE_DELAY` is the pause before the animation starts again. In the pause, an enemy that stands
  still keeps the last frame, and one that moves shows the first frame from its next move on. Use it
  for something that blinks now and then. 1 (the default) is no pause.
- In both, 0 means 256, about 5 seconds.
- To start with another sequence, write `INITIAL_SEQUENCE=<name>`.

### Looking where it goes

A bee that flies to the right must look to the right. Define two sequences in the
[sprite](06-SPRITES.md), one for each direction, and tell the enemy to change between them when it
turns:

```
	ENEMY		NAME=Bee1	SPRITE=Bee	COLOR=INK_YELLOW	MOVEMENT=LINEAR XMIN=24 YMIN=40 XMAX=216 YMAX=40 INITX=120 INITY=40 DX=2 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=4 BOUNCE=0 SEQUENCE_A=FlyRight SEQUENCE_B=FlyLeft INITIAL_SEQUENCE=FlyRight CHANGE_SEQUENCE_HORIZ=1
```

| Argument | What it is |
|---|---|
| `CHANGE_SEQUENCE_HORIZ=1` | change when it turns left or right |
| `CHANGE_SEQUENCE_VERT=1` | change when it turns up or down |
| `SEQUENCE_A` | the one while it goes right (`HORIZ`) or down (`VERT`) |
| `SEQUENCE_B` | the one while it goes left (`HORIZ`) or up (`VERT`) |
| `INITIAL_SEQUENCE` | the one until its first turn |

- **`INITIAL_SEQUENCE` must be the one of its first direction**: A if `DX` starts positive, B if it
  starts negative. Else it flies backwards until its first turn.
- Use only one of the two `CHANGE_...` in an enemy, never both. For one that moves in a diagonal,
  `CHANGE_SEQUENCE_HORIZ` is the natural one.

### Saving time with ENEMY_FRAME_ON_MOVE

If an enemy changes its frame between two moves, the engine has to draw it once more. With
`ENEMY_FRAME_ON_MOVE 1`, in the game configuration, the new frame waits for the next move, and a
game with many enemies goes faster: see [The game configuration](04-GAME-CONFIG.md).

## Colour

`COLOR` is `INK_BLACK`, `INK_BLUE`, `INK_RED`, `INK_MAGENTA`, `INK_GREEN`, `INK_CYAN`, `INK_YELLOW`
or `INK_WHITE`, and an enemy must have it.

- **On the ZX**, the cells (squares of 8x8 pixels) where the enemy is take this ink. The scenery in
  those cells takes it too while the enemy is there. Their background colour doesn't change, so
  choose a colour that is seen on it.
- **On the CPC** it depends on the video mode: it chooses the pen of the sprite, or does nothing.

It is the same as for the hero, whose chapter has [the details](08-HERO.md#color). Three enemies
can share one sprite and have three colours. (On the CPC, in the modes 1 and `1_IMASK`, all would
have the same: there, make a sprite for each colour.)

## Enemies that appear and disappear

An enemy with `ACTIVE=0` isn't in the screen when the game starts. A [rule](11-RULES.md) brings it:

```
	ENEMY	NAME=Ghost SPRITE=Ghost COLOR=INK_GREEN ACTIVE=0 MOVEMENT=LINEAR XMIN=176 YMIN=16 XMAX=232 YMAX=16 INITX=200 INITY=16 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=0
```

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	ENABLE_ENEMY Ghost
END_RULE
```

`DISABLE_ENEMY Ghost` takes it away.

- All enemies can be turned on and off, so here you write `ACTIVE=0` **alone**. This is different
  from the obstacles and hotzones of a [screen](07-SCREENS.md), which need `CAN_CHANGE_STATE` too.
- Don't write `ACTIVE=1`: it is the default.
- An enemy that was turned off and on again goes on from where it was.
- A rule can only name the enemies of its own screen.
- The state is kept when the hero leaves the screen and comes back.
- `ENABLE_ENEMY` doesn't bring back one that was killed.

## Killing them

If the hero [can shoot](08-HERO.md#bullet-shooting), one bullet kills one enemy. It doesn't come
back until a new game starts, not even if the hero leaves the screen or loses a life.

In [rules](11-RULES.md) you can use:

- the event `E_ENEMY_WAS_HIT`, for example to play a sound;
- `ENEMIES_ALIVE_...` and `ENEMIES_KILLED_...`, which compare the number of enemies with another;
- the flag `F_GAME_ALL_ENEMIES_KILLED`, set when none is left.

They count the enemies of **all the game**, not of the screen. One with `ACTIVE=0` isn't counted as
alive until it is enabled.

## When the hero comes in

Each time that the hero comes into a screen, or loses a life in it, its enemies go back to `INITX`,
`INITY`. Keep that place away from the doors, and from the place where the hero appears.

An enemy hurts the hero when their rectangles overlap by at least 5 pixels, both across and down.
What happens then is in [The hero](08-HERO.md).

## Limits

- Each `ENEMY` counts as one of the 255 things with a state that a [screen](07-SCREENS.md) can have.
- Long before that, the machine gets slower: all the enemies of the screen are drawn many times a
  second. Try your screen with all its enemies as soon as you can. [The game
  configuration](04-GAME-CONFIG.md) has the settings that make sprites faster, and their memory is
  explained in [Memory](16-MEMORY.md).

## Common mistakes

| You see | Why | What to do |
|---|---|---|
| `ENEMY: ... missing COLOR argument`, or another one | a needed argument is missing | add it |
| `Screen 'Garden': undefined sprite 'Wasp' for enemy 'Bee1'` | no sprite has that name | check it: upper and lower case are different |
| `ENEMY: ... ENEMY Bee1: sequence specified with SEQUENCE_A is not defined: sprite 'Bee' has no sequence 'Fly'` | the sprite doesn't have that sequence | define it in the sprite, or correct the name |
| `ENEMY: ... unknown argument SPEEDDELAY` | the name is misspelt | compare it with [the table](#in-short) |
| `ENEMY: ... MOVEMENT must be LINEAR, not 'SINE'`, `COLOR must be a number, or names ...; it is 'WHITE'` | there is only that kind of movement; the name of the colour begins with `INK_` | correct it |
| `ENEMY: ... XMIN=200 is greater than XMAX=184` | the limits of the box are the other way round | exchange them |
| `ENEMY: ... its box is out of the screen: ...`, or `XMAX=300 is too big, XMAX must be 0..255` | the box isn't on the screen; or, on the ZX, a number is larger than 255 | correct it: see [The box](#the-box) |
| `Warning: ENEMY: ... nothing of it is in the GAME_AREA, ...` | the box isn't in the game area, so the enemy will never be seen. It doesn't stop the build | if you didn't want it so, correct the box |
| The enemy goes into the right or the bottom wall | the box is for its top left corner | take the size of the sprite from `XMAX`, `YMAX`: see [The box](#the-box) |
| It goes over the walls | `BOUNCE` is 0 | write `BOUNCE=1`, or make the box smaller |
| It moves in jumps, or very slowly | `SPEED_DELAY` is large, or is 0 | use 1 or 2 |
| It flies backwards at the start | `INITIAL_SEQUENCE` isn't the one for its first direction | write the other one |
| It never changes its sequence | `CHANGE_SEQUENCE_HORIZ=1` (or `VERT`) is missing | add it |
| The hero loses lives when he comes in | the enemy starts near the door | change `INITX`, `INITY` |

## See also

- `games/tutorial`: the ghost of the hallway and the bees of the garden, with a sequence for each
  direction. It is explained in the [tutorial chapter on enemies](../tutorial/TUT080-ENEMIES.md).
- `games/default`: enemies in diagonals, which bounce on the obstacles.
- [Sprites](06-SPRITES.md), for their graphics and sequences; [Rules](11-RULES.md);
  [Colour](14-COLOUR.md).

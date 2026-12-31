# The hero

[Manual](README.md) · previous: [Screens](07-SCREENS.md) · next: [Enemies](09-ENEMIES.md)

The hero is the character that the player moves. This chapter explains the `BEGIN_HERO` block: what
he looks like, how fast he goes, how many lives he has, and how he shoots. It also says how he
meets walls and enemies, and with which keys he is moved.

![The hero of the default game, and three shots](img/08-shots.png)

## In short

A game has one hero, in a file of `game_data/heroes/`. This is the one of the tutorial game:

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
	BULLET		SPRITE=Bubble DX=3 DY=3 DELAY=0 MAX_BULLETS=2 RELOAD_DELAY=10 COLOR=INK_WHITE
END_HERO
```

| Directive | Needed? | What it is for |
|---|---|---|
| [`NAME`](#name-and-sprite) | yes | the name of the hero |
| [`SPRITE`](#name-and-sprite) | yes | his graphics |
| [`COLOR`](#color) | no | his colour |
| [`SEQUENCE_UP`, `_DOWN`, `_LEFT`, `_RIGHT`](#the-animation) | yes | how he walks in each direction |
| [`STEADY_FRAMES`](#the-animation) | no | how he stands still |
| [`ANIMATION_DELAY`](#the-animation) | yes | the speed of the animation |
| [`HSTEP`, `VSTEP`](#speed-hstep-and-vstep) | yes | how fast he moves |
| [`LIVES`](#lives) | yes | how many lives he has |
| [`DAMAGE_MODE`](#damage_mode-health-instead-of-one-touch) | no | health, and a time of immunity after a hit |
| [`BULLET`](#bullet-shooting) | no | lets him shoot |

**Where** he starts isn't here: each screen has a `HERO` line for that. See
[Where he starts](#where-he-starts).

## NAME and SPRITE

```
	NAME		Marcos
	SPRITE		Marcos
```

`SPRITE` is the name of a sprite of your game. A **sprite** is a graphic that moves over the
scenery ([chapter 6](06-SPRITES.md)). All the pictures of the hero, for the four directions, are
frames of this one sprite. The two names can be different.

The size of the sprite is the size of the hero: with one of 2x2 cells (a **cell** is 8x8 pixels) he
is a square of 16x16 pixels. The game uses that whole square to know what he touches, also the
parts that are empty in the picture.

## The animation

A **sequence** is a named list of the frames of a sprite, played one after another. The hero needs
one for each direction. They are defined in the [sprite](06-SPRITES.md), and named here:

```
	SEQUENCE_UP	WalkUp
	SEQUENCE_DOWN	WalkDown
	SEQUENCE_LEFT	WalkLeft
	SEQUENCE_RIGHT	WalkRight
	STEADY_FRAMES	LEFT=27 RIGHT=26 UP=24 DOWN=25
	ANIMATION_DELAY	3
```

- **`SEQUENCE_...`**: the sequence played while the player holds that direction. You can use the
  same one in several, if the hero looks the same in all of them.
- **`STEADY_FRAMES`**: the number of the frame shown when he stops, for the direction in which he
  was going. Frames count from 0. What you leave out is 0. When the game starts, and after losing a
  life, he shows the `DOWN` one.
- **`ANIMATION_DELAY`**: how long each frame is shown while he walks, in 1/50 of a second. 0 means
  256 (about 5 seconds), so use 1 or more.

In a diagonal he shows the left or right sequence. A hero who pushes against a wall keeps still in
his last frame.

## Speed: HSTEP and VSTEP

The pixels that the hero moves each time, across (`HSTEP`) and up or down (`VSTEP`):

```
	HSTEP		2
	VSTEP		1.5
```

- He moves at most 50 times a second, so `1` is 50 pixels a second, and `2` crosses the screen in
  about two and a half seconds. If the game has too much to do in a screen, he moves fewer times.
- It can have decimals: `1.2`, `0.5`.
- In a diagonal, the engine makes each step shorter (1 becomes about 0.7), so he isn't faster than
  in a straight line.
- Don't go over 8: he could jump over a thin wall.

## How he meets obstacles

- He can't enter a cell that is an `OBSTACLE`, and he can't leave the game area.
- **A step that would enter an obstacle isn't done at all.** With `HSTEP 2`, a hero who starts at
  an odd pixel stops one pixel before the wall. With a step of 1, 2, 4 or 8, start him at a
  multiple of the step, and he will touch it.
- Up and down are tried first, and then left and right, each one alone. So a hero who goes in a
  diagonal against a wall slides along it.
- A corridor must be at least as wide as the hero. If it is exactly as wide, the player must be at
  the exact pixel to get in, which is hard: leave one cell more.
- He walks over a `DECORATION`. A `HARMFUL` hurts him: see [Screens](07-SCREENS.md).

## Where he starts

Each screen says it, in its `HERO` line:

```
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
```

It is the pixel of his top left corner, used when the game starts in that screen and each time that
he loses a life there. The initial screen is chosen in [the game configuration](04-GAME-CONFIG.md).
To go from one screen to another, see ["Joining two screens"](07-SCREENS.md#joining-two-screens).

## COLOR

```
	COLOR		INK_WHITE
```

One of `INK_BLACK`, `INK_BLUE`, `INK_RED`, `INK_MAGENTA`, `INK_GREEN`, `INK_CYAN`, `INK_YELLOW` or
`INK_WHITE`.

**On the ZX**, each cell of the screen has only two colours, called *ink* (the drawing) and *paper*
(the background). This is the cell's **attribute**. A sprite is drawn in the ink of the cells where
it is:

- With `COLOR`, the cells where the hero is take this ink while he is there. Their paper and their
  brightness don't change. The scenery in those cells takes the ink too.
- Without `COLOR`, the hero is drawn in the ink of each cell he goes over: he changes colour as he
  walks. In a cell with the same ink and paper **he can't be seen**.

**On the CPC** there are no attributes: each pixel has a number, its *pen*, and each pen has a
colour. What `COLOR` does depends on the `CPC_MODE` of the game:

| `CPC_MODE` | What `COLOR` does |
|---|---|
| `1`, `1_IMASK` | chooses the pen of the sprite, when the game is built. If several things share the sprite with different colours, it has the colour that most of them ask for |
| `1_MONO` with `CPC_PALETTE` | chooses one of the pens 1 to 3 for this sprite |
| `1_MONO` without it, `2` | nothing: all is drawn in one pen |
| `0`, `0_IMASK` | nothing in a sprite drawn for the CPC, which has its own colours |

More about this in [Colour](14-COLOUR.md) and [The Amstrad CPC](17-CPC.md). Enemies and bullets
have a `COLOR` that works the same.

## LIVES

```
	LIVES		NUM_LIVES=3 BTILE=Life MAX_LIVES=9
```

| Argument | Needed? | What it is |
|---|---|---|
| `NUM_LIVES` | yes | lives at the start of the game: 1 or more, and not above `MAX_LIVES` |
| `BTILE` | yes | the [BTile](05-BTILES.md) that shows one life. It is drawn once for each life left, in the `LIVES_AREA` |
| `MAX_LIVES` | no | the most that he can have, 1 to 255 (255 by default). The rule action `INC_LIVES` stops there |

- The lives are only seen if the game has a `LIVES_AREA` in its [configuration](04-GAME-CONFIG.md).
  Make it wide enough for the most lives that the hero can have.
- Write `BTILE` even if you have no `LIVES_AREA`: without it, the build fails.

### What happens when he loses a life

With no `DAMAGE_MODE`, one touch of an enemy or of a `HARMFUL` is one life. Then:

- the hero goes back to the start position of **this** screen;
- the enemies go back to the start of their ways, and the bullets are removed;
- all the rest stays as it was: the inventory, the doors that were opened, the enemies that were
  killed;
- a [rule](11-RULES.md) can react to the event `E_HERO_DIED`, for example with a sound.

With no lives left, the game is over, and the engine calls your
[GAME_OVER function](12-GAME-FUNCTIONS.md).

An enemy touches the hero when their two rectangles overlap by at least 5 pixels, both across and
down. So a brush at a corner is forgiven.

## DAMAGE_MODE: health instead of one touch

With `DAMAGE_MODE` each life has some health, and each hit takes a part of it. The life is lost
when no health is left.

```
	DAMAGE_MODE	HEALTH_MAX=10 ENEMY_DAMAGE=2 IMMUNITY_PERIOD=100 HEALTH_DISPLAY_FUNCTION=my_hero_display_health
```

| Argument | Needed? | What it is |
|---|---|---|
| `HEALTH_MAX` | no | the health of each life. 1 to 255, 1 by default |
| `ENEMY_DAMAGE` | no | what each hit takes, from an enemy or from a `HARMFUL`. 0 to 255, 1 by default |
| `IMMUNITY_PERIOD` | no | after a hit, how long nothing hurts him, in 1/50 of a second. 0 to 255, 0 by default |
| `HEALTH_DISPLAY_FUNCTION` | no | a C function of yours that shows the health |

- In this example five hits are a life, and after each hit he is safe for 2 seconds.
- **Give an `IMMUNITY_PERIOD`.** With 0, an enemy that goes across the hero hits him many times in a
  moment, and the health is gone before the player can move away.
- When a life is lost the health is full again. The time of immunity doesn't start then.
- A hit that doesn't take the life gives the event `E_HERO_WAS_HIT`, and one that does,
  `E_HERO_DIED`. Use them in [rules](11-RULES.md), for sounds and effects.

### Showing the health

The engine doesn't draw the health. Write a function in a `.c` file of `game_src/`, with no
arguments:

```c
#include "features.h"
#include "rage1/debug.h"
#include "rage1/game_state.h"

void my_hero_display_health( void ) {
    debug_out( "\nH:" );
    debug_out( i8toa( game_state.hero.health.health_amount ) );
}
```

The engine calls it when a game starts, after each hit, and after a life is lost. This one writes a
number in the `DEBUG_AREA`, which the game must have in its configuration. Yours can draw a bar,
hearts, or what you like: see [Your own code](12-GAME-FUNCTIONS.md).

![A game with health: the number at the top](img/zx-damage-mode.png)

## BULLET: shooting

With a `BULLET` line, the hero shoots when the player presses fire. Without it, fire does nothing.

```
	BULLET		SPRITE=Bullet01 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3 COLOR=INK_YELLOW
```

| Argument | Needed? | What it is |
|---|---|---|
| `SPRITE` | yes | the sprite of the bullet. It must be of **1x1 cells** |
| `DX`, `DY` | yes | the pixels that it moves each time, across and up or down. 1 to 127 |
| `DELAY` | yes | the wait between moves, in 1/50 of a second. 0: it moves every 1/50; 1: every 2/50... |
| `MAX_BULLETS` | yes | how many can be flying at the same time |
| `RELOAD_DELAY` | yes | the least time between two shots, in 1/50 of a second |
| `SPRITE_FRAME_UP`, `SPRITE_FRAME_DOWN`, `SPRITE_FRAME_LEFT`, `SPRITE_FRAME_RIGHT` | no | the frame of the sprite to use in each direction. 0 by default |
| `AUTOFIRE` | no | 1: he shoots again and again while fire is held. 0 (default): the player must release fire and press it again |
| `COLOR` | no | the colour of the bullets, [as for the hero](#color) |
| `WEAPON_ITEM` | no | the item that is the weapon: see [below](#a-weapon-that-must-be-found) |
| `INITIALLY_ENABLED` | no | 0, together with `WEAPON_ITEM`. For a hero who can shoot from the start, leave it out |

- For a round bullet, one frame is enough: leave the `SPRITE_FRAME_...` out. For an arrow, draw
  four frames and say which is which: `SPRITE_FRAME_UP=0 SPRITE_FRAME_DOWN=1 SPRITE_FRAME_LEFT=2
  SPRITE_FRAME_RIGHT=3`.
- Each bullet is one more sprite, and takes memory: keep `MAX_BULLETS` low.
- A bullet disappears when it gets to an obstacle, when it leaves the game area and when it kills
  an enemy. All of them disappear when the hero goes to another screen. They fly over `DECORATION`
  and `HARMFUL`.
- One bullet kills one enemy: see [Enemies](09-ENEMIES.md).
- The event `E_BULLET_WAS_SHOT` lets a [rule](11-RULES.md) play a sound.

### Where the shots go

A bullet goes up, down, left or right, never in a diagonal. It goes where the hero looks: the
direction that the player held last, even if a wall didn't let him move. When the game starts, and
after losing a life, he looks down.

If the player holds two directions at once, the shot goes **left or right**: up and left shoots
left, down and right shoots right. This is so even when a wall lets the hero move only up or down.
It is then a shot to the side like any other: it starts beside the hero, at the middle of his
height, moves by `DX`, and uses the frame for left or right.

### A weapon that must be found

The hero can start with no weapon and find it as an [item](10-ITEMS.md). Name the item in the
`BULLET` line, with `INITIALLY_ENABLED=0`:

```
	BULLET		SPRITE=Bullet02 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3 INITIALLY_ENABLED=0 WEAPON_ITEM=Knife
```

And put it in some screen:

```
	ITEM		NAME=Knife	BTILE=Knife ROW=8 COL=6
```

When he picks up the knife, he can shoot.

- Rules can give and take the weapon at any time, with `HERO_ENABLE_WEAPON` and
  `HERO_DISABLE_WEAPON` (see [Rules](11-RULES.md)).
- Only picking up the item gives the weapon. The rule action `ADD_TO_INVENTORY` puts the item in
  the inventory but doesn't let him shoot, and `REMOVE_FROM_INVENTORY` takes it out but he still
  can. Add `HERO_ENABLE_WEAPON` or `HERO_DISABLE_WEAPON` to the same rule.
- **Don't write `INITIALLY_ENABLED=1` without a `WEAPON_ITEM`.** Leave it out: that is how he
  shoots from the start. With it, a game that has items doesn't build.

## The controls

With nothing on your part, the game is played with these keys:

| Key | What it does |
|---|---|
| Q, A | up, down |
| O, P | left, right |
| SPACE | fire |
| Y | stops the game; Y again goes on |

A joystick, or other keys, are chosen in the [menu of your game](12-GAME-FUNCTIONS.md), which is a
C function of yours. In it, set the type of control:

```c
    game_state.controller.type = CTRL_TYPE_KEMPSTON;
```

| Type | Machine | What it is |
|---|---|---|
| `CTRL_TYPE_KEYBOARD` | both | the keyboard (the one used if you say nothing) |
| `CTRL_TYPE_KEMPSTON` | ZX only | a Kempston joystick |
| `CTRL_TYPE_SINCLAIR1` | ZX only | a joystick in the first Sinclair port |
| `CTRL_TYPE_JOY1`, `CTRL_TYPE_JOY2` | CPC only | the first and the second joystick |

A type of the other machine doesn't compile. In a game for both, put the types in a small `.h` file,
and give another one with the same name in the overlay of the CPC, as `games/default` does with
`game_src/menu_controllers.h`.

To let the player choose a key, wait for it and keep its code:

```c
    game_state.controller.keys.up = input_capture_scancode();
    input_wait_nokey();
```

The keys are `up`, `down`, `left`, `right` and `fire`. On the ZX, `input_capture_scancode()` needs
`#include "rage1/input_capture_scancode.h"` in **one** `.c` file of your `game_src/`, and only in
one. `games/default` has all of this: the menu in `game_src/game_functions.c`, and that line in
`game_src/kbd.c`.

## Limits

- One hero for each game.
- His bullets are of 1x1 cells.
- 255 lives, and 255 points of health for each one.

## Common mistakes

| You see | Why | What to do |
|---|---|---|
| `Hero has no HSTEP` (or another directive) | one that is needed is missing | add it: see the table [at the start](#in-short) |
| `Hero 'Marcos': SEQUENCE_UP: undefined sequence 'WalkUpp' for sprite 'Marcos'` | the sprite has no sequence with that name | check the name, in the `.gdata` file of the sprite |
| `HERO: ... COLOR must be one of INK_BLACK, ... , not 'WHITE'` | the colour isn't one of the eight constants | write `INK_WHITE` |
| `HERO: LIVES NUM_LIVES must be a number not above MAX_LIVES (3), not '5'` | more lives at the start than allowed | change one of them |
| `HERO: When BULLET is INITIALLY_ENABLED=0, a WEAPON_ITEM is needed` | a weapon that could never be found | add `WEAPON_ITEM`, or take out `INITIALLY_ENABLED` |
| `Hero 'Marcos': BULLET: undefined WEAPON_ITEM 'Gun'` | no `ITEM` has that name | put an `ITEM NAME=Gun` in a screen |
| `Undefined identifier 'WEAPON_ITEM_NUM'` when compiling | `INITIALLY_ENABLED=1` without a `WEAPON_ITEM` | take out `INITIALLY_ENABLED` |
| The hero can't be seen in some places | he has no `COLOR`, and those cells have the same ink and paper | add `COLOR` |
| He loses all his health at once | `IMMUNITY_PERIOD` is missing | give it, for example, 50 (one second) |
| He can't get into a corridor | it is as wide as he is | make it one cell wider |
| He stops one pixel before the walls | his start position isn't a multiple of the step | change `STARTUP_XPOS`, `STARTUP_YPOS`, or the `DEST_HERO_...` of the warp |
| He dies as soon as he comes back to life | an enemy starts, or passes, at the start position of that screen | move one of them |

## See also

- `games/default`: a hero with four sequences and shots, a menu with joysticks and keys to choose.
- `games/damage_mode`: health, immunity, and a function that shows it.
- `games/get_weapon`: a knife that must be found before he can throw it.
- `games/tutorial`: the hero of the example above, and the
  [tutorial chapter on the hero](../tutorial/TUT040-HERO.md).
- [Sprites](06-SPRITES.md), [Enemies](09-ENEMIES.md), [Items and crumbs](10-ITEMS.md),
  [Rules](11-RULES.md).

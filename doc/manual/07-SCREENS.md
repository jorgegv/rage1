# Screens

[Manual](README.md) · previous: [Sprites](06-SPRITES.md) · next: [The hero](08-HERO.md)

A screen is one place of your game: a room, a cave, a piece of a garden. The hero is always in one
screen, and the map of the game is the set of all its screens. This chapter explains the
`BEGIN_SCREEN` block, which says what there is in a screen and where.

![The bedroom of the tutorial game](img/zx-tutorial-bedroom.png)

## In short

Write each screen in a `.gdata` file of its own, in `game_data/map/`. This one is a short version
of the bedroom in the picture:

```
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88

	OBSTACLE	NAME=Bed	BTILE=Bed	ROW=4 COL=4
	OBSTACLE	NAME=Table	BTILE=Table	ROW=15 COL=8

	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32

	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
END_SCREEN
```

A **BTile** is a picture made of cells, for the scenery ([chapter 5](05-BTILES.md)). A **cell** is a
square of 8x8 pixels: the screen of the ZX has 24 rows and 32 columns of them.

What you can write in the block:

| Directive | How many | What it is for |
|---|---|---|
| [`NAME`](#name) | one, needed | the name of the screen |
| [`DATASET`](#dataset) | one | the group of data that the screen belongs to (128K machines) |
| [`TITLE`](#title) | one | a text to show while the hero is in the screen |
| [`HERO`](#hero) | one, needed | where the hero starts |
| [`OBSTACLE`](#obstacle-decoration-and-harmful) | any | scenery that stops the hero |
| [`DECORATION`](#obstacle-decoration-and-harmful) | any | scenery that he walks over |
| [`HARMFUL`](#obstacle-decoration-and-harmful) | any | scenery that hurts him |
| [`BACKGROUND`](#background) | one | a rectangle filled with one BTile, at random if you want |
| [`DEFINE`, `SCREEN_DATA`](#define-and-screen_data-the-screen-as-a-text-map) | any | the scenery drawn as a map made of text |
| [`HOTZONE`](#hotzone) | any | an invisible zone that your rules can check |
| `ENEMY` | any | an enemy: see [Enemies](09-ENEMIES.md) |
| `ITEM`, `CRUMB` | any | things to pick up: see [Items and crumbs](10-ITEMS.md) |

A screen needs a `NAME`, a `HERO` line and at least one BTile (an `OBSTACLE`, `DECORATION` or
`HARMFUL`, or a text map). The order of the lines matters only where things overlap: see
[What is drawn over what](#what-is-drawn-over-what).

You don't have to write screens by hand. [MAPGEN](15-MAPGEN.md) makes the `.gdata` files of all of
them from a picture of the map. Read this chapter anyway: you still need it to add the things that
are not in the picture.

## Rows, columns and pixels

- `ROW` and `COL` count **cells**, from 0, starting at the top left corner of the screen.
- `X`, `Y`, `XMIN`, `STARTUP_XPOS`... count **pixels**, from 0, starting at the same corner.
- The pixel of a cell is `8 x COL`, `8 x ROW`: the cell at `ROW=9 COL=30` starts at `X=240 Y=72`.

![A screen with its cells numbered](img/screen-grid.png)

They count from the corner of the screen, not from the corner of the game area. The **game area**
is the part of the screen where the game happens, and you choose it in
[the game configuration](04-GAME-CONFIG.md). The part of a BTile that falls out of the game area
isn't drawn. If nothing of a thing is in it, the build gives a warning and goes on: a rule can use an
item that is there, for example. But the build stops if the hero starts out of it, or if a
`BACKGROUND` goes out of it.

On the CPC, where the screen may be placed inside a bigger one, they count from the corner of the
game's own screen: see [The Amstrad CPC](17-CPC.md).

## NAME

The name of the screen. Rules, warps and the game configuration use it: `INITIAL=Bedroom` in the
`SCREEN` line of `GAME_CONFIG` makes this the first one.

```
	NAME		Bedroom
```

Use letters, digits and `_`. Two screens can't have the same name, and `__EVENTS__` can't be used,
because it has a special meaning in [rules](11-RULES.md).

## DATASET

On machines with 128K of memory, screens are kept in groups called **datasets**, and only one group
is in reach at a time. `DATASET` says which group this screen goes to.

```
	DATASET		0
```

| Value | What it is |
|---|---|
| a number, from 0 | the dataset of the screen |
| `home` (default) | the memory that is always there; only for 48K and 64K machines |

- With `PLATFORM zx128` or `cpc6128`, **every** screen needs a number. The build tells you if one is
  missing.
- With `zx48` or `cpc464` the line has no effect, and you can leave it out.
- `home` is written in lower case. `HOME`, or any other word, is an error on all machines.

How to share the screens among datasets is explained in [Memory](16-MEMORY.md).

## TITLE

A text for the screen, between double quotes. It is shown in the title area while the hero is
there.

```
	TITLE		"THE HALLWAY"
```

- The game needs a `TITLE_AREA` in its [configuration](04-GAME-CONFIG.md).
- A title longer than the area is cut.
- A screen with no `TITLE` leaves the area blank.
- Don't write `//` in the text: it starts a comment, even between quotes.
- On the CPC, if the game doesn't carry the whole font, its own font needs the characters of the
  titles: see [The Amstrad CPC](17-CPC.md).

## HERO

Where the hero starts in this screen: the pixel of his top left corner.

```
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
```

| Argument | Needed? | What it is |
|---|---|---|
| `STARTUP_XPOS` | yes | pixels from the left of the screen |
| `STARTUP_YPOS` | yes | pixels from the top |

It is used in two cases:

- when the game starts, if this is the initial screen;
- **when the hero loses a life in this screen**: he comes back to life here.

So give every screen a good place, free of obstacles and away from the enemies, even if the game
never starts there. When the hero comes in from another screen, his place comes from the
[warp](#joining-two-screens), not from this line.

What the hero looks like and how he moves is in [The hero](08-HERO.md).

## OBSTACLE, DECORATION and HARMFUL

These three put a BTile in the screen, and are written the same way. They differ in what happens
when the hero gets there:

| Directive | The hero... | Use it for |
|---|---|---|
| `OBSTACLE` | can't go through it | walls, trees, furniture |
| `DECORATION` | walks over it | grass, carpets, stairs, open doors |
| `HARMFUL` | walks over it and is hurt | fire, spikes, water |

```
	OBSTACLE	NAME=Tree1	BTILE=Tree01	ROW=8 COL=4
	DECORATION	NAME=Stairs	BTILE=Stairs	ROW=16 COL=10
	HARMFUL		NAME=Lava	BTILE=RedIce01	ROW=12 COL=20
```

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | a name for this one; rules use it |
| `BTILE` | yes | the BTile to draw |
| `ROW`, `COL` | yes | the cell of its top left corner |
| `ACTIVE`, `CAN_CHANGE_STATE` | no | for things that appear and disappear: see [below](#things-that-appear-and-disappear-active-and-can_change_state) |
| `SEQUENCE`, `ANIMATION_DELAY`, `SEQUENCE_DELAY` | no | to animate it: see [Animated scenery](#animated-scenery) |

- **The whole rectangle of the BTile counts.** The hero is stopped (or hurt) by all its cells, also
  by those that look empty in the picture. For a tree with a thin trunk, use one BTile for the top
  and another for the trunk.
- Give different names to the things of a screen. If two of the same kind have the same
  name, and a rule uses it, the build stops.

### How much HARMFUL hurts

The hero is hurt as soon as he touches a cell of it, even by one pixel.

- In a game with no `DAMAGE_MODE`, he loses a life.
- With `DAMAGE_MODE`, he loses the same health as when he meets an enemy (`ENEMY_DAMAGE`). While he
  is immune he loses nothing. With no `IMMUNITY_PERIOD` he is hurt again and again while he stays
  there.

`DAMAGE_MODE` is explained in [The hero](08-HERO.md).

### Animated scenery

An `OBSTACLE`, a `DECORATION` or a `HARMFUL` can be animated: a fire, a clock, running water. Its
BTile needs several frames and at least one **sequence**, a named list of frames (see
[BTiles](05-BTILES.md)). Then add three arguments:

```
	OBSTACLE	NAME=Fire	BTILE=AnimatedFire ROW=18 COL=2 SEQUENCE=FireSeq ANIMATION_DELAY=5 SEQUENCE_DELAY=2
```

| Argument | What it is |
|---|---|
| `SEQUENCE` | the sequence to play, one of those of the BTile |
| `ANIMATION_DELAY` | how long each frame is shown, in 1/50 of a second |
| `SEQUENCE_DELAY` | the pause between the end of the sequence and its next start, in 1/50 of a second; the last frame stays in the screen |

- Write the three or none.
- The smallest delay is 1. A delay of 0 means 256, about 5 seconds.
- A BTile has no sequence of its own as a sprite has (`Main`): you must define it.
- The scenery of a [text map](#define-and-screen_data-the-screen-as-a-text-map) can't be animated.
  Write a line of its own for each animated thing.

### Things that appear and disappear: ACTIVE and CAN_CHANGE_STATE

Most of the scenery never changes, and you write nothing. For a door that opens, a wall that falls
or a toy that appears in its place, add two arguments:

```
	OBSTACLE	NAME=DoorClosed	BTILE=Rock01	ROW=8 COL=20 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=Ice01	ROW=8 COL=20 ACTIVE=0 CAN_CHANGE_STATE=1
```

| Argument | What it is |
|---|---|
| `CAN_CHANGE_STATE` | 1: rules can turn it on and off during the game. 0: they can't |
| `ACTIVE` | 1: it is there when the game starts. 0: it isn't |

**Write both or none.** With none of them, the thing is always there: that is the default, so there
is no need to write it. The combinations are:

| `ACTIVE` | `CAN_CHANGE_STATE` | Result |
|---|---|---|
| (none) | (none) | always there. The normal case |
| 1 | 1 | there at the start; rules can remove it |
| 0 | 1 | not there at the start; rules can make it appear |
| 1 | 0 | accepted, but the same as writing none |
| 0 | 0 | error: it would never be there |
| only one of the two | | error |

The [rule](11-RULES.md) actions are `ENABLE_BTILE` and `DISABLE_BTILE` for the three kinds of
scenery, and `ENABLE_HOTZONE` and `DISABLE_HOTZONE` for a [hotzone](#hotzone), which takes the same
two arguments. They do nothing to a thing that has no state.

What you should know about them:

- `ENABLE_BTILE` draws the BTile, and makes its cells an obstacle, a decoration or a harmful thing
  again.
- `DISABLE_BTILE` empties **all the cells** of the BTile: they take the background colour, and the
  hero can walk over them. If there was something else under it, you will not see it until the
  screen is drawn again (when the hero leaves and comes back).
- So if two BTiles share cells, write `DISABLE_BTILE` of the one that goes **before**
  `ENABLE_BTILE` of the one that comes.
- Don't make an obstacle appear on top of the hero: he may be trapped in it.
- The state is kept when the hero leaves the screen, and when he loses a life. It goes back to the
  start with a new game.
- A rule can only name things of its own screen. To open a door that is in another screen, set a
  flag of that screen: see [Rules](11-RULES.md).

## HOTZONE

A hotzone is an invisible rectangle. It does nothing by itself: a rule asks "is the hero over it?"
with `HERO_OVER_HOTZONE`, and says what happens then. Doors, stairs, places to leave a thing,
traps: they are all hotzones.

![Four hotzones over the bedroom of the tutorial game](img/07-hotzone.png)

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
	HOTZONE		NAME=Carpet	ROW=12 COL=10 WIDTH=4 HEIGHT=2
```

You can give the rectangle in pixels or in cells:

| In cells | In pixels | What it is |
|---|---|---|
| `ROW` | `Y` | its top side |
| `COL` | `X` | its left side |
| `WIDTH` | `PIX_WIDTH` | how wide it is |
| `HEIGHT` | `PIX_HEIGHT` | how high it is |

| Other arguments | Needed? | What it is |
|---|---|---|
| `NAME` | yes | the name for the rules |
| `ACTIVE`, `CAN_CHANGE_STATE` | no | for a hotzone that rules turn on and off: [as in an obstacle](#things-that-appear-and-disappear-active-and-can_change_state) |

- Don't write the same thing in both ways: it is an error.
- The hero is over the hotzone when it goes at least 5 pixels into his rectangle, both across and
  down: a touch at the edge does not count. Make it at least 8 pixels wide and high. A thinner one
  works only when he is well over it.
- The hero can't walk into an obstacle, so a hotzone completely inside a wall is never reached. Let
  it come out of the wall by 8 pixels.
- To show the player where it is, put a `DECORATION` in the same place:

```
	DECORATION	NAME=Stairs	BTILE=Stairs	ROW=16 COL=10
	HOTZONE		NAME=Stairs	X=88 Y=136 PIX_WIDTH=8 PIX_HEIGHT=16
```

A decoration and a hotzone can have the same name, as here: the actions for each are different.

## BACKGROUND

Fills a rectangle with one BTile, repeated. With a probability, it scatters the BTile at random:
grass, stars, stones, dust.

```
	BACKGROUND	BTILE=Floor	ROW=1 COL=1 WIDTH=30 HEIGHT=20 PROBABILITY=20
```

| Argument | Needed? | What it is |
|---|---|---|
| `BTILE` | yes | the BTile to repeat |
| `ROW`, `COL` | yes | the cell of the top left corner of the rectangle |
| `WIDTH`, `HEIGHT` | yes | its size, in cells |
| `PROBABILITY` | no | 0 to 255: how often each copy is drawn. 255 (the default) is always, 128 is about half of them, 20 about one in 12, and 0 is never |

- One for each screen. If you write two, only the last one counts.
- Keep the rectangle inside the game area. If it goes out, the build stops.
- The hero walks over it, as over a decoration.
- The random places are chosen again each time that the screen is drawn, so the grass is not the
  same when the hero comes back.
- A BTile that doesn't fit whole at the edge of the rectangle is cut there.

## DEFINE and SCREEN_DATA: the screen as a text map

For walls and other things with many pieces, a line for each one is too long. You can draw the
screen with text instead. Each cell of the game area is **two characters**, called a *digraph*:

```
	DEFINE		NAME=Ice	DIGRAPH=II	BTILE=Ice01	TYPE=OBSTACLE
	DEFINE		NAME=RedIce	DIGRAPH=KK	BTILE=RedIce01	TYPE=HARMFUL

	SCREEN_DATA	"                                                            "
	SCREEN_DATA	"            IIIIIIII                  KKKK                  "
	SCREEN_DATA	"            IIIIIIII                  KKKK                  "
	(and so on, one line for each row of the game area)
```

`DEFINE` says what a digraph means:

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | a name for you. Rules cannot use it: the BTiles of the map are always there |
| `DIGRAPH` | yes | the two characters. Not two spaces, which mean "nothing here" |
| `BTILE` | yes | the BTile to draw |
| `TYPE` | yes | `OBSTACLE`, `DECORATION` or `HARMFUL` |

Rules for the map:

- There must be as many `SCREEN_DATA` lines as rows in the game area, and each one must have two
  characters for each column. For a game area of 30x21 cells: 21 lines of 60 characters.
- **Fill all the cells of the BTile.** `Ice01` has 2x2 cells, so one piece of ice is `IIII` in a
  row and `IIII` in the next. The map above has two pieces of ice, side by side, and one of red
  ice.
- Two spaces are an empty cell.
- Don't use `//` in the map: it starts a comment.
- Only scenery can go in the map. Items, crumbs, enemies and hotzones have their own lines.
- What is in the map can't be animated and has no state: use a line of its own for a door or a fire.

This is the bridge of ice of the default game, made in this way. Its file is
`games/default/game_data/map/Screen03.gdata`:

![A screen made with a text map](img/zx-default-bridge.png)

You can use the map and the lines (`OBSTACLE`, `DECORATION`, `HARMFUL`) in the same screen.

## ENEMY, ITEM and CRUMB

They are lines of the screen too, each with a chapter:

```
	ENEMY		NAME=Bat	SPRITE=Bat COLOR=INK_CYAN MOVEMENT=LINEAR XMIN=...
	ITEM		NAME=Key	BTILE=MagicKey	ROW=8 COL=8
	CRUMB		NAME=Coin1	TYPE=Coin	ROW=8 COL=10
```

- `ENEMY` puts a sprite that moves and hurts: [Enemies](09-ENEMIES.md).
- `ITEM` puts a thing that goes to the inventory, and `CRUMB` a thing that is counted:
  [Items and crumbs](10-ITEMS.md).

## Changing a screen from another file: PATCH_SCREEN

`PATCH_SCREEN NAME=<screen>`, in a file of `game_data/patches/map/`, adds lines to a screen that is
written elsewhere, for example one made by MAPGEN: see [The GDATA files](03-GDATA-FILES.md).

## What is drawn over what

When things share cells, the later one is seen, and it decides whether the cell is an obstacle:

1. `BACKGROUND`
2. the `OBSTACLE`, `DECORATION` and `HARMFUL` lines, in the order of the file
3. the BTiles of the text map
4. the same things added by a `PATCH_SCREEN`
5. items, and then crumbs
6. the hero, enemies and bullets, which move over all of it

Note that the text map goes **over** the lines. If a door has a wall of the map in its cells, you
see the wall: leave those cells empty in the map.

## Joining two screens

There is no map in RAGE1 that says "this screen is to the right of that one". You join them with a
hotzone in the way out, and a rule that takes the hero to the other screen. Do the same in the other
screen for the way back.

In the bedroom, whose door is in the right wall:

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

In the hallway, whose door is in the left wall:

```
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

And two rules, in `game_data/flow/`:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorWest
	DO	WARP_TO_SCREEN DEST_SCREEN=Bedroom DEST_HERO_X=208
END_RULE
```

- `DEST_HERO_X` and `DEST_HERO_Y` are the pixel where the hero appears. Leave one out and he keeps
  the one he had: here, he goes through the door at the same height.
- **Put him clear of the hotzone that goes back**, or he returns at once, again and again. The hero
  is 16 pixels wide here: at `X=24` he doesn't touch `DoorWest`, which ends at pixel 15.

If you draw the map as a picture, [MAPGEN](15-MAPGEN.md) can find the doors and write these
hotzones and rules for you. The rest about rules is in [Rules](11-RULES.md).

## A door that opens

A closed door is an obstacle; an open one is a decoration. Put the two in the same cells, with only
the closed one active, and a hotzone in front of them, because the hero can't get to the door
itself:

```
	OBSTACLE	NAME=DoorClosed	BTILE=Rock01	ROW=8 COL=20 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=Ice01	ROW=8 COL=20 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=DoorFront	ROW=8 COL=18 WIDTH=2 HEIGHT=2
```

This rule changes one for the other when the hero gets there with the key:

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorFront
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	DISABLE_BTILE DoorClosed
	DO	ENABLE_BTILE DoorOpen
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY
END_RULE
```

If you don't need a picture of the open door, leave `DoorOpen` out: `DISABLE_BTILE` leaves an empty
gap. The key is an [item](10-ITEMS.md).

If MAPGEN makes your screens, draw the map without the door, and add these lines with a
[`PATCH_SCREEN`](03-GDATA-FILES.md).

## Limits

| What | Limit |
|---|---|
| Screens in a game | 255 |
| Things with a state in a screen | 255 in all: one for the screen, one for each `ENEMY` and each `CRUMB`, and one for each `OBSTACLE`, `DECORATION`, `HARMFUL` and `HOTZONE` with `CAN_CHANGE_STATE=1` |
| BTiles that are animated, or named by an `ENABLE_BTILE` or `DISABLE_BTILE` | they must be among the first 256 BTiles of the screen |
| `BACKGROUND` in a screen | 1 |

For the 256 BTiles, the order is: the `OBSTACLE`, `DECORATION` and `HARMFUL` lines as they are in
the file, then the BTiles of the text map, then those of a `PATCH_SCREEN`. The things of a
`PATCH_SCREEN` count for the 255 states too. The build stops with an error if a screen breaks one
of these two limits.

In practice memory ends before that: see [Memory](16-MEMORY.md).

## Common mistakes

In the messages, `Bedroom` is the screen and `Bed` the thing with the problem. File names start with
`build/`, because the build works on a copy: change the file in your `game_data`.

| You see | Why | What to do |
|---|---|---|
| `Screen 'Garden' has no Hero` | there is no `HERO` line | add one: every screen needs it |
| `SCREEN: Screen 'Hallway' has no Btiles` | the screen is empty | put at least one BTile in it |
| `OBSTACLE: ... missing BTILE argument` | `BTILE=` is missing | add it |
| `Screen 'Bedroom': undefined btile 'Bad'` | no BTile has that name | check the name: `Bed` and `bed` are different |
| `Screen 'Bedroom': undefined BACKGROUND btile 'Bad'` | the same, in `BACKGROUND` | the same |
| `'Bed' has ACTIVE but not CAN_CHANGE_STATE: write both or none` | only one of the two | delete it, or add the other if rules must change the thing |
| `'Bed' has ACTIVE=0 and CAN_CHANGE_STATE=0: it would never be active, ACTIVE=0 needs CAN_CHANGE_STATE=1` | the thing could never be seen | write `CAN_CHANGE_STATE=1` |
| `screen 'Bedroom' has no numeric DATASET ('home'): on zx128 and cpc6128 every SCREEN needs DATASET <n>` | a `zx128` or `cpc6128` game, and a screen with no `DATASET` | add `DATASET 0` |
| `Game Config: using SCREEN_TITLES feature, but no TITLE_AREA defined` | a screen has a `TITLE`, and there is nowhere to show it | add a `TITLE_AREA` to the configuration |
| `Syntax error: ... 'TITLE "THE CAVE' not recognized (SCREEN section)` | the title has no quotes, or has `//` in it | close the quotes; take out the `//` |
| `Screen 'Bedroom': there must be exactly 20 SCREEN_DATA lines` | the text map has too many or too few | one line for each row of the game area |
| `Screen 'Bedroom': SCREEN_DATA lines must be exactly 60 characters long` | a line is too long or too short | two characters for each column. Use an editor with a fixed width font, and spaces, not tabs, in the map |
| `Screen 'Bedroom': digraph 'XX' is undefined` | the map has two characters with no `DEFINE` | add it; or a line has moved by one character |
| `HOTZONE: ... exactly one of ROW or Y must be given` | the place or the size is in cells and in pixels, or is missing | leave one |
| `OBSTACLE: ... 'Bed': COL=32 is out of the screen, COL must be 0..31` | a position that isn't on the screen of the machine | correct it: rows and columns count from 0 |
| `HOTZONE: ... 'Door' is out of the screen: it starts at pixel X=80 Y=200, ...`, or `is too big: it ends at pixel ...` | it starts out of the screen, or on the ZX it ends after pixel 255 | correct its place or its size |
| `Warning: OBSTACLE: ... 'Bed': nothing of it is in the GAME_AREA, rows 1..20 and columns 1..30` | it will never be seen. It doesn't stop the build | if you didn't want it so, move it, or make the [`GAME_AREA`](04-GAME-CONFIG.md) larger |
| `HERO: ... STARTUP_XPOS=0 puts the hero out of the GAME_AREA, columns 1..30` | he can't be there | move him |
| `BACKGROUND: ... go out of the GAME_AREA, ...` | the rectangle is too large, or starts too far | make it smaller |
| `Screen 'Hallway': mismatching btiles at row=2, col=2`, `Screen 'Bedroom': overlapping btiles at row=0, col=1` | a BTile of the map doesn't have all its cells, or a line has moved by one character. Rows and columns count from 0 in the map | fill the rectangle of the BTile with its digraph |
| `OBSTACLE: ... Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY` | one of the three is missing | write the three |
| `OBSTACLE: ... undefined SEQUENCE 'S': btile 'Tree' has none` | the BTile has no sequence with that name | define it in the BTile, or correct the name |
| The hero goes from one screen to the other and back without stopping | he arrives over the hotzone that goes back | change `DEST_HERO_X` or `DEST_HERO_Y` |
| Nothing happens in a hotzone | the hero does not go far enough into it, or it is inside a wall; or the rule is of another screen | see [HOTZONE](#hotzone) |
| The door opens but there is still a wall | the text map, or another line, has a wall in those cells | leave them empty |
| A thing is there, but the hero can't get near it | the empty cells of its BTile count too | cut the BTile, or make it in two pieces |

## See also

- `games/default`: `Screen01` is made with lines and `Screen03` with a text map, an animated fire
  and clock, and harmful red ice. A wall opens in `Screen01` when the hero has all the items.
- `games/tutorial`: four rooms joined by doors, with `BACKGROUND` and things that appear.
- `games/mapgen`: screens made from a picture.
- The [tutorial chapter on screens](../tutorial/TUT050-SCREENS.md).
- [Rules](11-RULES.md), for all that hotzones and states can do; [BTiles](05-BTILES.md);
  [Drawing the map with MAPGEN](15-MAPGEN.md).
- Design document: [MAP-SCREEN-DATA-DESIGN](../design/MAP-SCREEN-DATA-DESIGN.md).

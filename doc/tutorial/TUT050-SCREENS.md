_[Versión en español](es/TUT050-SCREENS.md)_

# Design the screens

Our hero walks around a screen, but it is still the empty screen of the
template.  In this chapter we share out the Spectrum screen as we decided
in [chapter 3](TUT030-STORY.md), and we create the first screen of the
game: Marcos's bedroom.

## The screen areas

The Spectrum screen is 32 x 24 character cells, and RAGE1 divides it into
**areas**, each one for a different purpose.  They are defined in
`game_data/game_config/Game.gdata`, with the positions of their top left
and bottom right cells (rows from 0 to 23 and columns from 0 to 31):

- `GAME_AREA`: where the game happens.  The screens of the map are drawn
  here, and the hero and the enemies cannot leave it.
- `TITLE_AREA`: where the title of each screen is printed.
- `LIVES_AREA`: where the lives are shown, one BTile per life.
- `INVENTORY_AREA`: where the items that the hero carries are shown (we
  will use it in [chapter 9](TUT090-INVENTORY.md)).

The template also has a `DEBUG_AREA`, a place to print debug messages
while developing.  Our game does not need it: the title goes in that line.

Our screen layout, from chapter 3, was this:

```
row 0       name of the screen
rows 1-20   game area: 30 x 20 cells, from column 1
rows 22-23  lives (left) and inventory (right)
```

So open `game_data/game_config/Game.gdata` and replace the four area lines
of the template (`GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA` and
`DEBUG_AREA`) with these:

```
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=20 RIGHT=30
	TITLE_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=30
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
```

The game area is 30 columns wide (1 to 30) and 20 rows high (1 to 20).
Remember these numbers: we will need them when we draw the screens in the
next chapter.  The lives area is the one we set in the [previous
chapter](TUT040-HERO.md), and the inventory area, at the bottom right, has
the same size.  Each area must fit on the screen: datagen stops the build
otherwise.

## The colours

In the same file, the `DEFAULT_BG_ATTR` line gives the colours of the
screen: the ink and the paper that the engine uses to clear the game area
and to print the titles.  The template uses cyan ink on black paper; our
house is drawn in white on black, so change it to:

```
	DEFAULT_BG_ATTR	INK_WHITE | PAPER_BLACK
```

The colours are given with the ZX Spectrum constants of z88dk: `INK_BLACK`
to `INK_WHITE`, `PAPER_BLACK` to `PAPER_WHITE`, and `BRIGHT`, joined with
`|`.

## The first screen

Each screen of the map is a `SCREEN` element, and I like to put each one
in its own file in `game_data/map/`.  The template has a single screen,
`Screen01`, in `game_data/map/Screen01.gdata`.  We replace it with our
bedroom:

```
rm game_data/map/Screen01.gdata
```

and create `game_data/map/Bedroom.gdata` with this:

```
// Marcos's bedroom: the start screen
BEGIN_SCREEN
	NAME		Bedroom
	TITLE		"MARCOS'S BEDROOM"
	HERO		STARTUP_XPOS=120 STARTUP_YPOS=88
	DECORATION	NAME=Test	BTILE=Life	ROW=16 COL=18 ACTIVE=1 CAN_CHANGE_STATE=0
END_SCREEN
```

- `NAME`: the name of the screen, which we use to refer to it from other
  places.
- `TITLE`: the text that is printed in the `TITLE_AREA` when the hero is
  in this screen, between double quotes.
- `HERO`: where the hero appears at the start of the game, if this is the
  first screen, and where he appears again when he loses a life in this
  screen (we will see that in [chapter 8](TUT080-ENEMIES.md)).
  `STARTUP_XPOS` and `STARTUP_YPOS` are pixel coordinates on the whole
  Spectrum screen (not on the game area), from 0 to 255 and from 0 to 191:
  here, Marcos starts near the middle of the game area.
- `DECORATION`: the test decoration of the template's screen, which we
  keep for now, because every screen must have at least one BTile (datagen
  stops the build otherwise).  We will replace it with the furniture in the
  next chapter.

The template's screen also had a `DATASET 0` line.  Datasets are groups of
screens for the memory banks of the 128K Spectrum; a 48K game does not
need them, so our screen has no `DATASET` line.  We will see them in
[chapter 13](TUT130-BUILD128.md).

Finally, the game must know which screen to start at: in `Game.gdata`, the
`SCREEN` line says it.  Change it from the template's screen to ours:

```
	SCREEN		INITIAL=Bedroom
```

The `SCREEN` element has many more settings, which the next chapters add
to our bedroom: see [DATAGEN.md](../DATAGEN.md), section "SCREEN data", for
all of them, and section "GAME_CONFIG data" for the areas and colours.

## The result

Our `game_data/game_config/Game.gdata` now looks like this:

```
BEGIN_GAME_CONFIG
	NAME		TidyUp
	PLATFORM	zx48
	GFX_BACKEND	JSP
	SCREEN		INITIAL=Bedroom
	DEFAULT_BG_ATTR	INK_WHITE | PAPER_BLACK
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		HERO_DIED=BEEPFX_NOPE
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
	SOUND		CONTROLLER_SELECTED=BEEPFX_ITEM_3
	SOUND		GAME_WON=BEEPFX_SELECT_7
	SOUND		GAME_OVER=BEEPFX_JET_BURST
	GAME_FUNCTION	TYPE=MENU NAME=my_menu_screen FILE=menu.c
	GAME_AREA	TOP=1 LEFT=1 BOTTOM=20 RIGHT=30
	TITLE_AREA	TOP=0 LEFT=1 BOTTOM=0 RIGHT=30
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
END_GAME_CONFIG
```

(the `SOUND` and `GAME_FUNCTION` lines are the template's: we will come to
them in later chapters).  Build and run the game again:

```
make build
make run
```

The title of the bedroom is at the top of the screen, and Marcos can walk
all over the game area, but not out of it:

![The empty bedroom](img/050-bedroom-empty.png)

It is a very empty bedroom.  Let's furnish it.

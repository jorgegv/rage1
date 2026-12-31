_[Versión en español](es/TUT090-INVENTORY.md)_

# Add inventory items and manage inventory

Marcos's toys are all over the house: the ball is in the hallway, the
truck in the living room and the shovel in the garden.  In this chapter we
put them there.  In RAGE1 they are **inventory items**: things that the
hero picks up just by walking over them, and that he then carries with
him.  The items he carries are shown in the **inventory area** of the
screen.

## The toys' graphics

An item is drawn with a BTile, as the walls and the furniture of
[chapter 6](TUT060-BTILES.md).  The three toys are 16x16 pixels (2x2
cells), and they come from Famargon's `tiles.png`.  They are all in one
file, `game_data/btiles/Toys.gdata`; copy it from the tutorial game:

```
cp rage1/games/tutorial/game_data/btiles/Toys.gdata game_data/btiles/
```

This is the ball; the truck and the shovel are the same, with other names
and positions in the PNG file:

```
// the toys: each one is an inventory item, and also the obstacle that
// shows the toy in its place in the bedroom once Marcos leaves it there
BEGIN_BTILE
	NAME	Ball
	ROWS	2
	COLS	2
	PNG_DATA	FILE=game_data/png/tiles.png XPOS=64 YPOS=0 WIDTH=16 HEIGHT=16
END_BTILE
```

The same file also has the BTiles `BallPlace`, `TruckPlace` and
`ShovelPlace`: a dotted outline of each toy, that we will use in the next
chapter to mark the place of each toy in the bedroom.

## Placing the toys

An item is placed with an `ITEM` line in the screen where it is.  The
ball goes to the top left corner of the hallway: add this line to
`game_data/map/Hallway.gdata`, after the `HERO` line:

```
	ITEM		NAME=Ball	BTILE=Ball	ROW=3 COL=7
```

- `NAME`: the item's name.  Each item has its own name, used by the rules
  (see below).
- `BTILE`: the BTile that draws it.
- `ROW`, `COL`: the screen cell of its top left corner, as for the BTiles
  of [chapter 6](TUT060-BTILES.md).

The truck goes to the bottom left corner of the living room, and the
shovel to the top left corner of the garden.  Add their lines after the
`HERO` line of `game_data/map/LivingRoom.gdata` and after the trees of
`game_data/map/Garden.gdata`:

```
	ITEM		NAME=Truck	BTILE=Truck	ROW=16 COL=5
```

```
	ITEM		NAME=Shovel	BTILE=Shovel	ROW=5 COL=5
```

That's all that is needed: picking items up and showing them in the
inventory is done by the engine (see "Putting an item on a map screen" in
[RECIPES.md](../design/RECIPES.md)).

## The inventory area

The items Marcos carries are drawn in the inventory area, which we
reserve in `game_data/game_config/Game.gdata`, at the bottom right
corner of the screen, beside the lives of [chapter 4](TUT040-HERO.md):

```
	LIVES_AREA	TOP=22 LEFT=1 BOTTOM=23 RIGHT=8
	INVENTORY_AREA	TOP=22 LEFT=23 BOTTOM=23 RIGHT=30
```

The area is 8 cells wide and 2 cells high: enough for our three toys of
2x2 cells, drawn one beside the other.  The columns between the two areas
stay free: we will use them for messages in [chapter
11](TUT110-FUNCTIONS.md).  The screen areas are described in the
"GAME_CONFIG data" section of [DATAGEN.md](../design/DATAGEN.md).

## Picking up the toys

Build and run the game again (`make build` and `make run`), and go and
fetch the toys.  When Marcos walks over a toy, it disappears from the
floor and appears in the inventory area.  Here Marcos has just picked up
the truck in the living room, and he already had the ball:

![The living room: the ball and the truck in the inventory](img/090-inventory.png)

A few things that are good to know about items:

- Once an item has been picked up, it is gone from its screen for the
  rest of the game.  It does not come back to its place even if it leaves
  the inventory later (and in the next chapter, the toys will leave it).

- For each item, the build makes a name that the rules use to refer to it:
  `INVENTORY_ITEM_` followed by the item's name in capitals.  So our toys
  are `INVENTORY_ITEM_BALL`, `INVENTORY_ITEM_TRUCK` and
  `INVENTORY_ITEM_SHOVEL`.  We will use them in the next chapter.

- A game can have up to 16 items: the inventory is a 16-bit number, with
  one bit for each item.

- When the hero has every item of the game, the engine sets the game flag
  `F_GAME_GOT_ALL_ITEMS`, but the game does not end by itself: a rule can
  check that flag and end the game, if that is what your game needs.  Ours
  needs more than that: the toys must go back to the bedroom.

- An item can also be the hero's weapon: with `WEAPON_ITEM` in the hero's
  `BULLET` line, the hero cannot shoot until he picks that item up (see
  the "HERO data" section of [DATAGEN.md](../design/DATAGEN.md)).  Marcos has his
  bubble gun from the start, so our game does not use it.

Now Marcos can collect his toys, but nothing happens when he brings them
back to his bedroom.  That is what the game rules are for, in the next
chapter.

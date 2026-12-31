_[Versión en español](es/TUT100-RULES.md)_

# Add gameplay rules

Marcos can now pick up his toys, but the game has no goal yet: the toys
must go back to their places in the bedroom, and when the three of them
are there, the game is won.  This is the logic that makes our game *our*
game, and in RAGE1 it is written as **flow rules**.

## Flow rules, again

We already wrote some flow rules in [chapter 7](TUT070-MAP.md): the rules
that take Marcos from one screen to the next when he walks through a door.
This is the first rule of `game_data/flow/Bedroom.gdata`:

```
// doors
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

Every rule follows the same pattern:

- `SCREEN`: the screen where the rule is checked.  The engine only checks
  the rules of the screen where the hero is, so that it does not waste
  time on rules that cannot apply.
- `WHEN`: the moment the rule is checked: `GAME_LOOP` (in every iteration
  of the game loop, that is, all the time), `ENTER_SCREEN` (once, when the
  hero enters the screen) or `EXIT_SCREEN` (once, when he leaves it).
- `CHECK`: a condition.  A rule may have several `CHECK` lines, and then
  all of them must be true.  They are checked in order, and the checking
  stops at the first one that is false.
- `DO`: an action, run when all the checks are true.  A rule may have
  several `DO` lines, and they are run in order.

The rules go in `.gdata` files in the `game_data/flow` directory.  I keep
one file per screen, with the same name as the screen, but that is only my
choice: the `SCREEN` line of each rule is what counts.

There are many checks (the hero's lives, the items he has, the enemies
killed, flags, counters, the game time...) and many actions (change the
lives, the inventory, the BTiles and the hotzones of the screen, play a
sound, end the game...): see [Rules](../manual/11-RULES.md) in the
manual for the full list, and [its recipes](../manual/11-RULES.md#recipes) for
some common uses.

## The places of the toys

Each toy has its place in the bedroom: a dotted outline of the toy, drawn
on the floor.  When Marcos walks over the outline carrying the toy, he
leaves it there: the outline goes away, and the toy appears in its place.

So each place needs three things in `game_data/map/Bedroom.gdata`.  The
bedroom of the tutorial game has them, and the rest of that file is the
same as ours, so copy it over our bedroom:

```
cp rage1/games/tutorial/game_data/map/Bedroom.gdata game_data/map/
```

These are the lines for the ball:

```
	// the places of the toys: the outline is a decoration and the toy is
	// an obstacle; at the start the outline is shown and the toy is not.
	// The hotzone is 8 pixels taller than the place, so that the toy
	// appears before Marcos walks onto it
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

- The outline, `BallPlace`, is a `DECORATION`: Marcos can walk over it.
  It is shown at the start (`ACTIVE=1`).
- The toy in its place, `BallInPlace`, is an `OBSTACLE` at the same
  position: once it is there, Marcos cannot walk through it.  It uses the
  same `Ball` BTile as the item of [chapter 9](TUT090-INVENTORY.md), and it
  is not shown at the start (`ACTIVE=0`).
- `CAN_CHANGE_STATE=1` on both says that a rule may show or hide them
  later.  It always goes together with `ACTIVE`.  A BTile without the two
  always stays on the screen: the rules cannot hide it.
- The `HOTZONE` is the zone where the rule detects Marcos.  It is 8 pixels
  taller than the outline, and its bottom part is below it: Marcos comes
  from below, so he enters the hotzone before he reaches the outline.
  That way the toy appears just in front of him, instead of on top of him.

The truck and the shovel have the same three lines, with other names and
positions.  All the arguments of `DECORATION`, `OBSTACLE` and `HOTZONE`
are in [Screens](../manual/07-SCREENS.md), in the manual.

## Leaving a toy

Now the rules.  They are in the tutorial game's
`game_data/flow/Bedroom.gdata`, which also has the door rule of [chapter
7](TUT070-MAP.md).  Copy it over ours:

```
cp rage1/games/tutorial/game_data/flow/Bedroom.gdata game_data/flow/
```

and delete its last rule, the one that starts with the comment "a bonus":
it calls our own C functions, which we will write in the next chapter, and
the game does not build without them.

This is the rule for the ball:

```
// leaving a toy in its place: the outline goes, the toy appears, and
// flow variable 0 counts the toys in place
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE BallPlace
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_BALL
	DO	DISABLE_BTILE BallPlace
	DO	ENABLE_BTILE BallInPlace
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_BALL
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
	DO	FLOW_VAR_INC VAR_ID=0
END_RULE
```

In plain words: all the time (`GAME_LOOP`), if Marcos is over the ball's
place and he carries the ball, then:

1. hide the outline (`DISABLE_BTILE BallPlace`),
2. show the ball in its place (`ENABLE_BTILE BallInPlace`),
3. take the ball out of the inventory (`REMOVE_FROM_INVENTORY`, with the
   item name of [chapter 9](TUT090-INVENTORY.md)): it disappears from the
   inventory area,
4. play a sound (we will see sounds in [chapter 12](TUT120-SOUND.md)),
5. and add 1 to the toys counter (`FLOW_VAR_INC`, see below).

Notice the order of the checks: `HERO_OVER_HOTZONE` comes first because it
is false most of the time (Marcos is somewhere else), so the second check
is not even made.  `GAME_LOOP` rules are checked all the time, so it is
worth making them cheap.

Why does the rule not run again in the next game loop, as Marcos is still
over the place?  Because the ball is not in the inventory any more, so the
second check is false.  The rule runs exactly once per game.

The bedroom remembers its state: if Marcos leaves the bedroom and comes
back, the ball is still in its place and the outline is still gone.

The truck and the shovel have the same rule, with their own names.

## Counting the toys

How do we know that the three toys are in their places?  We count them.
RAGE1 has **flow variables**: small counters (0 to 255) that the rules can
change and check, numbered from 0.  They are all 0 when a game starts.  We
use flow variable 0 as our toys counter: each of the three rules adds 1 to
it (`FLOW_VAR_INC VAR_ID=0`).

And the last rule of the game is this one:

```
// all the toys are in place: the game is won
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
	DO	END_OF_GAME
END_RULE
```

When the counter reaches 3, `END_OF_GAME` ends the game, and the player
has won.

Build and run the game again, collect the toys and bring them home.  Here
Marcos has brought the ball, and has just left it in its place; the
places of the truck and the shovel are still empty:

![The bedroom: the ball in its place](img/100-toys-in-place.png)

When the three toys are in their places, the game ends... and a new game
starts at once, because our game has no "you won!" screen yet.  We will
write it in the next chapter.

## Other kinds of rules

Besides the rules of a screen, there is one more kind: rules for the
special screen `__EVENTS__`, which do not belong to any screen and are
checked when something happens in the game (an enemy is killed, an item
is picked up, the hero dies...).  We will use them in [chapter
11](TUT110-FUNCTIONS.md), for a message that can come in any screen, and
in [chapter 12](TUT120-SOUND.md) to play the sounds of those events.  They
are described in [Events](../manual/11-RULES.md#events), in the manual.

Also, [the recipes of the manual](../manual/11-RULES.md#recipes) show how to do
some common things with rules: a door that can be open or closed, a rule in one screen that
changes something in another one, and more.

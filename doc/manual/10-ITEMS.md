# Items and crumbs

[Manual](README.md) · previous: [Enemies](09-ENEMIES.md) · next: [Rules](11-RULES.md)

There are two kinds of things that the hero can pick up. An **item** is something special, that he
keeps in his inventory and that opens or changes things: a key, a map, a weapon. A **crumb** is one
of many equal things that are only counted: coins, pills, stars. This chapter explains both.

![The living room of the tutorial game, with a toy truck to pick up](img/zx-tutorial-livingroom.png)

## In short

| | `ITEM` | `CRUMB` |
|---|---|---|
| Use it for | keys, tools, weapons, treasures | coins, food, points |
| How many | 16 in the game | as many as you want, of up to 16 types |
| When it is picked up | it goes to the inventory, and is shown there | its type counts one more |
| You ask for it with | a rule | a C function |

Both are lines of a [screen](07-SCREENS.md):

```
	ITEM		NAME=Key	BTILE=MagicKey	ROW=8 COL=8
	CRUMB		NAME=Coin1	TYPE=Coin	ROW=8 COL=10
	CRUMB		NAME=Coin2	TYPE=Coin	ROW=8 COL=12
```

In both, `ROW` and `COL` are the **cell** (a square of 8x8 pixels) of the top left corner, counted
from the corner of the screen. And both are picked up as soon as the hero touches one of their
cells: no key has to be pressed.

## ITEM

Puts an item in a screen.

```
	ITEM		NAME=Heart	BTILE=Heart	ROW=3 COL=6
```

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | its name. No other item in the game can have it |
| `BTILE` | yes | the [BTile](05-BTILES.md) to draw, in the screen and in the inventory |
| `ROW`, `COL` | yes | the cell of its top left corner |

An item needs no more. It has no `ACTIVE`, and no number: the engine gives it one.

When the hero touches it:

- it disappears from the screen, and doesn't come back until a new game;
- it is shown in the inventory area;
- it gives the event `E_ITEM_WAS_GRABBED`, so that a [rule](11-RULES.md) can play a sound;
- if he has all the items of the game at that moment, the flag `F_GAME_GOT_ALL_ITEMS` is set, and
  stays set.

The cells where it was take the background colour. If it was over a `BACKGROUND`, there is a gap in
the grass until the screen is drawn again.

### The inventory area

A game with items needs a place to show them, in its [configuration](04-GAME-CONFIG.md):

```
	INVENTORY_AREA	TOP=23 LEFT=21 BOTTOM=23 RIGHT=30
```

![The lives at the left, and a key and a heart in the inventory at the right](img/10-inventory.png)

The items are drawn in it one beside the other, from the left. Their order is always the same,
whatever he picks up first. What doesn't fit isn't seen, but the hero has it. Make it as high as
your highest item, and as wide as all those that he can carry at once.

### The name of an item in the rules

For each item there is a constant, `INVENTORY_ITEM_` and its name in capitals. `NAME=Key` is
`INVENTORY_ITEM_KEY`, and `NAME=RedKey` is `INVENTORY_ITEM_REDKEY`. Use it in the
[rules](11-RULES.md):

| In a rule | What it does |
|---|---|
| `CHECK ITEM_IS_OWNED INVENTORY_ITEM_KEY` | true if he has the key |
| `CHECK ITEM_IS_NOT_OWNED INVENTORY_ITEM_KEY` | true if he doesn't |
| `DO ADD_TO_INVENTORY INVENTORY_ITEM_KEY` | gives him the key |
| `DO REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY` | takes the key from him |

- **To ask for two items, write two `CHECK` lines.** `ITEM_IS_OWNED` with two items joined by `|`
  is true if he has **any** of them.
- `ADD_TO_INVENTORY` doesn't take the item from its screen, and `REMOVE_FROM_INVENTORY` doesn't put
  it back in it.
- Each item must have an `ITEM` line in some screen. For something that is only given by a rule,
  for example the prize of another action, put it in a screen that the hero can't get to.
- An item may also be the weapon of the hero: see [The
  hero](08-HERO.md#a-weapon-that-must-be-found).

## Recipe: use an item in a place

In the tutorial game, Marcos leaves his ball in its place in the bedroom. At the start there is
only an outline. When he comes with the ball, the outline goes, the ball appears, and he doesn't
carry it any more.

![Three toys in their places](../tutorial/img/100-toys-in-place.png)

You need two BTiles in the same cells, one active and the other not, and a hotzone (an invisible
zone) over them:

```
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

And a rule:

```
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

- `REMOVE_FROM_INVENTORY` also makes the rule run only once: the next time, he doesn't own the ball.
- `DISABLE_BTILE` goes before `ENABLE_BTILE`, because the two are in the same cells.
- The hotzone is 8 pixels taller than the place, so that the ball appears before he walks onto it.
  It is an obstacle, and he could be trapped.
- The item and the obstacle use the same BTile, `Ball`.
- The last line counts the toys in their places, in a variable of the game. Another rule asks for
  `VALUE=3` and ends the game:

```
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
	DO	END_OF_GAME
```

A door that opens with a key is the same with other names: see
["A door that opens"](07-SCREENS.md#a-door-that-opens).

## Recipe: find all the items

If the game ends, or an exit opens, when the hero has all the items at once, you don't have to ask
for each one:

```
BEGIN_RULE
	SCREEN	Screen01
	WHEN	GAME_LOOP
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	ENABLE_HOTZONE ExitGame
END_RULE
```

The flag isn't set if the hero spends some items before he finds the last one. In that case, count
them with a variable, as above.

## CRUMB_TYPE

Crumbs are defined in two steps. First, in the [game configuration](04-GAME-CONFIG.md), one
`CRUMB_TYPE` line for each kind of crumb:

```
	CRUMB_TYPE	NAME=Coin	BTILE=Coin	ACTION_FUNCTION=coin_grabbed
	CRUMB_TYPE	NAME=Gem	BTILE=Gem	REQUIRED_ITEMS=INVENTORY_ITEM_KEY|INVENTORY_ITEM_BAG
	CRUMB_TYPE	NAME=RedPill	BTILE=RedPill
```

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | the name of the type |
| `BTILE` | yes | the [BTile](05-BTILES.md) of all the crumbs of this type |
| `REQUIRED_ITEMS` | no | the items that the hero must have to pick it up. Join several with `\|`, with no spaces: he needs **all** of them |
| `ACTION_FUNCTION` | no | a C function of yours, called for each one that he picks up: see [below](#doing-something-with-each-crumb) |
| `CODESET` | no | where the function is, on machines with 128K: `home` (the default) or the number of a codeset. See [Memory](16-MEMORY.md) |
| `FILE` | no | the file of the function. It is accepted, but not used: all the C files of `game_src/` are compiled |

Without the `REQUIRED_ITEMS`, the hero walks over the crumb and it stays there.

## CRUMB

Then, one line in the screen for each crumb:

```
	CRUMB		NAME=Crumb01	TYPE=RedPill ROW=5 COL=13
	CRUMB		NAME=Crumb02	TYPE=RedPill ROW=5 COL=16
	CRUMB		NAME=Crumb03	TYPE=RedPill ROW=5 COL=19
	CRUMB		NAME=Crumb04	TYPE=RedPill ROW=5 COL=22
```

![Four crumbs of the same type](img/10-crumbs.png)

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | a name for this one |
| `TYPE` | yes | the name of a `CRUMB_TYPE` |
| `ROW`, `COL` | yes | the cell of its top left corner |

When the hero touches it, it disappears until a new game, and:

1. the counter of its type goes up by one;
2. the `ACTION_FUNCTION` of the type is called, if there is one;
3. the event `E_CRUMB_WAS_GRABBED` happens, and a [rule](11-RULES.md) can react to it.

Crumbs don't go to the inventory and need no `INVENTORY_AREA`.

A sound for all the crumbs needs only a rule:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_CRUMB_WAS_GRABBED
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

A rule on an event must have `SCREEN __EVENTS__`: see [Rules](11-RULES.md). The event doesn't say
what type of crumb it was, and two crumbs touched at the same moment give only one event. To tell
them apart, or to count them, use the function or the counter.

## Doing something with each crumb

The function of `ACTION_FUNCTION` is in a `.c` file of your `game_src/`. It must have this form,
with the name that you like:

```c
void coin_grabbed( struct crumb_info_s *c );
```

This one gives a life for every 10 coins:

```c
#include "features.h"
#include "rage1/crumb.h"
#include "rage1/game_state.h"
#include "rage1/hero.h"
#include "game_data.h"

void coin_grabbed( struct crumb_info_s *c ) {
    if ( c->counter % 10 == 0 ) {
        game_state.hero.health.num_lives++;
        hero_update_lives_display();
    }
}
```

`c` is the **type** of the crumb, not the crumb that was picked up: the function can't know which
one it was, nor where. The useful fields are:

| Field | What it is |
|---|---|
| `c->counter` | how many of this type he has picked up in this game, with this one. Up to 65535 |
| `c->btile_num` | the number of its BTile |
| `c->required_items` | the items that it needs |

You don't need to declare the function: the build does it, in `game_data.h`.

## Asking how many

All the counters go back to 0 when a new game starts. To read one from any C function, use
`CRUMB_TYPE_` and the name of the type in capitals:

```c
    all_crumb_types[ CRUMB_TYPE_COIN ].counter
```

There is no check in the rules for the counters, but a rule can call a function of yours that looks
at it (see [Your own code](12-GAME-FUNCTIONS.md)):

```c
uint8_t coins_at_least( uint8_t param ) {
    return ( all_crumb_types[ CRUMB_TYPE_COIN ].counter >= param );
}
```

## Recipe: pick up 20 coins to win

With the function above, this rule is all that is left:

```
BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	CALL_CUSTOM_FUNCTION NAME=coins_at_least PARAM=20
	DO	END_OF_GAME
END_RULE
```

If the game has only one type of crumb, you can also do it with no C code. Count the events in a
variable of the game:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_CRUMB_WAS_GRABBED
	DO	FLOW_VAR_INC VAR_ID=1
END_RULE

BEGIN_RULE
	SCREEN	Cave
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=1 VALUE=20
	DO	END_OF_GAME
END_RULE
```

Then put the crumbs well apart, because two that are touched at the same moment count as one here.

## Limits

| What | Limit |
|---|---|
| Items in a game | 16 |
| Types of crumb | 16. This isn't checked in the build |
| Crumbs in a screen | each one counts for the 255 things with a state that a [screen](07-SCREENS.md) can have |

## Common mistakes

| You see | Why | What to do |
|---|---|---|
| `Items: 18 items defined, the maximum is 16` | too many items | make crumbs of the ones that are only counted |
| `ITEM: ... duplicate ITEM name 'Ball'` | two items with the same name, maybe in different screens | change one |
| `Screen 'LivingRoom': undefined btile 'Trukc' for item 'Truck'` | no BTile has that name | correct it |
| `Game Config: using INVENTORY feature, but no INVENTORY_AREA defined` | the game has items and nowhere to show them | add an `INVENTORY_AREA` to the configuration |
| `CRUMB: ... undefined crumb TYPE 'Coin'` | there is no `CRUMB_TYPE` with that name | add it to the game configuration |
| `CRUMB_TYPE: ... BTILE field is mandatory` | `BTILE` is missing | add it |
| `Game Config: CRUMB_TYPE 'Coin': undefined BTILE 'Coin'` | no BTile has that name | correct it |
| `CRUMB_TYPE: ... invalid CODESET '9', it must be 'home' or in range 0..0` | there is no codeset 9 | use one that exists, or leave it out |
| The compiler says that `INVENTORY_ITEM_KEY` isn't defined | no `ITEM` is called `Key` | check the name, and that the item is in some screen |
| The compiler can't find the function of a crumb | the name in the `.c` file is different | write it the same in both |
| The hero can't pick up a crumb | he doesn't have all its `REQUIRED_ITEMS` | that is how it works: give him the items first |
| A rule that asks for two items works with only one | they are joined with `\|` | write two `CHECK` lines |
| An item is picked up but isn't seen in the inventory | the area is too small | make it larger |

## See also

- `games/tutorial`: three items with a place for each one, and the
  [tutorial chapter on the inventory](../tutorial/TUT090-INVENTORY.md).
- `games/default`: items, crumbs, and an exit that opens with all the items.
- `games/crumbs`: a screen with crumbs.
- `games/get_weapon`: an item that is a weapon.
- [Screens](07-SCREENS.md), [Rules](11-RULES.md), [Your own code](12-GAME-FUNCTIONS.md).
- Design documents: [RECIPES](../design/RECIPES.md) and [GAME-EVENTS](../design/GAME-EVENTS.md).

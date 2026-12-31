# Rules

[Manual](README.md) · previous: [Items and crumbs](10-ITEMS.md) · next: [Your own code](12-GAME-FUNCTIONS.md)

Rules are the logic of your game: *when the hero touches the door, go to the next room*; *when he
has the three toys, the game is won*. You write them in GDATA files, without any C code. This
chapter explains how a rule works, all that a rule can check, all that it can do, and how to write
the rules that most games need.

![A rule of the tutorial game gives an extra life and shows a message](../tutorial/img/110-bonus.png)

## In short

A rule says **where** it works (a screen), **when** it is looked at, what must be true (**CHECK**)
and what to do then (**DO**):

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE DoorEast
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
END_RULE
```

In the screen `Bedroom`, all the time, if the hero is over the hotzone `DoorEast`, take him to the
screen `Hallway`. (A *hotzone* is an invisible rectangle of a screen; see [Screens](07-SCREENS.md).)

Put your rules in files of the directory `game_data/flow/`. Any name that ends in `.gdata` is right;
one file for each screen, with the name of the screen, is a good order. A file can have any number
of rules.

## The parts of a rule

| Line | Needed? | What it is |
|---|---|---|
| `BEGIN_RULE` | yes | Starts the rule |
| `SCREEN <name>` | yes, except with `WHEN GAME_EVENT` | The screen where the rule works |
| `WHEN <moment>` | yes | `ENTER_SCREEN`, `EXIT_SCREEN`, `GAME_LOOP` or `GAME_EVENT <event>` |
| `CHECK <check>` | no, any number | A condition |
| `DO <action>` | yes, one or more | Something to do |
| `END_RULE` | yes | Ends the rule |

* The checks are looked at in the order that you write them. All of them must be true. At the first
  one that is false the rule ends, and the rest of its checks are not looked at. So put first the
  check that is false most of the time: the game runs faster.
* A rule without any `CHECK` always does its actions.
* The actions are done in the order that you write them.
* There is no "or" and no "else". For "A or B", write two rules with the same actions (only the
  events of a `WHEN GAME_EVENT` can be several). For "else",
  write another rule with the opposite check: most checks have one (`..._IS_SET` and `..._IS_RESET`,
  `ITEM_IS_OWNED` and `ITEM_IS_NOT_OWNED`).
* A rule belongs to one screen, except the rules for [events](#events), which work in all of them. For
  something else that must work in every screen, write the rule once
  for each screen, or use a function of your own that runs in each loop (`USER_GAME_LOOP`, in [Your
  own code](12-GAME-FUNCTIONS.md)).

### WHEN: the moment

| Moment | When the rule is looked at |
|---|---|
| `GAME_LOOP` | In each turn of the *game loop*, while the hero is in the screen |
| `ENTER_SCREEN` | Once, when the hero comes into the screen. For the first screen, also when a game starts |
| `EXIT_SCREEN` | Once, when the hero leaves the screen for another one |
| `GAME_EVENT <event>` | When that event happens, in any screen: see [Events](#events) |

The *game loop* is what the engine repeats all the time while you play: it moves everything, draws
it, and starts again. It goes round at most 50 times in a second. If there is too much to do in one
turn, it goes slower.

`GAME_LOOP` rules run many times in a second, so a screen with a lot of them makes the game slower.
If something is to be done once when the hero comes in, use `ENTER_SCREEN`.

When the hero goes from one screen to another, this is the order:

1. the `EXIT_SCREEN` rules of the old screen
2. the new screen is drawn, and the hero is put in it
3. the `ENTER_SCREEN` rules of the new screen

### The order of the rules

The rules of a screen for the same moment run in the order in which they are written in their file.
If they are in several files, those of the file whose name goes first run first
([the order of the files](03-GDATA-FILES.md#files)). A rule sees what the rules before it have
changed: if the first one sets a flag, the second one finds it set. If two rules are to be a chain, it
is clearer to write them together in one file.

This is what happens in each turn of the game loop:

1. the `GAME_LOOP` rules of the screen; after them, if one of them asked for a change of screen, the
   change
2. the enemies move, then the shots, then the hero, who also picks up what he touches
3. the engine looks at what has touched what
4. the `GAME_EVENT` rules, if there was any [event](#events)
5. your `USER_GAME_LOOP` function, if you have one
6. everything is drawn, and the effects that were asked for sound

## Checks

A flag, a number or a name goes after the name of the check, on the same line. Numbers can be
decimal (`16`) or hexadecimal (`0x10`), except the `PEN` and `FW` of `CPC_SET_INK`, which must be in
decimal.

### The hero

| Check | True when |
|---|---|
| `HERO_OVER_HOTZONE <name>` | The hero is over that hotzone of the screen, and the hotzone is active |
| `LIVES_EQUAL <n>` | The hero has exactly `n` lives (0 to 255) |
| `LIVES_MORE_THAN <n>` | He has more than `n` |
| `LIVES_LESS_THAN <n>` | He has fewer than `n` |

```
	CHECK	HERO_OVER_HOTZONE BallPlace
	CHECK	LIVES_LESS_THAN 3
```

For `HERO_OVER_HOTZONE` the hero must be some pixels (5) inside the hotzone: to touch its edge is
not enough. Do not make hotzones thinner than 8 pixels.

### Things that he carries

| Check | True when |
|---|---|
| `ITEM_IS_OWNED <item>` | The hero has the item |
| `ITEM_IS_NOT_OWNED <item>` | He does not have it |

```
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_BALL
```

The item is `INVENTORY_ITEM_` and the `NAME` of the item in capital letters: for
`ITEM NAME=Ball ...` it is `INVENTORY_ITEM_BALL`. [Items and crumbs](10-ITEMS.md) explains how items
are made. In old games you will see a number in place of the name: 1 for item 0, 2 for item 1, 4 for
item 2, 8 for item 3 (each one is twice the one before).

### Enemies

| Check | True when |
|---|---|
| `ENEMIES_ALIVE_EQUAL <n>` | There are exactly `n` enemies alive |
| `ENEMIES_ALIVE_MORE_THAN <n>` | There are more than `n` |
| `ENEMIES_ALIVE_LESS_THAN <n>` | There are fewer than `n` |
| `ENEMIES_KILLED_EQUAL <n>` | The hero has killed exactly `n` in this game |
| `ENEMIES_KILLED_MORE_THAN <n>` | He has killed more than `n` |
| `ENEMIES_KILLED_LESS_THAN <n>` | He has killed fewer than `n` |

```
	CHECK	ENEMIES_KILLED_MORE_THAN 9
```

These numbers are for the **whole game**, not for the screen (0 to 65535). An enemy that is not
active yet does not count as alive.

### Flags

A *flag* is something that is on or off. *Set* is on, *reset* is off. There are flags for you, and
flags that the engine sets.

| Check | True when |
|---|---|
| `USER_FLAG_IS_SET <flag>`, `USER_FLAG_IS_RESET <flag>` | A flag of yours, for the whole game, is on, or off |
| `SCREEN_FLAG_IS_SET <flag>`, `SCREEN_FLAG_IS_RESET <flag>` | A flag of yours of **this screen** is on, or off |
| `GAME_FLAG_IS_SET <flag>`, `GAME_FLAG_IS_RESET <flag>` | A flag of the engine is on, or off |
| `LOOP_FLAG_IS_SET <flag>`, `LOOP_FLAG_IS_RESET <flag>` | A flag of the engine for this turn of the loop is on, or off |

**Your flags** have no names, only numbers. There are 8 for the whole game and 8 more in each
 screen, and these are the numbers:

```
0x01  0x02  0x04  0x08  0x10  0x20  0x40  0x80
```

They are all off when a game starts. The engine gives them no meaning, so you choose what each one
means. Write it down in a comment, or you will use one twice:

```
	// user flag 0x02: the hero has had his extra life
	CHECK	USER_FLAG_IS_RESET 0x02
```

**The flags of the game** are set by the engine:

| Flag | It is on when |
|---|---|
| `F_GAME_START` | It is the first turn of the loop of a new game |
| `F_GAME_GOT_ALL_ITEMS` | The hero has carried all the items of the game at the same time. It stays on if you take an item from him later |
| `F_GAME_ALL_ENEMIES_KILLED` | There is no enemy left alive in the game |
| `F_GAME_END` | The game is won: it ends after this turn |
| `F_GAME_OVER` | The hero has no lives left: the game ends after this turn |

```
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	CHECK	GAME_FLAG_IS_SET F_GAME_ALL_ENEMIES_KILLED
```

**The flags of the loop** say what the engine is going to do at the end of this turn. You will
 seldom need them:

| Flag | It is on when |
|---|---|
| `F_LOOP_WARP_TO_SCREEN` | A change of screen has been asked for |
| `F_LOOP_PLAY_BEEPER_FX` | A sound effect (`PLAY_SOUND`) has been asked for |
| `F_LOOP_PLAY_TRACKER_FX` | An effect of the music player (`TRACKER_PLAY_FX`) has been asked for |
| `F_LOOP_REDRAW_HERO` | The hero has moved |

They go off when each turn starts (`F_LOOP_WARP_TO_SCREEN`, when the change is done). So a
`GAME_LOOP` rule only sees those that the rules before it have set; a `GAME_EVENT` rule sees all of
them. To know that an item was picked up, use the event `E_ITEM_WAS_GRABBED`.

### Numbers of your own: flow variables

When on and off are not enough, use a *flow variable*: a number from 0 to 255 that your rules can
change and look at.

| Check | True when |
|---|---|
| `FLOW_VAR_EQUAL VAR_ID=<id> VALUE=<n>` | The variable is `n` |
| `FLOW_VAR_MORE_THAN VAR_ID=<id> VALUE=<n>` | It is more than `n` |
| `FLOW_VAR_LESS_THAN VAR_ID=<id> VALUE=<n>` | It is less than `n` |

```
	CHECK	FLOW_VAR_EQUAL VAR_ID=0 VALUE=3
```

`VAR_ID` says which variable: 0, 1, 2... up to 254. Both arguments are needed. All the variables are
0 when a game starts, and you do not have to declare them. Use the numbers from 0 up without gaps:
each one takes a byte of memory, and if you use only the 200, you pay for 201.

### Time

| Check | True when |
|---|---|
| `GAME_TIME_EQUAL <seconds>` | The game has lasted exactly that many seconds |
| `GAME_TIME_MORE_THAN <seconds>` | It has lasted more |
| `GAME_TIME_LESS_THAN <seconds>` | It has lasted less |

```
	CHECK	GAME_TIME_MORE_THAN 60
```

The time starts at 0 in each game (0 to 65535 seconds, 18 hours). It stops while the game is paused:
a pause adds one second at most. `GAME_TIME_EQUAL` is true in *all* the turns of that second, so add
a flag if the rule must work once.

### Events and your own checks

| Check | True when |
|---|---|
| `GAME_EVENT_HAPPENED <event>` | That event has happened in this turn. Only for `GAME_EVENT` rules: see [Events](#events) |
| `CALL_CUSTOM_FUNCTION NAME=<function> [PARAM=<n>]` | A C function of yours says so |

```
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
```

The function gets the number of `PARAM` (0 to 255; 0 if you leave it out) and gives back 0 for false
or any other number for true. How to write it is in [Your own code](12-GAME-FUNCTIONS.md).

## Actions

### The game and the screen

| Action | What it does |
|---|---|
| `WARP_TO_SCREEN DEST_SCREEN=<screen> [DEST_HERO_X=<x>] [DEST_HERO_Y=<y>]` | Takes the hero to another screen, at that position in pixels |
| `END_OF_GAME` | The game is won: it ends, and your `GAME_END` function runs |

```
	DO	WARP_TO_SCREEN DEST_SCREEN=Hallway DEST_HERO_X=24
```

* Leave out `DEST_HERO_X` or `DEST_HERO_Y` and the hero keeps that coordinate. The rule above is for
  a door on the right: the hero comes in on the left of the new screen, at the same height.
* Do not put the hero over the hotzone that takes him back, or he will go back at once.
* The change is not done at once, but after all the rules of the screen have run. If two of them ask
  for a change, the last one counts.
* `END_OF_GAME` is for winning. If in the same turn the hero also loses his last life, he wins.
* The game is lost by itself when the hero loses his last life. There is no action for it; a
  function of your own can do it (see [Lose the game by time](#lose-the-game-by-time)).

### Lives and weapon

| Action | What it does |
|---|---|
| `INC_LIVES <n>` | Gives `n` lives. They stop at the `MAX_LIVES` of the hero (255 if you did not give it) |
| `HERO_ENABLE_WEAPON` | The hero can shoot from now on |
| `HERO_DISABLE_WEAPON` | The hero can't shoot from now on |

```
	DO	INC_LIVES 1
	DO	HERO_ENABLE_WEAPON
```

`INC_LIVES` can only give lives, not take them. For the weapon, the hero needs one: see [The
hero](08-HERO.md).

### Things on the screen

| Action | What it does |
|---|---|
| `ENABLE_BTILE <name>` | A BTile (a piece of scenery) of the screen appears |
| `DISABLE_BTILE <name>` | It goes away, and the hero can walk over its place |
| `ENABLE_HOTZONE <name>` | A hotzone starts to work |
| `DISABLE_HOTZONE <name>` | A hotzone stops working |
| `ENABLE_ENEMY <name>` | An enemy appears, and counts as alive |
| `DISABLE_ENEMY <name>` | An enemy goes away, and does not count as alive any more |

```
	DO	DISABLE_BTILE BallPlace
	DO	ENABLE_BTILE BallInPlace
```

* The name is the `NAME` that you gave the thing in its line of the screen, not the `BTILE` or the
  `SPRITE`.
* The thing must be in the screen of the rule. To change another screen, see [Change something in
  another screen](#change-something-in-another-screen).
* **The line of a BTile or a hotzone must have `CAN_CHANGE_STATE=1`**, with `ACTIVE=1` or `ACTIVE=0`
  for how it is when a game starts. Without it the action does nothing, and there is no error:

  ```
  OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
  ```

  An enemy does not need it: it can always be turned on and off, and `ACTIVE=0` alone makes it start
  hidden.

* Things stay as you left them when the hero leaves the screen and comes back. A new game puts them
  all as they were at the start.
* Where a BTile goes away, the background colour of the game is left, not what was under it.
* `ENABLE_ENEMY` does nothing to an enemy that the hero has killed. If the last enemy alive goes
  away with `DISABLE_ENEMY`, the flag `F_GAME_ALL_ENEMIES_KILLED` is set, as if it had been killed;
  `ENABLE_ENEMY` takes that flag off.
* These actions only reach the first 256 BTiles of a screen, counted in the order in which they are
  written. If yours is a later one, `datagen` (the tool that reads the GDATA files) stops and tells
  you to move its line up.

### Inventory

| Action | What it does |
|---|---|
| `ADD_TO_INVENTORY <item>` | Gives the item to the hero. If it was the last one that he needed, sets `F_GAME_GOT_ALL_ITEMS` |
| `REMOVE_FROM_INVENTORY <item>` | Takes it from him |

```
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_BALL
```

The inventory on the screen is drawn again. The item is written as in `ITEM_IS_OWNED`.

### Your flags and variables

| Action | What it does |
|---|---|
| `SET_USER_FLAG <flag>` | Puts a flag of the game on |
| `RESET_USER_FLAG <flag>` | Puts it off |
| `SET_SCREEN_FLAG SCREEN=<screen> FLAG=<flag>` | Puts a flag of a screen on: of **any** screen, not only this one |
| `RESET_SCREEN_FLAG SCREEN=<screen> FLAG=<flag>` | Puts it off |
| `FLOW_VAR_STORE VAR_ID=<id> VALUE=<n>` | Gives the value `n` to a variable |
| `FLOW_VAR_INC VAR_ID=<id>` | Adds 1 |
| `FLOW_VAR_DEC VAR_ID=<id>` | Takes 1 away |
| `FLOW_VAR_ADD VAR_ID=<id> VALUE=<n>` | Adds `n` |
| `FLOW_VAR_SUB VAR_ID=<id> VALUE=<n>` | Takes `n` away |

```
	DO	SET_USER_FLAG 0x02
	DO	FLOW_VAR_INC VAR_ID=0
```

After 255 a variable goes back to 0, and below 0 it goes to 255. If that can happen in your game,
check it first (`FLOW_VAR_LESS_THAN VAR_ID=0 VALUE=255`).

### Sound and music

| Action | What it does |
|---|---|
| `PLAY_SOUND <sound>` | Plays a sound effect |
| `TRACKER_SELECT_SONG <song>` | Stops the music and chooses another song (`TRACKER_SONG_` and its name in capitals) |
| `TRACKER_MUSIC_START` | Starts the music, or goes on with it |
| `TRACKER_MUSIC_STOP` | Stops the music |
| `TRACKER_PLAY_FX <n>` | Plays effect number `n` of the music player (the first one is 1) |

```
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
```

[Sound and music](13-SOUND.md) explains all of them.

### Your own actions

| Action | What it does |
|---|---|
| `CALL_CUSTOM_FUNCTION NAME=<function> [PARAM=<n>]` | Runs a C function of yours, and gives it the number `n` (0 to 255; 0 if you leave it out) |

```
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=2
```

The details are in [Your own code](12-GAME-FUNCTIONS.md).

### Colours of the CPC

| Action | What it does |
|---|---|
| `CPC_SET_INK PEN=<pen> FW=<colour>` | (CPC only) Gives another colour to a pen, or to the border |

A *pen* is one of the few colours that the CPC can show at once. All that is drawn with that pen
changes at once, so you can make a room dark, or make a warning light blink.

```
	DO	CPC_SET_INK PEN=0 FW=1
	DO	CPC_SET_INK PEN=2 FW=BRIGHT_GREEN
	DO	CPC_SET_INK PEN=BORDER FW=BRIGHT_RED
```

| ![Before](img/cpc-set-ink-before.png) | ![After the three actions](img/cpc-set-ink.png) |
|---|---|
| Before | After |

| Argument | Needed? | What it is |
|---|---|---|
| `PEN` | yes | `BORDER`, or a pen that the `CPC_MODE` of the game has: 0 to 15 in `0` and `0_IMASK`; 0 to 3 in `1`, `1_IMASK`, and `1_MONO` with a `CPC_PALETTE`; 0 and 1 in `1_MONO` without it, and in `2` |
| `FW` | yes | A colour of the CPC, 0 to 26, or a name: `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW`, `WHITE`, with or without `BRIGHT_` before it |

* A name becomes the CPC colour that your `CPC_COLOR_MAP` gives it, or the usual one. See [The
  Amstrad CPC](17-CPC.md) for the pens, the numbers and the names.
* The colour stays until another `CPC_SET_INK` changes it, or until the game ends. Then the engine
  puts back the colours of the game and a black border.
* On the ZX the action is accepted and does nothing, so you can leave it in the rules of a game for
  both machines.

## Events

An *event* is something that has just happened to the hero. The rules for events do not belong to a
screen: they work in all of them. So they have no `SCREEN`, and their `WHEN` says the event:

```
BEGIN_RULE
	WHEN	GAME_EVENT E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE
```

| Event | What has happened |
|---|---|
| `E_BULLET_WAS_SHOT` | The hero has shot |
| `E_ENEMY_WAS_HIT` | A shot has killed an enemy |
| `E_ITEM_WAS_GRABBED` | The hero has picked up an item |
| `E_CRUMB_WAS_GRABBED` | The hero has picked up a crumb |
| `E_HERO_WAS_HIT` | Something has hurt the hero, but he has not lost a life. Only if the hero has a `DAMAGE_MODE` |
| `E_HERO_DIED` | The hero has lost a life |

| How you write it | When the rule is looked at |
|---|---|
| `WHEN GAME_EVENT E_HERO_DIED` | With that event |
| `WHEN GAME_EVENT E_ITEM_WAS_GRABBED E_CRUMB_WAS_GRABBED` | With any of them. Separate them with blanks, in one `WHEN` line |
| `WHEN GAME_EVENT ANY` | With any event. The tutorial game uses it for a message at the first event after one minute |

* A `GAME_EVENT` rule can have more conditions, in `CHECK` lines, as any other rule.
* The `GAME_EVENT` rules run near the end of each turn of the loop, and only in the turns with some
  event.
* Several events can happen in the same turn: each rule looks at its own. For a rule that needs two
  events in the same turn, write one in the `WHEN` and the other in a `CHECK`:

  ```
  BEGIN_RULE
  	WHEN	GAME_EVENT E_ITEM_WAS_GRABBED
  	CHECK	GAME_EVENT_HAPPENED E_HERO_DIED
  	DO	INC_LIVES 1
  END_RULE
  ```

* **Use the check `GAME_EVENT_HAPPENED` only in `GAME_EVENT` rules.** The events are forgotten at the
  start of each turn, before the rules of the screen run, so in a rule of a screen it would never be
  true, and the build stops with an error. The numbers `0x40` and `0x80` are the exception: RAGE1
  does not use them, so they are free for an event that a function of yours sets with
  `SET_GAME_EVENT( 0x40 )` in an earlier rule of the same turn. In a `WHEN` it is written
  `WHEN GAME_EVENT 0x40`.
* A `GAME_EVENT` rule can't have the checks and actions that need the name of a hotzone, a BTile
  or an enemy (`HERO_OVER_HOTZONE`, `ENABLE_BTILE`...): the build stops. Those names belong to one
  screen, and an event can happen in any of them. To do it, set a flag with the
  event, and look at the flag in a `GAME_LOOP` rule of the screen.
* A `WARP_TO_SCREEN` of a `GAME_EVENT` rule is done in the next turn.

## Recipes

### Go from one screen to the next, and back

A hotzone and a rule in each screen. In a file of `map/`, inside each of the two screens:

```
	HOTZONE		NAME=DoorEast	X=240 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

```
	HOTZONE		NAME=DoorWest	X=8 Y=72 PIX_WIDTH=8 PIX_HEIGHT=32
```

And in `flow/`:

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

If you draw your map with MAPGEN, it writes these hotzones and rules for you: see [Drawing the map
with MAPGEN](15-MAPGEN.md).

### Win the game

With all the items:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	END_OF_GAME
END_RULE
```

The hero must have them all at the same time. If another rule takes an item from him before that, as
the key of a door, this flag is never set: count the items with a
[flow variable](#numbers-of-your-own-flow-variables), or do not take them away.

This rule works in the screen `Bedroom` only, so the hero has to bring them home. If he is to win wherever
he picks up the last one, write it as an event:

```
BEGIN_RULE
	WHEN	GAME_EVENT E_ITEM_WAS_GRABBED
	CHECK	GAME_FLAG_IS_SET F_GAME_GOT_ALL_ITEMS
	DO	END_OF_GAME
END_RULE
```

### Open a door with a key

The door is an obstacle in front of the hotzone that changes the screen. While it is there, the hero
can't reach that hotzone. A second hotzone, before the door, is the place where the key works. In
the screen:

```
	OBSTACLE	NAME=DoorClosed	BTILE=DoorClosed ROW=9 COL=29 ACTIVE=1 CAN_CHANGE_STATE=1
	DECORATION	NAME=DoorOpen	BTILE=DoorOpen ROW=9 COL=29 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=Lock	X=216 Y=72 PIX_WIDTH=16 PIX_HEIGHT=32
```

And the rule:

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE Lock
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_KEY
	DO	DISABLE_BTILE DoorClosed
	DO	ENABLE_BTILE DoorOpen
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_KEY
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

The open door is a decoration, so the hero walks over it. The key is taken away, so the rule does
not work again. The door is still open when the hero comes back. Write the closed door off *first*
and the open one on *after*, or the first action will wipe out what the second one has drawn.

### Leave a thing in its place

The hero carries a ball to its place in the bedroom, and the ball is seen there. The tutorial game
does it: the ball in its place is an obstacle that is not there at the start (`ACTIVE=0`), and the
outline of the ball is a decoration that is.

```
	DECORATION	NAME=BallPlace	BTILE=BallPlace	ROW=3 COL=15 ACTIVE=1 CAN_CHANGE_STATE=1
	OBSTACLE	NAME=BallInPlace	BTILE=Ball	ROW=3 COL=15 ACTIVE=0 CAN_CHANGE_STATE=1
	HOTZONE		NAME=BallPlace	X=120 Y=24 PIX_WIDTH=16 PIX_HEIGHT=24
```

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

The variable 0 counts the toys that are in their places. When it is 3, another rule ends the game.

### Do something only once

Use a user flag: the rule works while it is off, and puts it on.

```
BEGIN_RULE
	SCREEN	Bedroom
	WHEN	ENTER_SCREEN
	CHECK	CALL_CUSTOM_FUNCTION NAME=toys_carried PARAM=3
	CHECK	USER_FLAG_IS_RESET 0x02
	DO	SET_USER_FLAG 0x02
	DO	INC_LIVES 1
END_RULE
```

If it is only about one screen, use a flag of that screen, and keep the 8 user flags for more
important things.

### Change something in another screen

A rule can only change the things of its own screen, but it can set a flag of any screen. So the
first screen leaves a message, and the other one reads it when the hero comes in. Here, when the
hero steps on a button in the garden, a ghost wakes up in the hallway:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE Button
	DO	SET_SCREEN_FLAG SCREEN=Hallway FLAG=0x01
END_RULE

BEGIN_RULE
	SCREEN	Hallway
	WHEN	ENTER_SCREEN
	CHECK	SCREEN_FLAG_IS_SET 0x01
	DO	ENABLE_ENEMY SleepingGhost
	DO	RESET_SCREEN_FLAG SCREEN=Hallway FLAG=0x01
END_RULE
```

The enemy `SleepingGhost` has `ACTIVE=0` in its line. The same works for BTiles and hotzones, with
`ACTIVE=0 CAN_CHANGE_STATE=1`.

### Do something every N turns of the loop

Count the turns in a flow variable. The first rule counts; the second one works at 100, and starts
again from 0:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	DO	FLOW_VAR_INC VAR_ID=1
END_RULE

BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	FLOW_VAR_EQUAL VAR_ID=1 VALUE=100
	DO	FLOW_VAR_STORE VAR_ID=1 VALUE=0
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

100 turns are 2 seconds or a bit more: the loop goes round at most 50 times in a second. For exact
times use `GAME_TIME_...`.

### Hurry the player up

A message, once, after one minute:

```
BEGIN_RULE
	WHEN	GAME_EVENT ANY
	CHECK	GAME_TIME_MORE_THAN 60
	CHECK	USER_FLAG_IS_RESET 0x01
	DO	SET_USER_FLAG 0x01
	DO	CALL_CUSTOM_FUNCTION NAME=show_message PARAM=1
END_RULE
```

As it is a rule for events, it does not work at the exact second, but at the first event after it.
It works in every screen, and you write it once.

### Lose the game by time

There is no action to lose the game, but a function of your own can do it. The rule must be in each
screen where the time runs:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	GAME_LOOP
	CHECK	GAME_TIME_MORE_THAN 300
	DO	CALL_CUSTOM_FUNCTION NAME=time_is_over
END_RULE
```

```c
void time_is_over( uint8_t param ) {
   SET_GAME_FLAG( F_GAME_OVER );
}
```

### Do something in the whole game when it starts

`ENTER_SCREEN` rules of the first screen run when the game starts, but also each time that the hero
comes back to it. To tell one from the other:

```
	CHECK	GAME_FLAG_IS_SET F_GAME_START
```

## Rare details

### Changing the screen from an ENTER_SCREEN or EXIT_SCREEN rule

* A `WARP_TO_SCREEN` in an `ENTER_SCREEN` rule is done in the next turn of the loop: the hero comes
  in, and goes out at once.
* A `WARP_TO_SCREEN` in an `EXIT_SCREEN` rule changes the place where the hero is going. He never
  gets to the first one, and its rules do not run; the `ENTER_SCREEN` rules of the new one do. If
  you leave out a coordinate, the hero keeps the one that he had in the screen that he is leaving.
  The `EXIT_SCREEN` rules do not run a second time.

### Several flags in one check

A number that is the sum of several flags is accepted: `0x03` is `0x01` and `0x02`. Then
`..._IS_SET` and `ITEM_IS_OWNED` are true if **any** of them is on, and `..._IS_RESET` and
`ITEM_IS_NOT_OWNED` if **none** is. To check that all are on, write one `CHECK` for each. The
actions change all of them.

### Limits

* 255 rules for each moment of each screen, and 255 rules for events.
* 255 checks and 255 actions in a rule.
* Rules with the same checks and actions are kept in memory only once, so to repeat a rule in many
  screens is cheap.

### On the machines with 128K

* The rules of a screen are kept in the *dataset* of the screen, the piece of memory with its
  graphics and its map, so they take no main memory. A dataset can have 255 different rules at most.
  The rules for events are always in main memory. See [Memory](16-MEMORY.md).
* The functions that the rules call must be in `game_src/`, not in a `codeset_N` directory.

### Rules in patches and for one machine

You can also put rules in `game_data/patches/flow/`: they are read after the others, and are added
to them. A rule that names something that you add to a screen with a patch (in `patches/map/`)
**must** be there: the rules of `flow/` are read before the patches, and `datagen` would say that
the thing is undefined. For rules of one machine only, use the directory of that machine: the
tutorial game has `zx128/game_data/flow/Music.gdata`, with a rule that only the version for 128K
has. See [The GDATA files](03-GDATA-FILES.md).

## Common mistakes

| What you see | Why | What to do |
|---|---|---|
| `Screen 'X' is not defined` | The `SCREEN` of the rule has no screen with that name | Check the name: capital letters count |
| `Rule has no SCREEN` | The `SCREEN` line is missing | Add it, or `WHEN GAME_EVENT` if the rule is for an event |
| `Rule has no WHEN clause` | The `WHEN` line is missing | Add it |
| `WHEN must be one of ENTER_SCREEN, EXIT_SCREEN, GAME_LOOP, GAME_EVENT <event>` | A moment that does not exist. An event needs `GAME_EVENT` before it | Use one of the four |
| `RULE: <file>, line N: a rule with WHEN GAME_EVENT works in the whole game and can't have a SCREEN...` | The events don't belong to a screen | Take out the `SCREEN` line. If it is for that screen only, set a user flag, and look at it in a rule of the screen |
| `RULE: <file>, line N: WHEN GAME_EVENT: the value must be one event, or several separated by blanks (...), or ANY alone...` | There is another sign between the events, such as `\|` or a comma, or `ANY` is not alone | Leave only blanks between them |
| `At least one DO clause must be specified` | The rule does nothing | Add a `DO` |
| `RULE: <file>, line N: unknown CHECK name 'X'` (or `unknown DO name`) | The name is not one of this chapter | Check it. A `DO` name after `CHECK`, or the other way round, gives this too |
| `RULE: <file>, line N: GAME_EVENT_HAPPENED E is never true in a rule of a screen ('S')...` | The rules of a screen don't see the events | Write `WHEN GAME_EVENT E` and take out the `SCREEN`. If it is for that screen only, set a user flag there, and look at it in the rule of the screen |
| `RULE: <file>, line N: CHECK HERO_OVER_HOTZONE: undefined hotzone 'X'` (the same for a BTile or an enemy) | The screen of the rule has nothing with that `NAME` | Use the `NAME` of its line in that screen |
| `RULE: <file>, line N: DO ENABLE_BTILE: screen 'S' has 2 btiles with the name 'X', ...` | The rule would not know which one | Give them different names |
| `RULE: <file>, line N: DO ENABLE_BTILE can't be in a rule with WHEN GAME_EVENT, ...` | A BTile, a hotzone or an enemy is of one screen | See [Events](#events) |
| `RULE: <file>, line N: ... unknown event 'X': use ... or a number` (the same for a flag of the game, an item, a sound or a song) | The game doesn't have that name | Use one of those that the message gives |
| `RULE: <file>, line N: DO WARP_TO_SCREEN: undefined DEST_SCREEN 'X'` | The screen does not exist | Check the name |
| `RULE: <file>, line N: DO WARP_TO_SCREEN: DEST_HERO_X=300 is out of the screen, ...` (or `puts the hero out of the GAME_AREA`) | The hero would appear where he can't be | Correct the position |
| `RULE: <file>, line N: DO CALL_CUSTOM_FUNCTION: missing NAME argument...` | An argument is missing, or is misspelt | Compare it with the ones that the message gives |
| `RULE: <file>, line N: CHECK LIVES_EQUAL: LIVES_EQUAL needs a value` (or `takes no value, and it has 'X'`) | The number or the name after it is missing, or there should be none | Write it, or take it out |
| `RULE: <file>, line N: BEGIN_RULE without END_RULE` | The rule is not closed | Add `END_RULE` |
| `... CPC_SET_INK: PEN=7, but CPC_MODE 1 has pens 0..3 (and BORDER)` | The video mode does not have that pen | Use one that it has |
| `ENABLE_...` or `DISABLE_...` does nothing | The BTile or hotzone has no `CAN_CHANGE_STATE=1` | Add `ACTIVE` and `CAN_CHANGE_STATE=1` to its line |
| The hero jumps between two screens without end | He comes out over the hotzone that takes him back | Move `DEST_HERO_X` or `DEST_HERO_Y` some pixels away from it |
| A sound or a message repeats all the time | A `GAME_LOOP` rule that is true in every turn | Add a flag: [Do something only once](#do-something-only-once) |
| Two rules, and the second one works at the wrong moment | The first one has changed what the second one checks | Change the order of the rules |

## See also

* `games/tutorial`: doors, things to leave in their places, a bonus, a message, sounds for the
  events
* `games/default`: items, enemies, lives, a hotzone that turns on
* `games/damage_mode`: a hero with health, where `E_HERO_WAS_HIT` happens
* `games/palette_cpc`: `CPC_SET_INK`
* [Screens](07-SCREENS.md), for the hotzones and the things that can change, and [Items and
  crumbs](10-ITEMS.md)
* [Your own code](12-GAME-FUNCTIONS.md), for the functions that the rules call
* [GAME-EVENTS.md](../design/GAME-EVENTS.md), about the design of the events in the engine

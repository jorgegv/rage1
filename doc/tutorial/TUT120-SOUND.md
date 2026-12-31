_[Versión en español](es/TUT120-SOUND.md)_

# Add sound effects

Our game is complete: Marcos can find his toys, carry them to his bedroom
and win the game, or lose his lives to the ghosts and the bees.  But it is
an almost silent game, and that is a pity.  We have already met a few
sound lines on the way, without explaining them: the `SOUND` lines that
`Game.gdata` has had since the template, a `PLAY_SOUND` in the rules that
leave the toys ([chapter 10](TUT100-RULES.md)), and `audio_sfx_play()` in
the menu and the end screens ([chapter 11](TUT110-FUNCTIONS.md)).  In this
chapter we see what they do, and give the game a sound for each of its
events.

## Beeper effects

The ZX Spectrum 48K has no sound chip: it only has the beeper, a little
speaker that the CPU moves directly.  RAGE1 uses the beeper effects of
z88dk's BeepFX library, a set of ready-made effects with names like
`BEEPFX_SHOT_2`, `BEEPFX_JUMP_2` or `BEEPFX_NOPE`.  The full list, nearly 60
of them, is in the z88dk header `include/_DEVELOPMENT/common/sound/bit.h`, in
your z88dk directory; their names give a good idea of how they sound, but
the best way to choose is to try them in the game.

Since the CPU makes the sound itself, the game stops while an effect plays.
Short effects go unnoticed; long ones are a pause in the game, so keep
them short.

## A sound for each game event

RAGE1 knows a few game events that usually have a sound: shooting,
killing an enemy, dying, grabbing an item, selecting the controller in the
menu, winning the game and losing it.  The `SOUND` lines in
`game_data/game_config/Game.gdata` give a beeper effect to each of them.
They came with the template of [chapter 2](TUT020-SKELETON.md), and I kept
its choices:

```
	// sound effects for the game events
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		HERO_DIED=BEEPFX_NOPE
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
	SOUND		CONTROLLER_SELECTED=BEEPFX_ITEM_3
	SOUND		GAME_WON=BEEPFX_SELECT_7
	SOUND		GAME_OVER=BEEPFX_JET_BURST
```

(See `SOUND` in the "GAME_CONFIG data" section of
[DATAGEN.md](../design/DATAGEN.md) for the list of events.)

For each `SOUND` line, the build defines a name `SOUND_<EVENT>` for the
effect, which we use in the rest of the game: `SOUND_BULLET_SHOT` is
`BEEPFX_SHOT_2`, `SOUND_HERO_DIED` is `BEEPFX_NOPE`, and so on.  If you are
curious, after a build you can see them in `build/generated/game_data.h`,
in the game's `rage1` directory, where the build runs.

## Playing the sounds

The `SOUND` lines only give names to the sounds: they do not play them.
RAGE1 leaves to the game when each sound plays, so that you can play
something different, or nothing at all.  That is why our game is almost
silent: nothing plays the sounds of the events yet.  There are three places
to play a sound: event rules, C code and ordinary rules.

### In the game: event rules

While the game runs, the engine raises an event each time something
happens: `E_BULLET_WAS_SHOT` when Marcos shoots, `E_ENEMY_WAS_HIT` when a
bubble kills a ghost or a bee, `E_HERO_DIED` when Marcos loses a life, and
`E_ITEM_WAS_GRABBED` when he picks up a toy.  We react to them with event
rules, for the special screen `__EVENTS__`, as the father's call of
[chapter 11](TUT110-FUNCTIONS.md).  These are the new rules of this
chapter, and I put them in `game_data/flow/Events.gdata`, after that one:

```
// sounds for the game events: the engine does not play the SOUND events of
// Game.gdata by itself, these rules do (see doc/design/GAME-EVENTS.md)
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_ENEMY_WAS_HIT
	DO	PLAY_SOUND SOUND_ENEMY_KILLED
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_HERO_DIED
	DO	PLAY_SOUND SOUND_HERO_DIED
END_RULE

BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_ITEM_WAS_GRABBED
	DO	PLAY_SOUND SOUND_ITEM_GRABBED
END_RULE
```

As we saw in chapter 11, event rules are a bit different from the others:

- Their screen is `__EVENTS__`, which is not a real screen: the rules are
  for the whole game.
- They need no `WHEN`: they are checked only when an event has happened,
  so they cost nothing the rest of the time.

The father's call is for any event; each of these rules is for one:
the `CHECK GAME_EVENT_HAPPENED` says which event the rule is for, and
`PLAY_SOUND` plays the sound.

The engine also has an `E_HERO_WAS_HIT` event, but only for heroes that
have a health bar (`DAMAGE_MODE`); Marcos loses a life at the first touch,
so `E_HERO_DIED` is the one for him.  The full list of events and the
details are in [GAME-EVENTS.md](../design/GAME-EVENTS.md).

### In the menu and the end screens: C code

The other three sounds belong to the menu, the game end and the game over
screens, which are our own C functions from [chapter
11](TUT110-FUNCTIONS.md).  They already play them, with the engine
function `audio_sfx_play()`, which is why `game_src/game_functions.c`
includes `rage1/audio.h`:

```
#include "rage1/audio.h"
```

The menu plays its sound when the player presses a key to start:

```
   gfx_print_string( &print_ctx, "\x10\x05\x16\x13\x05" "PRESS ANY KEY TO START" );
   wait_for_key();
   audio_sfx_play( SOUND_CONTROLLER_SELECTED );
```

and the game end and game over screens play theirs as soon as their text
is on the screen (`gfx_update()` makes sure it is drawn before the sound,
which on the Spectrum stops everything while it plays), e.g. the game end one:

```
   print_games_played();
   gfx_update();
   audio_sfx_play( SOUND_GAME_WON );
   wait_for_key();
```

## A sound from a rule

Rules can play a sound at any time, not only for events: the
`PLAY_SOUND` action can go in any rule.  When Marcos leaves a toy in its
place in his bedroom, I want the same sound as when he picks it up, so the
three rules of [chapter 10](TUT100-RULES.md) that leave the toys have a
`PLAY_SOUND SOUND_ITEM_GRABBED` line.  This is the one for the ball, in
`game_data/flow/Bedroom.gdata`:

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

## Why `SOUND_ITEM_GRABBED` and not `BEEPFX_JUMP_2`

`PLAY_SOUND` also takes an effect name directly: `PLAY_SOUND BEEPFX_DROP_1`
works on the Spectrum.  So why do all our rules and functions use the
`SOUND_<EVENT>` names, even for a sound that is not an event, like leaving
a toy?

Because in [chapter 17](TUT170-CPC.md) we port the game to the Amstrad
CPC, which has no beeper.  There the `BEEPFX_*` effects do not exist, and a
game that names one does not build: the CPC build of a rule with
`PLAY_SOUND BEEPFX_DROP_1` stops with an error like this one:

```
build/generated/game_data.c:1300: error 20: Undefined identifier 'BEEPFX_DROP_1'
```

The `SOUND_<EVENT>` names, instead, exist on every machine: on the CPC the
build makes each `SOUND` event an effect of the CPC's sound chip, chosen
after the kind of beeper effect it names (a `BEEPFX_SHOT_*` becomes a shot,
a `BEEPFX_JUMP_*` a jump, and so on).  So if we use only `SOUND_<EVENT>`
names, the sounds of the game come with it to the CPC with no changes.

## Building and listening

Build and run the game as usual:

```
make build
make run
```

The game now beeps when Marcos shoots a bubble, when a bubble hits a ghost
or a bee, when Marcos picks up or leaves a toy, and when he loses a life;
and the menu, the game end and game over screens have their own sounds.

In the next chapter we move the game to the 128K Spectrum, which has a real
sound chip, and in [chapter 14](TUT140-MUSIC128.md) we use it for music.

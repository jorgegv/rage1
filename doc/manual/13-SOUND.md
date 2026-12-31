# Sound and music

[Manual](README.md) · previous: [Your own code](12-GAME-FUNCTIONS.md) · next: [Colour](14-COLOUR.md)

A game can have sound effects on all the machines, and music on those that have a sound chip. This
chapter explains how to choose the effects, how to play them when something happens, and how to add
songs made with a music program.

## In short

First give a sound to each thing that sounds, in the `GAME_CONFIG`:

```
	SOUND		BULLET_SHOT=BEEPFX_SHOT_2
	SOUND		ITEM_GRABBED=BEEPFX_JUMP_2
```

Then play it with a rule, in a file of `game_data/flow/`:

```
BEGIN_RULE
	SCREEN	__EVENTS__
	CHECK	GAME_EVENT_HAPPENED E_BULLET_WAS_SHOT
	DO	PLAY_SOUND SOUND_BULLET_SHOT
END_RULE
```

The `SOUND` line alone does not sound: **the engine never plays anything by itself.** You decide
when, with a rule or with your code.

## What each machine can do

| | `zx48` | `zx128` | `cpc464`, `cpc6128` |
|---|---|---|---|
| Effects with `SOUND` | Yes, with the *beeper* | Yes, with the beeper | Yes, with the AY chip |
| The game while an effect sounds | Stops | Stops | Goes on |
| Music (`TRACKER`) | Only if the player has an AY interface connected | Yes, with the AY chip | Yes, with the AY chip |
| Effects of the music player | As the music | Yes, with `arkos2` | Yes, with `arkos2` |

The *beeper* is the little loudspeaker of the Spectrum: the processor itself must make the sound, so
it can't do anything else at the same time. The *AY* is a sound chip with three *channels* (three
voices), 0, 1 and 2, also called A, B and C. It works alone, so the game goes on.

## SOUND: the effects

`SOUND` goes in the `GAME_CONFIG`. It says which effect is heard for an event. You can write several
in one line:

```
	SOUND		ENEMY_KILLED=BEEPFX_HIT_3
	SOUND		HERO_DIED=BEEPFX_NOPE GAME_OVER=BEEPFX_JET_BURST
```

| Part | Needed? | What it is |
|---|---|---|
| Before the `=` | yes | A name for the event |
| After the `=` | yes | One of the `BEEPFX_...` effects of the next table |

These are the names that all the games use:

| Name | For |
|---|---|
| `ENEMY_KILLED` | The hero kills an enemy |
| `BULLET_SHOT` | The hero shoots |
| `HERO_DIED` | The hero loses a life |
| `ITEM_GRABBED` | The hero picks up an item |
| `CONTROLLER_SELECTED` | The player has chosen something in the menu |
| `GAME_WON` | The game is won |
| `GAME_OVER` | The game is lost |

You can also make up your own, with letters, digits and `_`: `SOUND DOOR_OPEN=BEEPFX_SWITCH_1`.

To play an event, put `SOUND_` before its name: `SOUND_ENEMY_KILLED`, `SOUND_DOOR_OPEN`. That name
exists only if there is a `SOUND` line for it. If the same event is in two lines, the last one
counts.

### The effects that you can choose

They come with z88dk, the compiler of RAGE1:

| Kind | Names after `BEEPFX_` |
|---|---|
| Shots and hits | `SHOT_1`, `SHOT_2`, `HIT_1` to `HIT_4`, `CLANG`, `DROP_1`, `DROP_2`, `ROBOBLIP` |
| Explosions and noise | `BOOM_1` to `BOOM_8`, `JET_BURST`, `POWER_OFF`, `WATER_TAP` |
| Jumps and food | `JUMP_1`, `JUMP_2`, `GULP`, `EAT` |
| Prizes | `ITEM_1` to `ITEM_6`, `PICK`, `GRAB_1`, `GRAB_2`, `SCORE`, `YEAH`, `UH_HUH` |
| Bad news | `NOPE`, `AWW` |
| Alarms | `ALARM_1`, `ALARM_2`, `ALARM_3` |
| Menus | `SELECT_1` to `SELECT_7`, `SWITCH_1`, `SWITCH_2` |
| Others | `FAT_BEEP_1` to `FAT_BEEP_3`, `HARSH_BEEP_1` to `HARSH_BEEP_3`, `OLD_COMPUTER` |

For things that happen often, like shots, choose a short one: on the ZX the game stops while it
sounds. The best way to choose is to put one in `CONTROLLER_SELECTED`, build and listen.

Do not write a number in place of the name (`BULLET_SHOT=2`). There is no error, but what you hear
is rubbish.

### Play them

| From | How |
|---|---|
| A rule | `DO PLAY_SOUND SOUND_ITEM_GRABBED` |
| Your code | `audio_sfx_play( SOUND_ITEM_GRABBED );`, with `#include "rage1/audio.h"` |

* A rule plays the sound at the end of the turn of the game loop. If several rules ask for a sound
  in the same turn, you hear only the last one.
* `audio_sfx_play()` plays it at once.
* On the ZX, a rule can also name an effect directly: `DO PLAY_SOUND BEEPFX_BOOM_1`. It does not
  work on the CPC: the build stops with `Undefined identifier 'BEEPFX_BOOM_1'`. With `SOUND_...`
  names the game is good for both.

These are the rules that most games need. Copy them to a file of `game_data/flow/`:

```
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

The sounds of the menu and of the end of the game are played by your functions ([Your own
code](12-GAME-FUNCTIONS.md)), and [Rules](11-RULES.md) has the list of all the events.

## CPC_SOUND_MAP: the effects on the CPC

(CPC only) The CPC has no beeper, so RAGE1 has eight effects of its own for its AY chip:

| Effect | How it sounds |
|---|---|
| `SHOT` | A tone that falls, with noise |
| `HIT` | A short noise |
| `BOOM` | A long, low noise |
| `JUMP` | A tone that rises |
| `ITEM` | A short, high tone that rises |
| `BEEP` | A short beep |
| `NOPE` | A low tone that falls |
| `ALARM` | A long tone that falls slowly |

You do not have to do anything: each `SOUND` of your game becomes the one most like it.

| `BEEPFX_...` | Effect on the CPC |
|---|---|
| `SHOT_*`, `ROBOBLIP` | `SHOT` |
| `HIT_*`, `CLANG`, `DROP_*` | `HIT` |
| `BOOM_*`, `JET_BURST`, `POWER_OFF`, `WATER_TAP` | `BOOM` |
| `JUMP_*`, `GULP`, `EAT` | `JUMP` |
| `ITEM_*`, `PICK`, `GRAB_*`, `SCORE`, `YEAH`, `UH_HUH` | `ITEM` |
| `NOPE`, `AWW` | `NOPE` |
| `ALARM_*` | `ALARM` |
| All the others | `BEEP` |

If you want another one for some event, say it with `CPC_SOUND_MAP`, one or more in each line:

```
	CPC_SOUND_MAP	GAME_OVER=NOPE BULLET_SHOT=SHOT
```

| Part | Needed? | What it is |
|---|---|---|
| Before the `=` | yes | An event that has a `SOUND` line |
| After the `=` | yes | One of the eight effects |

The ZX does not use this line, but it is checked there too, so you can put it in the shared
`GAME_CONFIG`. If the game is for both machines, a good place is a patch in the directory of the
CPC, for example `cpc464/game_data/patches/game_config/sound.gdata`:

```
PATCH_GAME_CONFIG
	CPC_SOUND_MAP	GAME_OVER=NOPE
END_GAME_CONFIG
```

* The effects sound on channel 2 (C). A new one cuts the one that is sounding.
* If there is music, the effect takes channel 2 from it while it lasts.

## Music

The songs are made on a PC with a *tracker*: a program to write music for the AY chip. RAGE1 can
play the songs of two of them:

| `TYPE` | Program | Files of the songs | Effects |
|---|---|---|---|
| `arkos2` | [Arkos Tracker 2](https://www.julien-nevo.com/arkostracker/) | `.aks`, or `.asm` exported from it | yes |
| `vortex2` | Vortex Tracker II | `.pt3` | no |

Choose Arkos 2 if you want effects together with the music, or Vortex if you already have songs in
PT3. A game uses one of the two, not both.

The smallest game with music has these two lines in the `GAME_CONFIG`:

```
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
```

The song starts by itself when the game starts, and stops when it ends.

The music takes memory. On `zx128` and `cpc6128` the player and the songs are in a bank of their
own, so the main memory of the game is safe. On `zx48` and `cpc464` they are in the main memory:
`make mem` shows how much is left. On a 48K Spectrum the music is heard only with an AY interface
that uses the same ports as the 128K (0xFFFD and 0xBFFD). See [Memory](16-MEMORY.md).

If you make the game for the 48K and the 128K, put these lines in a patch in the directory `zx128/`,
as the tutorial game does (`zx128/game_data/patches/game_config/zx128.gdata`): then only that
version has music.

### TRACKER

It turns the music on. One line in the game.

| Argument | Needed? | What it is |
|---|---|---|
| `TYPE` | yes | `arkos2` or `vortex2`, in small letters |
| `IN_GAME_SONG` | no | The `NAME` of the song that starts with each game |
| `FX_CHANNEL` | no | 0, 1 or 2: the channel for the effects of the music player. Without it there are none. Only with `arkos2` |
| `FX_VOLUME` | no | Volume of those effects, 0 (nothing) to 16 (the default, the loudest). Only with `arkos2` and `FX_CHANNEL` |

Without `IN_GAME_SONG` no music starts with the game. Your
[rules](#change-the-song-and-play-effects-from-rules) or your [code](#music-from-your-code) choose a
song and start it when you want. A song that your menu leaves playing goes on in the game (not in a
game with [packed songs](#packed-songs), which stops it). When the game ends, the music stops in any
case. The effects of the music player (`TRACKER_PLAY_FX`, `audio_sfx_tracker_play()`) are heard only
while music plays: without an `IN_GAME_SONG`, there are none until you start a song.

### TRACKER_SONG

One line for each song.

| Argument | Needed? | What it is |
|---|---|---|
| `NAME` | yes | A name for the song: letters, digits and `_`, and not a digit first |
| `FILE` | yes | The file, from the directory of the game: `game_data/music/song.asm` |
| `ADDRESS` | no | Only for `vortex2` on `zx128` and `cpc6128`: the song is kept packed. See [Packed songs](#packed-songs) |

```
	TRACKER_SONG	NAME=game_song FILE=game_data/music/music1.asm
	TRACKER_SONG	NAME=menu_song FILE=game_data/music/music2.asm
```

### TRACKER_FXTABLE

The effects of the music player, all of them in one file (only with `arkos2`). They sound without
stopping the game, on the channel that you say in `FX_CHANNEL`.

| Argument | Needed? | What it is |
|---|---|---|
| `FILE` | yes | The file with the effects, `.aks` or `.asm` |

```
	TRACKER		TYPE=arkos2 IN_GAME_SONG=game_song FX_CHANNEL=1 FX_VOLUME=16
	TRACKER_SONG	NAME=game_song FILE=game_data/music/song.asm
	TRACKER_FXTABLE	FILE=game_data/music/soundfx.asm
```

`FX_CHANNEL` and `TRACKER_FXTABLE` go together: use both or none. `FX_CHANNEL` alone stops the
build. The effects have numbers, from 1, in the order that they have in Arkos Tracker. While an
effect sounds, the music loses that channel, so write your songs with the least important voice in
it. On the CPC, do not use channel 2 for them if the game also has `SOUND` effects: those are always
on channel 2.

### Change the song and play effects from rules

| Action | What it does |
|---|---|
| `TRACKER_SELECT_SONG <song>` | Stops the music and puts another song: `TRACKER_SONG_` and its `NAME` in capitals. `TRACKER_IN_GAME_SONG` is the one of the game |
| `TRACKER_MUSIC_START` | Starts the music |
| `TRACKER_MUSIC_STOP` | Stops the music. `TRACKER_MUSIC_START` goes on from the same place |
| `TRACKER_PLAY_FX <n>` | Plays effect number `n`, from 1 |

Another song in one screen, with an effect when the hero comes in:

```
BEGIN_RULE
	SCREEN	Garden
	WHEN	ENTER_SCREEN
	DO	TRACKER_SELECT_SONG TRACKER_SONG_MENU_SONG
	DO	TRACKER_MUSIC_START
	DO	TRACKER_PLAY_FX 1
END_RULE

BEGIN_RULE
	SCREEN	Garden
	WHEN	EXIT_SCREEN
	DO	TRACKER_SELECT_SONG TRACKER_IN_GAME_SONG
	DO	TRACKER_MUSIC_START
END_RULE
```

* You can also write the `NAME` alone, as some games do: `TRACKER_SELECT_SONG menu_song`.
* After `TRACKER_SELECT_SONG` you need `TRACKER_MUSIC_START`: without it there is silence.
* Choosing a song also stops the effects, so choose it first and play the effect after.
* With `vortex2`, or without `FX_CHANNEL`, `TRACKER_PLAY_FX` does nothing. A number that is not in
  the table does nothing either.
* When a new game starts, the engine puts the `IN_GAME_SONG` again, from its beginning. Without an
  `IN_GAME_SONG`, a rule that chooses the song that was playing goes on from where it stopped. To
  start from the beginning, call `audio_music_rewind()` in your `USER_GAME_INIT` function, but not
  in a game with [packed songs](#packed-songs): if the last song was a packed one, it is unpacked
  there again, maybe over the graphics of the first screen. A packed song always starts from the
  beginning when you choose it.

### Music from your code

With `#include "rage1/audio.h"`:

| Function | What it does |
|---|---|
| `audio_music_select_song( TRACKER_SONG_MENU_SONG )` | Chooses a song: `TRACKER_SONG_` and its name in capitals. If it is the one that is already chosen, it changes nothing, except with a [packed song](#packed-songs), which starts again |
| `audio_music_rewind()` | Goes back to the start of the song |
| `audio_music_start()` | Starts, or goes on |
| `audio_music_stop()` | Stops |
| `audio_sfx_tracker_play( 1 )` | Plays an effect of the music player at once (only in a game with `FX_CHANNEL`) |

The menu, the intro and the end screens have no music if you do not start it. A menu with a song:

```c
audio_music_select_song( TRACKER_SONG_MENU_SONG );
audio_music_rewind();
audio_music_start();
// ... the menu ...
audio_music_stop();
```

If your code is also for a version without music, put these lines between
`#ifdef BUILD_FEATURE_TRACKER` and `#endif`.

### Making the songs

**With Arkos Tracker 2.** There are two ways:

* Use the `.aks` files as you save them. RAGE1 converts them in each build, so it must know where
  the program is. Write its directory, the one that has `tools/SongToAkg` in it, in the
  [`rage1-config.yml`](18-BUILDING.md#the-games-own-engine-configuration-rage1-configyml) of your
  game:

  ```
  tools:
    arkos:
      dir: '/home/me/Arkos Tracker 2'
  ```

* Convert them once and use the `.asm` files. Then the game can be built on a machine without Arkos
  Tracker. In the `tools` directory of the program:

  ```
  tools/SongToAkg -sppostlbl : song.aks song.asm
  tools/SongToSoundEffects -sppostlbl : soundfx.aks soundfx.asm
  ```

  Then add three lines at the top of each file. In a song, `game_song` is the `NAME` of its
  `TRACKER_SONG`:

  ```
  section data_compiler
  public _tracker_song_game_song
  _tracker_song_game_song:
  ```

  In the file of effects, always these:

  ```
  section data_compiler
  public _all_sound_effects
  _all_sound_effects:
  ```

**With Vortex Tracker II.** Save the song as `.pt3`. It needs nothing more.

The part of the [tutorial](../tutorial/TUT140-MUSIC128.md) about music does all this step by step.

### The same song on the ZX and on the CPC

The AY of the CPC runs at another speed (1 MHz, and 1.77 MHz in the ZX). The players know it, and
the notes are the same on both machines. Two small differences:

* With `arkos2`, slides and vibrato are about 1.77 times wider on the CPC.
  `tools/ay-music-check.sh <song.asm>` compares a song on the two machines.
* With `vortex2` all is converted, and very high notes can be a little out of tune (some hundredths
  of a semitone).

## Packed songs

This is for games with many songs, on `zx128` and `cpc6128`, with `vortex2`. A song with an
`ADDRESS` is kept packed, so it takes less room in its bank, and it is unpacked at that address when
you choose it.

```
	TRACKER		TYPE=vortex2 IN_GAME_SONG=game_song
	TRACKER_SONG	NAME=game_song FILE=game_data/music/music1.pt3
	TRACKER_SONG	NAME=menu_song FILE=game_data/music/music2.pt3 ADDRESS=0x6800
```

`ADDRESS` is a number from 0 to 65535: `0x6800`, `$6800` or `26624`. It can't be used in the first
`TRACKER_SONG` of the game, nor in the `IN_GAME_SONG`, because the engine chooses those two by
itself.

The song goes to the same memory where the engine unpacks the *datasets*: the graphics and the map
of the current screens (see [Memory](16-MEMORY.md)). That memory goes from `0x5B00` on `zx128`, with
the size `BUILD_MAX_DATASET_SIZE` that you can read in `build/generated/game_data.h`, and from
`0x0100` to the tables of the graphics library on `cpc6128`. If the song does not fit in it, the
build stops. The build does **not** check that the song and the datasets are not in the same place,
because it depends on when the song plays:

| Where the song is | When it can play |
|---|---|
| Above the largest dataset (the build shows the size of each one) | At any time |
| In the place of the datasets | Only when the game does not use them: in the menu, or in an end screen |

With a song in the place of the datasets:

* When you choose it, the graphics of the current screen are lost. What is on the screen is still
  right, but do not draw any BTile or sprite of it again.
* In a `GAME_END` or `GAME_OVER` function, call `gfx_update()` once **before** you choose the song:
  the hero and the enemies are still to be erased.
* When a new game starts, the engine stops the music and loads the datasets again. You do not have
  to do anything.
* To go on with the same game, stop the music or change the song first, and then put the screen
  back:

  ```c
  dataset_activate_force( game_state.active_dataset );
  map_draw_screen( game_state.current_screen_ptr );
  ```

  They are in `rage1/dataset.h` and `rage1/map.h`. Do it only in a screen without enemies: those
  would be lost. If there are enemies, put the song above the largest dataset.

And with any packed song:

* Two of them can have the same address: only the one that you have chosen is there.
* Nothing else can write in that memory while the song plays, or between `audio_music_stop()` and
  the `audio_music_start()` that goes on with it, or the player will play rubbish, and it can hang
  the game. When the hero goes to a screen of another dataset, that memory is written: stop the
  music before.
* If that memory has been written, choose the song again, or call `audio_music_rewind()`. Both
  unpack it again, and it starts from the beginning.
* With `SCREEN_STORE CELLMAP`, the last bytes of that memory (`CELL_MAP_LOW_SIZE`, in
  `build/generated/game_data.h`) are for the current screen. The song must end before them. The
  build does not check it.
* To unpack takes some frames, in silence: 3 frames (6 hundredths of a second) for a song of 2,835
  bytes. Do not call `audio_music_rewind()` after choosing the song: it would unpack it twice.

## What does not go together

* `arkos2` and `vortex2` in the same game.
* `vortex2` and effects of the music player (`FX_CHANNEL`, `FX_VOLUME`, `TRACKER_FXTABLE`). The
  `SOUND` effects do work with it.
* `arkos2` and packed songs.
* On the CPC, `BEEPFX_...` names in a rule or in your code, and the function `bit_beepfx()` of
  z88dk.

## Common mistakes

| What you see or hear | Why | What to do |
|---|---|---|
| The game is silent, with `SOUND` lines | Nothing plays them | Write the rules of [Play them](#play-them) |
| `RULE: ... DO PLAY_SOUND: unknown sound 'SOUND_X': use ... or a number`; in your code, `Undefined identifier 'SOUND_X'` (or `undefined symbol: SOUND_X`) | There is no `SOUND` line for the event `X` | Add it |
| On the CPC, `RULE: ... unknown sound 'BEEPFX_X'`; in your code, `Undefined identifier 'BEEPFX_X'` | An effect of the ZX | Use a `SOUND_...` name |
| `Undefined identifier 'BEEPFX_X'` on the ZX | There is no effect with that name | Use one of [the list](#the-effects-that-you-can-choose) |
| `Game Config: CPC_SOUND_MAP: event X has no SOUND` | The event has no `SOUND` line | Add it, or check the name |
| `Game Config: CPC_SOUND_MAP: X=Y: unknown effect, valid effects are SHOT HIT BOOM JUMP ITEM BEEP NOPE ALARM` | The effect is not one of the eight | Use one of them |
| `TRACKER: ... missing TYPE argument`, `TYPE must be one of arkos2,vortex2, not 'ARKOS2'` | `TYPE` is missing, or it is in capitals | Write it as in the message |
| `TRACKER: ... IN_GAME_SONG: unknown song 'nope'` | No `TRACKER_SONG` has that name | Check the names |
| `TRACKER: ... no music songs defined (TRACKER_SONG directive)` | There is a `TRACKER` and no `TRACKER_SONG` | Add the song |
| `RULE: ... DO TRACKER_SELECT_SONG: it needs a TRACKER in the GAME_CONFIG` | A rule chooses a song, and the game has no music | Add the `TRACKER` and the song, or take out the rule |
| `RULE: ... DO TRACKER_SELECT_SONG: unknown song 'menu_song': use ... or a number` | A rule names a song that does not exist. If it is `TRACKER_IN_GAME_SONG`, there is no `IN_GAME_SONG` | Check the name, or add `IN_GAME_SONG` |
| `Undefined identifier 'TRACKER_IN_GAME_SONG'` | Your code uses it, and there is no `IN_GAME_SONG` | Add it, or write the name of a song |
| `TRACKER: ... FX_CHANNEL needs the sound effects (TRACKER_FXTABLE directive)` | There is no file with the effects | Add the `TRACKER_FXTABLE`, or take out `FX_CHANNEL` |
| `TRACKER: <file>, line N: FX_CHANNEL must be a number from 0 to 2, not '3'` | A channel that does not exist | Use one of the three |
| `TRACKER: <file>, line N: FX_VOLUME must be a number from 0 to 16, not '17'` | A volume out of range | 16 is the loudest |
| `TRACKER: ... tracker type vortex2 does not support Sound FX` | `FX_CHANNEL` with `vortex2` | Take it out, or use `arkos2` |
| `Arkos songs can only be in AKS or ASM format` | The file is of another kind | Use `.aks` or `.asm` |
| `Could not rename ... song.asm to ...` | The file does not exist, or its path is wrong | The path starts with `game_data/` |
| `TRACKER_SONG: ... file ... has no label '_tracker_song_a': ...` | The label `_tracker_song_` and the `NAME` of the song is not in the `.asm` | Correct the three lines at its top |
| `TRACKER_SONG: 'x': the first song can't have an ADDRESS...` | The engine chooses the first song when the program starts | Write another song before it |
| A song is chosen and there is silence | `TRACKER_MUSIC_START` is missing | Add it after `TRACKER_SELECT_SONG` |
| The effect is not heard when the song changes | Choosing a song stops the effects | Play the effect after it |
| Music on the 128K and not on the 48K | The 48K has no AY chip | It needs an interface. Use `SOUND` effects there |

## See also

* `games/default`: two songs, effects of the music player and effects with `SOUND`
* `games/vortex2`: the same with Vortex songs
* `games/minimal_audio_cpc` and `games/minimal_vortex2_cpc`: the shortest games with music, on the
  CPC
* `games/tutorial`: music only in the version for the 128K
* The [sound](../tutorial/TUT120-SOUND.md) and the [music](../tutorial/TUT140-MUSIC128.md) parts of
  the tutorial
* [Rules](11-RULES.md), [Your own code](12-GAME-FUNCTIONS.md), [Memory](16-MEMORY.md)

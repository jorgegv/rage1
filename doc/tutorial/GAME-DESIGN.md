# The tutorial game: design note

This note is the common source of the tutorial chapters: it describes the
example game that the tutorial builds, `games/tutorial`, and says which
chapter adds each of its elements.  The chapters quote the game's real
files; this note only says what is where and why.

The game is in the RAGE1 repository and is built by the test suite (the ZX
Spectrum 48K and 128K builds and the Amstrad CPC one, each with a boot
screen test), so the files the tutorial quotes are always files that build.

## Story

Marcos is a little boy who has left his toys all over the house.  It is
bedtime, and his father has told him that he cannot go to bed until his
toys are back in his room.  But the house is not a quiet place at night:
ghosts float along the hallway and the living room, and bees buzz around
the garden.  Marcos has a toy gun that shoots soap bubbles, which the ghosts
and bees do not like at all.

The graphics come from Famargon, my own little family game, whose hero is
also Marcos.  The tutorial game is a new, much smaller game, made for
teaching: each chapter adds one engine feature to it.

## Goals

- Find the three toys: the ball, the truck and the shovel.
- Carry each toy back to the bedroom and leave it in its place, a dotted
  outline of the toy on the bedroom floor: walking over the outline with
  the toy in the inventory leaves it there.
- When the three toys are in their places, the game is won.
- Touching a ghost or a bee costs a life.  Marcos has 3 lives: losing them
  all ends the game.

Controls: the default keys, Q (up), A (down), O (left), P (right) and SPACE
(fire).

## Map

Four screens, two by two.  Each screen is 30 x 20 character cells (the game
area); the doors are holes in the walls, with a hotzone in each that takes
Marcos to the next screen.

```
+---------------+---------------+
|   Bedroom     |   Hallway     |
|   (start)     |   ball        |
|   toy places  |   ghost       |
|               >               |
+---------------+-------v-------+
|   Garden      |   LivingRoom  |
|   shovel      <   truck       |
|   2 bees      |   ghost       |
|   trees       |               |
+---------------+---------------+
```

- `Bedroom`: the start screen.  Marcos's bed, a table with two chairs, and
  the three places for the toys (outlines of each toy).  No enemies.  Door
  east, to `Hallway`.
- `Hallway`: the ball, and a ghost that floats up and down.  Doors west
  (`Bedroom`) and south (`LivingRoom`).
- `LivingRoom`: the truck, and a ghost that floats left and right.  Doors
  north (`Hallway`) and west (`Garden`).
- `Garden`: the shovel, two bees, and some trees.  Door east
  (`LivingRoom`).

## Elements and their graphics

All the graphics are PNG files in `games/tutorial/game_data/png/`, cut with
`PNG_DATA` / `PNG_MASK` lines (see [Sprites](../manual/06-SPRITES.md) in the manual).  The first
four files are Famargon's PNGs as they are; the last one holds the Famargon
graphics that were drawn as text (`PIXELS` / `MASK` lines) in Famargon,
drawn again as a PNG for the tutorial.

| File | What it holds |
|---|---|
| `marcos-sprites.png` | Marcos: 6 frames walking in each direction and 4 steady frames, 16 x 24 pixels each, white on black, mask in red |
| `sprites-enemigos.png` | the bee: 4 frames of 16 x 16 (mirrored for the other direction) |
| `sprite.png` | the ghost: 2 frames of 16 x 16 |
| `tiles.png` | the toys and their outlines (16 x 16), the bed, the table and the chairs |
| `house.png` | the wall brick, the tree, the floor speckles, the life icon and the bubble (the bullet) |

`map.png` is the house drawn as one map, with the BTiles of `tiles.png` and
`house.png`, for the mapgen section of chapter 7 (with `map.mapdef`,
`house.tiledef` and `tiles.tiledef`); the build does not read these four
files.

Elements:

- Hero: `Marcos` (sprite `Marcos`), with a bullet (sprite `Bubble`).
- Sprites: `Marcos`, `Ghost`, `Bee`, `Bubble`.
- BTiles: `Wall`, `Tree`, `Floor` (background), `Bed`, `Table`,
  `ChairLeft`, `ChairRight`, `Life` (the lives display), the toys `Ball`,
  `Truck`, `Shovel`, and their places `BallPlace`, `TruckPlace`,
  `ShovelPlace`.
- Items: `Ball`, `Truck`, `Shovel`.
- Enemies: a ghost in `Hallway` and in `LivingRoom`, two bees in `Garden`.
- Flow rules: the warps between screens, leaving each toy in its place,
  and the end of the game.
- Game functions: the menu, the intro, the game end and game over screens,
  and a function that counts the games played (in codeset 0 on 128K).
- Custom functions called from flow rules: a check, `toys_carried` (does
  Marcos carry at least N toys?), and an action, `show_message` (a message
  in the box between the lives and the inventory).  Two rules use them:
  coming into the bedroom with the three toys at once gives an extra life
  and a message, once per game (a user flag); and the first game event
  after the first minute of the game (game time) shows his father's call
  to hurry up.
- Sound: beeper effects for the game events and for leaving a toy; on 128K,
  AY music and an AY effect.

## Screen layout

```
row 0       title of the screen (TITLE_AREA)
rows 1-20   game area (GAME_AREA), 30 x 20 cells from column 1
rows 22-23  lives (LIVES_AREA, left), messages (columns 10-21, drawn by
            show_message) and inventory (INVENTORY_AREA, right)
```

## What each chapter adds

The base tree, `games/tutorial/game_data` and `games/tutorial/game_src`, is
the finished 48K game of chapters 3-12.  The 128K stage of chapters 13-16 is
in the `zx128/` subtree, and the CPC port of chapter 17 in the `cpc464/`
subtree: the build copies the subtree of the platform being built over the
base tree (see [overlays](../manual/03-GDATA-FILES.md#files-for-one-machine-only-overlays)
in the manual).  Each chapter tells how the files grew; the
repository has only the final state.

| Ch. | Chapter | Adds | Files |
|---|---|---|---|
| 3 | Story and goals | this note: story, goals, map, element list; the game's name and platform | `game_data/game_config/Game.gdata` (`NAME`, `PLATFORM zx48`, `GFX_BACKEND JSP`) |
| 4 | Hero | the hero sprite from PNG, its animation sequences and steady frames; the hero; its lives | `png/marcos-sprites.png`, `sprites/Marcos.gdata`, `heroes/Marcos.gdata`, `btiles/Life.gdata` |
| 5 | Screens | the screen areas, the first screen (`Bedroom`) with the hero's start position and the screen title | `Game.gdata` (`*_AREA`, `SCREEN INITIAL`, `DEFAULT_BG_ATTR`), `map/Bedroom.gdata` |
| 6 | BTiles | walls, furniture, trees and the floor background from PNG; `DEFINE` / `SCREEN_DATA`, `OBSTACLE`, `DECORATION`, `BACKGROUND` | `png/tiles.png`, `png/house.png`, `btiles/*.gdata`, `map/Bedroom.gdata` |
| 7 | Map | the other three screens; doors as hotzones; the warp rules between screens (the first flow rules); the other way: the same screens, hotzones and warp rules generated by mapgen from a map image (not used by the game) | `map/*.gdata`, `flow/*.gdata` (warp rules); for mapgen: `png/map.png`, `png/map.mapdef`, `png/house.tiledef`, `png/tiles.tiledef` |
| 8 | Enemies | ghosts and bees with their movement and animation sequences; the hero's bullet | `png/sprite.png`, `png/sprites-enemigos.png`, `sprites/Ghost.gdata`, `sprites/Bee.gdata`, `sprites/Bubble.gdata`, `heroes/Marcos.gdata` (`BULLET`), `ENEMY` lines in `map/*.gdata` |
| 9 | Items | the three toys as inventory items, the inventory area | `btiles/Toys.gdata`, `ITEM` lines in `map/*.gdata`, `Game.gdata` (`INVENTORY_AREA`) |
| 10 | Rules | the toy places (hotzone + decoration + obstacle that change state), leaving a toy, counting the toys with a flow variable, the end of the game | `map/Bedroom.gdata`, `flow/Bedroom.gdata` |
| 11 | Game functions | menu, intro, game end and game over screens in C; the games-played counter (`USER_GAME_INIT`, `CUSTOM_STATE_DATA`); custom functions called from rules: the check `toys_carried` (`CHECK CALL_CUSTOM_FUNCTION`) and the action `show_message` (`DO CALL_CUSTOM_FUNCTION`), in the three-toys bonus rule and in the timed rule (`GAME_TIME_MORE_THAN`, a `WHEN GAME_EVENT ANY` rule), each once per game with a user flag | `Game.gdata` (`GAME_FUNCTION`), `game_src/game_functions.c`, `game_src/codeset_0/stats.c`, `game_src/custom_functions.c`, `flow/Bedroom.gdata` (its last rule), `flow/Events.gdata` (the timed rule) |
| 12 | Sound effects | beeper effects (`SOUND`) played by `WHEN GAME_EVENT` rules (the engine does not play them by itself), by a rule when a toy is left, and by the menu, game end and game over screens (`audio_sfx_play()`) | `Game.gdata` (`SOUND`), `flow/Events.gdata` (the sound rules), `PLAY_SOUND` in `flow/Bedroom.gdata`, `game_src/game_functions.c` |
| 13 | 128K | building for the 128K with `make build target_game=games/tutorial PLATFORM=zx128`; the `zx128/` subtree; every screen needs a dataset | `zx128/game_data/patches/map/datasets.gdata` |
| 14 | Music | an Arkos Tracker 2 song played during the game, an AY sound effects table and a rule that plays one effect | `zx128/game_data/music/`, `zx128/game_data/patches/game_config/zx128.gdata` (`TRACKER*`), `zx128/game_data/flow/Music.gdata` |
| 15 | Datasets | the screens split into two datasets: `Bedroom` and `Hallway` in dataset 0, `LivingRoom` and `Garden` in dataset 1 | `zx128/game_data/patches/map/datasets.gdata` |
| 16 | Codesets | the games-played counter runs from codeset 0 in a memory bank: what a codeset function can and cannot do | `game_src/codeset_0/stats.c`, its `GAME_FUNCTION ... CODESET=0` line |
| 17 | Porting to the CPC | building for the Amstrad CPC 464 with `make build target_game=games/tutorial PLATFORM=cpc464`; the `cpc464/` subtree; the CPC video mode and colours: the palette datagen picks loses the bright yellow of the lives, so the game gives its own (`CPC_PALETTE`) | `cpc464/game_data/patches/game_config/cpc464.gdata` |

## Decisions

- **One game, three platforms.**  The base tree is the 48K game, and
  `PLATFORM zx48` is its default platform: `make build
  target_game=games/tutorial` builds it.  `make build
  target_game=games/tutorial PLATFORM=zx128` and `PLATFORM=cpc464` build the
  other two through their subtrees.
- **The subtrees only add files and patches.**  They use the `PATCH_*`
  directives (see [patches](../manual/03-GDATA-FILES.md#patches-changing-what-is-already-defined)
  in the manual) instead of replacing whole files,
  so each stage shows only what changes: the 128K stage adds the datasets
  (`PATCH_SCREEN`), the music (`PATCH_GAME_CONFIG` and a music flow file);
  the CPC stage adds the CPC settings (`PATCH_GAME_CONFIG`).
- **The codeset is in the base tree.**  A subtree cannot remove a file of
  the base tree, and a codeset function must be in `game_src/codeset_N/`
  with `CODESET=N` on its `GAME_FUNCTION` line (see
  [CODESET-TIPS.md](../design/CODESET-TIPS.md)).  So the games-played counter is
  in `game_src/codeset_0/` and declared `CODESET=0` from chapter 11 on: on
  48K and on the CPC 464 there are no codesets, and datagen compiles it into
  the main program; on 128K it goes to a memory bank.  Chapter 11 mentions
  this, chapter 16 explains it.  A codeset function cannot draw nor call
  home functions by name, so the counter only counts: the game end and game
  over screens, in home memory, print it.
- **Custom functions need no `GAME_FUNCTION` line.**  A function that a
  rule calls with `CALL_CUSTOM_FUNCTION` is declared by datagen from the
  rule (see [Your own code](../manual/12-GAME-FUNCTIONS.md)), and must be in home
  memory (`game_src/`): the rules call it through a table of pointers.
  `GAME_FUNCTION TYPE=CUSTOM` is something else: a function that C code
  calls with `CALL_CODESET_FUNCTION_<NAME>()`, usually to put it in a
  codeset; the game does not need one.
- **Timed events are rules on the game time.**  RAGE1 has no user timers:
  a rule checks the seconds since the game started (`GAME_TIME_*`).  The
  rules of a screen are only checked in that screen, so the "hurry up" rule
  is a single `WHEN GAME_EVENT ANY` rule instead (checked, in any screen, only when a
  game event happens, not in every game loop), and a user flag makes it
  happen only once.  A `USER_GAME_LOOP` function could show it exactly at
  second 61, but it runs in every game loop, which the engine warns
  against: the game does not use one.
- **Sounds in rules by event name.**  The rules play sounds with
  `PLAY_SOUND SOUND_<EVENT>` (the sound of a `SOUND` event of `Game.gdata`),
  which builds on every platform; a beeper effect number (`PLAY_SOUND
  BEEPFX_DROP_1`) builds only on the ZX: the CPC build stops with
  "Undefined identifier 'BEEPFX_DROP_1'".  So leaving a toy plays the
  `ITEM_GRABBED` sound.
- **CPC 464, not CPC 6128.**  The CPC 464 build has no memory banks, so the
  48K game needs only a few CPC settings; a CPC 6128 build would also need
  the datasets of the 128K stage again, in its own subtree.  (RAGE1 says a
  CPC 464 build also boots on a CPC 6128; the tests run this game on a CPC
  464 only.)
- **Graphics are PNG.**  Famargon drew some graphics as text (`PIXELS` and
  `MASK` lines); the tutorial game has them in `house.png` instead.  The
  chapters may show the text way with a short example, but it is much
  clumsier to work with than PNG.
- **The music is not Famargon's**: Famargon has none.  The song and the
  effects table are the ones of the RAGE1 test game `games/default`.

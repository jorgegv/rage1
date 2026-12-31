# All the directives

[Manual](README.md) · previous: [Building, running and debugging](18-BUILDING.md)

Every directive of the GDATA files, block by block, with one line for each. Use it to look up a
name or an argument; the chapter linked in each section explains it in full, with examples.

How to read the tables:

- An argument in **bold** is needed. The others can be left out.
- "=n" after an argument is its default value: what you get when you leave it out.
- "(CPC only)": a ZX build accepts the line and ignores it, unless the table says something else.
- A position "in cells" counts cells of 8x8 pixels from the top left corner of the screen; a position
  "in pixels" counts pixels from the same corner. A time "in frames" counts 1/50 s.

Contents: [blocks](#blocks) · [GAME_CONFIG](#game_config) · [BTILE](#btile) · [SPRITE](#sprite) ·
[SCREEN](#screen) · [HERO](#hero) · [RULE](#rule) · [checks](#checks-check) · [actions](#actions-do) ·
[flags and events](#flags-and-events) · [colours](#colours)

## Blocks

A GDATA file is made of blocks. All the directives go inside one. See
[The GDATA files](03-GDATA-FILES.md).

| Block | What it defines |
|---|---|
| `BEGIN_GAME_CONFIG` ... `END_GAME_CONFIG` | The configuration of the game. One in each game |
| `BEGIN_BTILE` ... `END_BTILE` | One BTile |
| `BEGIN_SPRITE` ... `END_SPRITE` | One sprite |
| `BEGIN_SCREEN` ... `END_SCREEN` | One screen of the map |
| `BEGIN_HERO` ... `END_HERO` | The hero. One in each game |
| `BEGIN_RULE` ... `END_RULE` | One rule |
| `PATCH_GAME_CONFIG` ... `END_GAME_CONFIG` | Changes and additions to the configuration |
| `PATCH_BTILE NAME=<name>` ... `END_BTILE` | Changes to a BTile that is already defined |
| `PATCH_SPRITE NAME=<name>` ... `END_SPRITE` | Changes to a sprite that is already defined |
| `PATCH_SCREEN NAME=<name>` ... `END_SCREEN` | Changes and additions to a screen that is already defined |
| `PATCH_HERO NAME=<name>` ... `END_HERO` | Changes to the hero |

## GAME_CONFIG

### General

See [The game configuration](04-GAME-CONFIG.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `NAME` | name | The name of the game. Only a note for you: the build does not use it |
| `PLATFORM` | **`zx48`**, **`zx128`**, **`cpc464`** or **`cpc6128`** | The machine the game is for |
| `ZX_TARGET` | `48` or `128` | The old way to write `PLATFORM zx48` and `PLATFORM zx128` |
| `GFX_BACKEND` | `SP1` or `JSP` | The sprite library. By default `SP1` on ZX and `JSP` on CPC, where it is the only one |
| `SPRITE_ENGINE` | `SP1` or `JSP` | The old name of `GFX_BACKEND` |
| `SCREEN` | **`INITIAL`** | The screen where the game starts |
| `GAME_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Where the action happens, in cells. All the games need it |
| `LIVES_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Where the lives are drawn |
| `INVENTORY_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Where the items that the hero carries are drawn |
| `TITLE_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Where the title of the screen is written |
| `DEBUG_AREA` | **`TOP`** **`LEFT`** **`BOTTOM`** **`RIGHT`** | Where `debug_out()` prints the texts of your code. A debug build needs it |
| `LOADING_SCREEN` | **`PNG`** or **`SCR`** (one of them), `WAIT_ANY_KEY`=0, `CPC_MODE`=1 | The picture shown while the game loads |
| `CUSTOM_CHARSET` | **`FILE`** `RANGE`=32-127 | A font of your own, and the characters that it has |
| `ENEMY_FRAME_ON_MOVE` | `0` or `1`, =0 | `1` draws the new frame of an enemy together with its next move, which is faster. See [Enemies](09-ENEMIES.md) |
| `BIN_TARGET` | list, separated by commas | The files to make: `tap`, `nex` (zx48), `tap`, `p3dsk`, `vtdsk`, `nex` (zx128), `cdt`, `dsk` (CPC). By default `tap` on ZX, `cdt` on cpc464 and `dsk` on cpc6128. See [Building](18-BUILDING.md) |
| `HERO` | any | Accepted and not used. The hero is defined in its own block, `BEGIN_HERO` |

### Colour

See [Colour](14-COLOUR.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `DEFAULT_BG_ATTR` | **attribute** | The colour of the empty cells, for example `INK_WHITE \| PAPER_BLACK` |
| `COLOR` | **`MODE`** (`FULL` or `MONO`), `GAMEAREA_ATTR`, `RUNTIME_MONO`=0 | `FULL`: each thing has its colours (the default). `MONO`: the whole game area has the colour of `GAMEAREA_ATTR`, which is then needed. `RUNTIME_MONO=1`, with `FULL`: the game can change between both while it runs |

### Your code and your data

See [Your own code](12-GAME-FUNCTIONS.md); for `CRUMB_TYPE`, [Items and crumbs](10-ITEMS.md); for
`CODESET` and `SINGLE_USE_BLOB`, [Memory](16-MEMORY.md).

| Directive | Arguments | What it does |
|---|---|---|
| `GAME_FUNCTION` | **`TYPE`** **`NAME`** `FILE` `CODESET`=home | A C function of yours that the engine calls. `FILE` is accepted and not used |
| `CRUMB_TYPE` | **`NAME`** **`BTILE`** `REQUIRED_ITEMS` `ACTION_FUNCTION` `FILE` `CODESET`=home | A type of crumb: its graphic, the items needed to take it, and the function to call when it is taken |
| `CUSTOM_STATE_DATA` | **`SIZE`** | Keeps `SIZE` bytes for you in `game_state.custom_data` |
| `BINARY_DATA` | **`FILE`** **`SYMBOL`** `OFFSET`=0 `SIZE` `CODESET`=home `COMPRESS`=0 | Puts a file, or a part of it, in the program, as the C array `SYMBOL` |
| `SINGLE_USE_BLOB` | **`NAME`** **`LOAD_ADDRESS`** `ORG_ADDRESS` `RUN_ADDRESS` `COMPRESS`=0 | A program that runs once, when the game has loaded |

The types of `GAME_FUNCTION`:

| `TYPE` | When it runs |
|---|---|
| `MENU` | Before each game: the menu, where the player chooses the controls |
| `INTRO` | After the menu, before the game |
| `GAME_END` | The player has won |
| `GAME_OVER` | The hero has lost all the lives |
| `USER_INIT` | Once, when the program starts |
| `USER_GAME_INIT` | Each time that a new game starts |
| `USER_GAME_LOOP` | In each turn of the game loop: keep it short |
| `USER_CELLS_LOADED` | When a screen is going to be drawn, to change its cells. Only with `SCREEN_STORE CELLMAP`, on zx128 and cpc6128, and not in a codeset |
| `CUSTOM` | Never by itself: you call it from your code |

### Sound and music

See [Sound and music](13-SOUND.md).

| Directive | Arguments | What it does |
|---|---|---|
| `SOUND` | `<event>`=`<effect>`, one or more | The sound of an event: `ENEMY_KILLED`, `BULLET_SHOT`, `HERO_DIED`, `ITEM_GRABBED`, `CONTROLLER_SELECTED`, `GAME_WON`, `GAME_OVER`. The effect is a `BEEPFX_*` name |
| `CPC_SOUND_MAP` | `<event>`=`<effect>`, one or more | (CPC only) Another effect for the event: `SHOT`, `HIT`, `BOOM`, `JUMP`, `ITEM`, `BEEP`, `NOPE`, `ALARM` |
| `TRACKER` | **`TYPE`** (`arkos2` or `vortex2`), `IN_GAME_SONG` `FX_CHANNEL` `FX_VOLUME`=16 | Turns the music on. `IN_GAME_SONG` is the song that starts with the game. `FX_CHANNEL` (0 to 2) and `FX_VOLUME` (0 to 16) are for the sound effects of `arkos2` |
| `TRACKER_SONG` | **`NAME`** **`FILE`** `ADDRESS` | A song. `ADDRESS` (`vortex2`, on zx128 and cpc6128) keeps it packed, and says where to unpack it |
| `TRACKER_FXTABLE` | **`FILE`** | The table of sound effects, for `arkos2`. `FX_CHANNEL` needs it |

### Memory

See [Memory](16-MEMORY.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `SCREEN_STORE` | `BTILE` or `CELLMAP`, =BTILE | How the scenery is stored: the list of its BTiles, or a packed map of its cells |
| `SHARED_BTILE_CELLS` | **`ENABLED`** (0 or 1), `SIZE`=2048 | (zx128 and cpc6128) Stores once the cells that several datasets use, up to `SIZE` bytes (1 to 16384) |

### Amstrad CPC

A ZX build checks them, but does not use them. See [The Amstrad CPC](17-CPC.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `CPC_MODE` | `1`, `1_MONO`, `1_IMASK`, `2`, `0` or `0_IMASK`, =1 | The video mode |
| `CPC_PALETTE` | 4 colours, or 16 in mode 0, separated by commas | The CPC colour (0 to 26) of each pen |
| `CPC_COLOR_MAP` | `<ZX colour>`=n, one or more | The CPC colour (0 to 26) that takes the place of a ZX colour |
| `CPC_SCREEN_POSITION` | `TOP`=0 `LEFT`=0 | The cell of the CPC screen where the game's row 0, column 0 goes |
| `CPC_ROM_FONT` | `0` or `1`, =1 | `0` leaves the font of the CPC out of the program, to save memory |
| `CPC_FAST_SPRITES` | `0` or `1`, =0 | `1` draws the sprites in a faster way that uses more memory. Only with `CPC_MODE 1_MONO` |
| `CPC_SPRITE_SECOND_PEN` | `0` or `1`, =0 | `1` gives the sprites one more colour. Only with `CPC_MODE 1_MONO` and a `CPC_PALETTE` |

## BTILE

See [BTiles](05-BTILES.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `NAME` | **name** | The name of the BTile |
| `DATASET` | number or `home` | The dataset to put it in, besides those of the screens that use it. See [Memory](16-MEMORY.md) |
| `ROWS` | **number** | Its height, in cells |
| `COLS` | **number** | Its width, in cells |
| `FRAMES` | number, =1 | How many frames it has |
| `PIXELS` | `##` and `..` | One line of pixels: `##` is a pixel on, `..` a pixel off |
| `ATTR` | attribute | The colour of one cell. One line for each cell, from left to right and from top to bottom |
| `PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** `PNG_HMIRROR`=0 `PNG_VMIRROR`=0 `PNG_ROTATE`=0 | Takes the pixels and the colours from a PNG image, in place of `PIXELS` and `ATTR` |
| `CPC_PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** | (CPC only) Takes the CPC graphic from a PNG image, in several colours |
| `SEQUENCE` | **`NAME`** **`FRAMES`** | An animation: a name and the list of its frames, such as `FRAMES=0,1,2,1` |

## SPRITE

See [Sprites](06-SPRITES.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `NAME` | **name** | The name of the sprite |
| `ROWS` | **number** | Its height, in cells |
| `COLS` | **number** | Its width, in cells |
| `FRAMES` | **number** | How many frames it has |
| `PIXELS` | `##` and `..` | One line of pixels |
| `MASK` | `##` and `..` | One line of the mask: `##` lets the background be seen, `..` hides it |
| `ATTR` | attribute | Accepted and not used: the colour of a sprite is the `COLOR` of the hero, the bullet or the enemy |
| `PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`FGCOLOR`** `HMIRROR`=0 `VMIRROR`=0 | Takes the pixels from a PNG image: those of the colour `FGCOLOR` |
| `PNG_MASK` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`MASKCOLOR`** `HMIRROR`=0 `VMIRROR`=0 | Takes the mask from a PNG image: the pixels of the colour `MASKCOLOR` |
| `CPC_PNG_DATA` | **`FILE`** **`XPOS`** **`YPOS`** **`WIDTH`** **`HEIGHT`** **`MASKCOLOR`** | (CPC only) Takes the CPC graphic and its mask from a PNG image, in several colours |
| `SEQUENCE` | **`NAME`** **`FRAMES`** | An animation. `Main`, with all the frames, always exists |
| `REAL_PIXEL_WIDTH` | number | The width of the drawing of a bullet, in pixels, so that it is drawn faster. Only with `SP1` |
| `REAL_PIXEL_HEIGHT` | number | The same, for the height |

## SCREEN

See [Screens](07-SCREENS.md), [Enemies](09-ENEMIES.md) and [Items and crumbs](10-ITEMS.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `NAME` | **name** | The name of the screen |
| `DATASET` | number | The dataset of the screen. Needed on zx128 and cpc6128 |
| `TITLE` | `"text"` | The title, written in the `TITLE_AREA` |
| `HERO` | **`STARTUP_XPOS`** **`STARTUP_YPOS`** | Where the hero starts if the game begins here, and where it goes back after losing a life here, in pixels. All the screens need it |
| `OBSTACLE` | **`NAME`** **`BTILE`** **`ROW`** **`COL`** `ACTIVE` `CAN_CHANGE_STATE` `SEQUENCE` `SEQUENCE_DELAY` `ANIMATION_DELAY` | A BTile that stops the hero |
| `DECORATION` | the same | A BTile that the hero can walk over |
| `HARMFUL` | the same | A BTile that hurts the hero |
| `HOTZONE` | **`NAME`** **`ROW`** **`COL`** **`WIDTH`** **`HEIGHT`** `ACTIVE` `CAN_CHANGE_STATE` | A zone, in cells, for rules to check. It is not seen |
| `HOTZONE` | **`NAME`** **`X`** **`Y`** **`PIX_WIDTH`** **`PIX_HEIGHT`** `ACTIVE` `CAN_CHANGE_STATE` | The same, in pixels |
| `ITEM` | **`NAME`** **`BTILE`** **`ROW`** **`COL`** | An object that the hero takes and carries. At most 16 in a game |
| `CRUMB` | **`NAME`** **`TYPE`** **`ROW`** **`COL`** | A thing that the hero takes and that is counted, of a `CRUMB_TYPE` |
| `ENEMY` | see below | An enemy |
| `BACKGROUND` | **`BTILE`** **`ROW`** **`COL`** **`WIDTH`** **`HEIGHT`** `PROBABILITY`=255 | Fills a rectangle with a BTile. With less than 255, only some of its places, at random |
| `SCREEN_DATA` | `"characters"` | One row of the game area drawn with text, two characters for each cell |
| `DEFINE` | **`NAME`** **`DIGRAPH`** **`BTILE`** **`TYPE`** | What a pair of characters of `SCREEN_DATA` means |

`ACTIVE` (0 or 1) and `CAN_CHANGE_STATE` (0 or 1) go together: write both or none. Without them the thing
is always there. With `CAN_CHANGE_STATE=1` rules can turn it on and off, and `ACTIVE` says how it starts.

`SEQUENCE`, `SEQUENCE_DELAY` and `ANIMATION_DELAY` go together too: they animate the BTile.

The arguments of `ENEMY`:

| Argument | What it is |
|---|---|
| **`NAME`** | The name of the enemy |
| **`SPRITE`** | Its sprite |
| **`COLOR`** | Its colour, an `INK_*` name |
| **`MOVEMENT`** | `LINEAR`, the only type of movement |
| **`XMIN`** **`YMIN`** **`XMAX`** **`YMAX`** | The box where it moves, in pixels |
| **`INITX`** **`INITY`** | Where it starts, in pixels |
| **`DX`** **`DY`** | How many pixels it moves each time. A negative number is to the left, or up |
| **`SPEED_DELAY`** | Frames between two moves |
| **`ANIMATION_DELAY`** | Frames between two frames of its animation |
| `ACTIVE`=1 | `0`: it is not there until a rule enables it. An enemy has no `CAN_CHANGE_STATE` |
| `BOUNCE`=0 | `1`: obstacles make it turn back. `0`: it goes through them |
| `INITIAL_SEQUENCE`=Main | The animation it starts with |
| `SEQUENCE_A`=Main `SEQUENCE_B`=Main | The animations for going right (or down) and left (or up) |
| `CHANGE_SEQUENCE_HORIZ`=0 | `1`: changes between A and B when it turns horizontally |
| `CHANGE_SEQUENCE_VERT`=0 | `1`: changes between A and B when it turns vertically. Do not use both in one enemy |
| `SEQUENCE_DELAY`=1 | Frames to wait before the animation starts again (0 means 256) |

## HERO

See [The hero](08-HERO.md).

| Directive | Arguments or value | What it does |
|---|---|---|
| `NAME` | **name** | The name of the hero |
| `SPRITE` | **name** | Its sprite |
| `COLOR` | `INK_*` | Its colour |
| `SEQUENCE_UP` `SEQUENCE_DOWN` `SEQUENCE_LEFT` `SEQUENCE_RIGHT` | **name** | The animation of the sprite for each direction. The four are needed |
| `STEADY_FRAMES` | `UP`=0 `DOWN`=0 `LEFT`=0 `RIGHT`=0 | The frame to show when it stands still, for each direction |
| `ANIMATION_DELAY` | **number** | Frames between two frames of its animation |
| `HSTEP` `VSTEP` | **number** | Pixels it moves each time, horizontally and vertically. Decimals are accepted |
| `LIVES` | **`NUM_LIVES`** **`BTILE`** `MAX_LIVES`=255 | The lives at the start, the BTile that draws one, and the most it can have |
| `DAMAGE_MODE` | `HEALTH_MAX`=1 `ENEMY_DAMAGE`=1 `IMMUNITY_PERIOD`=0 `HEALTH_DISPLAY_FUNCTION` | The health of each life, what a touch takes from it, the frames it is safe after a touch, and the function that draws the health |
| `BULLET` | see below | Lets the hero shoot |

The arguments of `BULLET`:

| Argument | What it is |
|---|---|
| **`SPRITE`** | The sprite of the bullet, of 1x1 cells |
| **`DX`** **`DY`** | Pixels it moves each time |
| **`DELAY`** | Frames between two moves |
| **`MAX_BULLETS`** | The most bullets on the screen at once |
| **`RELOAD_DELAY`** | Frames between two shots |
| `SPRITE_FRAME_UP`=0 `SPRITE_FRAME_DOWN`=0 `SPRITE_FRAME_LEFT`=0 `SPRITE_FRAME_RIGHT`=0 | The frame of the sprite for each direction |
| `INITIALLY_ENABLED`=1 | `0`, always with a `WEAPON_ITEM`: the hero cannot shoot until it takes that item |
| `WEAPON_ITEM` | The item that is the weapon, with `INITIALLY_ENABLED=0` |
| `AUTOFIRE`=0 | `1`: it keeps shooting while the fire key is held |
| `COLOR` | The colour of the bullets, an `INK_*` name |

## RULE

See [Rules](11-RULES.md).

| Directive | Value | What it does |
|---|---|---|
| `SCREEN` | **name**, or **`__EVENTS__`** | The screen of the rule. `__EVENTS__`: the rule is for the events of the whole game |
| `WHEN` | **`ENTER_SCREEN`**, **`EXIT_SCREEN`** or **`GAME_LOOP`** | When to check it. Not used with `__EVENTS__` |
| `CHECK` | a check | A condition. All the checks of a rule must be true. With none, the rule always runs |
| `DO` | an action | What to do. At least one; they run in order |

### Checks (CHECK)

| Check | Value | It is true when |
|---|---|---|
| `GAME_FLAG_IS_SET`, `GAME_FLAG_IS_RESET` | flag | The [game flag](#flags-and-events) is on, or off |
| `LOOP_FLAG_IS_SET`, `LOOP_FLAG_IS_RESET` | flag | The [loop flag](#flags-and-events) is on, or off |
| `USER_FLAG_IS_SET`, `USER_FLAG_IS_RESET` | flag | The flag of yours is on, or off |
| `SCREEN_FLAG_IS_SET`, `SCREEN_FLAG_IS_RESET` | flag | The flag of this screen is on, or off |
| `HERO_OVER_HOTZONE` | hotzone | The hero is over the hotzone, and the hotzone is active |
| `ITEM_IS_OWNED`, `ITEM_IS_NOT_OWNED` | `INVENTORY_ITEM_<NAME>` | The hero carries the item, or does not |
| `LIVES_EQUAL`, `LIVES_MORE_THAN`, `LIVES_LESS_THAN` | number | The hero has that number of lives, more, or less |
| `ENEMIES_ALIVE_EQUAL`, `ENEMIES_ALIVE_MORE_THAN`, `ENEMIES_ALIVE_LESS_THAN` | number | The same, for the enemies alive |
| `ENEMIES_KILLED_EQUAL`, `ENEMIES_KILLED_MORE_THAN`, `ENEMIES_KILLED_LESS_THAN` | number | The same, for the enemies killed |
| `FLOW_VAR_EQUAL`, `FLOW_VAR_MORE_THAN`, `FLOW_VAR_LESS_THAN` | **`VAR_ID`** **`VALUE`** | The variable `VAR_ID` is equal to `VALUE`, more, or less |
| `GAME_TIME_EQUAL`, `GAME_TIME_MORE_THAN`, `GAME_TIME_LESS_THAN` | seconds | That time has passed in this game, more, or less |
| `GAME_EVENT_HAPPENED` | event | The [event](#flags-and-events) has happened. Only for `SCREEN __EVENTS__`: in the rules of a screen it is never true |
| `CALL_CUSTOM_FUNCTION` | **`NAME`** `PARAM`=0 | The function of yours returns something other than 0 |

### Actions (DO)

| Action | Value | What it does |
|---|---|---|
| `SET_USER_FLAG`, `RESET_USER_FLAG` | flag | Turns a flag of yours on, or off |
| `SET_SCREEN_FLAG`, `RESET_SCREEN_FLAG` | **`SCREEN`** **`FLAG`** | Turns a flag of a screen on, or off. It can be another screen |
| `FLOW_VAR_STORE` | **`VAR_ID`** **`VALUE`** | Gives a value to a variable (0 to 255) |
| `FLOW_VAR_INC`, `FLOW_VAR_DEC` | **`VAR_ID`** | Adds 1 to a variable, or takes 1 from it |
| `FLOW_VAR_ADD`, `FLOW_VAR_SUB` | **`VAR_ID`** **`VALUE`** | Adds `VALUE` to a variable, or takes it from it |
| `WARP_TO_SCREEN` | **`DEST_SCREEN`** `DEST_HERO_X` `DEST_HERO_Y` | Goes to another screen. A coordinate (in pixels) that is not given does not change |
| `END_OF_GAME` | | The player wins and the game ends |
| `INC_LIVES` | number | Gives lives to the hero, up to `MAX_LIVES` |
| `ADD_TO_INVENTORY`, `REMOVE_FROM_INVENTORY` | `INVENTORY_ITEM_<NAME>` | Gives an item to the hero, or takes it away |
| `ENABLE_HOTZONE`, `DISABLE_HOTZONE` | hotzone | Turns a hotzone of this screen on, or off. It needs `CAN_CHANGE_STATE=1` |
| `ENABLE_BTILE`, `DISABLE_BTILE` | name | Shows, or removes, an obstacle, decoration or harmful of this screen. It needs `CAN_CHANGE_STATE=1` |
| `ENABLE_ENEMY`, `DISABLE_ENEMY` | enemy | Shows, or removes, an enemy of this screen |
| `HERO_ENABLE_WEAPON`, `HERO_DISABLE_WEAPON` | | Lets the hero shoot, or not |
| `PLAY_SOUND` | `SOUND_<EVENT>` | Plays the sound of an event of `SOUND` |
| `TRACKER_SELECT_SONG` | `TRACKER_SONG_<NAME>` | Changes the song |
| `TRACKER_MUSIC_START`, `TRACKER_MUSIC_STOP` | | Starts the music, or stops it |
| `TRACKER_PLAY_FX` | number, from 1 | Plays an effect of the `TRACKER_FXTABLE` |
| `CPC_SET_INK` | **`PEN`** (0 to 15, or `BORDER`), **`FW`** (0 to 26, or a colour name) | (CPC only) Changes the colour of a pen |
| `CALL_CUSTOM_FUNCTION` | **`NAME`** `PARAM`=0 | Calls a function of yours with that number |

### Flags and events

| Game flag | It is on when |
|---|---|
| `F_GAME_START` | A game is going to start |
| `F_GAME_OVER` | The hero has lost all the lives |
| `F_GAME_END` | The player has won |
| `F_GAME_GOT_ALL_ITEMS` | The hero has had all the items of the game at the same time |
| `F_GAME_ALL_ENEMIES_KILLED` | No enemy is alive in the game (one that is disabled does not count as alive) |

| Loop flag | In this turn of the game loop |
|---|---|
| `F_LOOP_REDRAW_HERO` | The hero has to be drawn again |
| `F_LOOP_WARP_TO_SCREEN` | The game goes to another screen |
| `F_LOOP_ITEM_GRABBED` | Never on: RAGE1 does not use it. Use the event `E_ITEM_WAS_GRABBED` |
| `F_LOOP_PLAY_BEEPER_FX` | A sound of `PLAY_SOUND` is waiting to be played |
| `F_LOOP_PLAY_TRACKER_FX` | An effect of `TRACKER_PLAY_FX` is waiting to be played |

| Event | What has happened |
|---|---|
| `E_HERO_WAS_HIT` | Something has hurt the hero, and it still has health. Only with `DAMAGE_MODE` |
| `E_HERO_DIED` | The hero has lost a life, or the last one |
| `E_ENEMY_WAS_HIT` | A bullet has killed an enemy |
| `E_BULLET_WAS_SHOT` | The hero has shot |
| `E_ITEM_WAS_GRABBED` | The hero has taken an item |
| `E_CRUMB_WAS_GRABBED` | The hero has taken a crumb |

## Colours

See [Colour](14-COLOUR.md). The colours are `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW`
and `WHITE`.

| Name | What it is | Where |
|---|---|---|
| `INK_<COLOUR>` | The colour of the pixels that are on | attributes, `COLOR` of the hero, bullets and enemies |
| `PAPER_<COLOUR>` | The colour of the pixels that are off | attributes |
| `BRIGHT` | The bright version of both | attributes |
| `FLASH` | The cell flashes | attributes |
| `FG_<COLOUR>`, `BG_<COLOUR>` | Other names for `INK_` and `PAPER_` | `DEFAULT_BG_ATTR` and `GAMEAREA_ATTR` |
| `FG_BRIGHT_<COLOUR>`, `BG_BRIGHT_<COLOUR>` | The same, with `BRIGHT` | `DEFAULT_BG_ATTR` and `GAMEAREA_ATTR` |
| `<COLOUR>`, `BRIGHT_<COLOUR>` | The ZX colour to change | `CPC_COLOR_MAP`, and `FW` of `CPC_SET_INK` |

An attribute is several of them joined with `|`: `INK_YELLOW | PAPER_BLUE | BRIGHT`.

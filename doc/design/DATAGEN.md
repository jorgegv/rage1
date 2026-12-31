# DATAGEN

A utility to generate tiles, sprite, screen definitions, etc. from game
data text description files. Data files must have a .gdata extension.

This is the full specification of the `.gdata` language. If you are making a game, start with
the [manual](../manual/README.md): it explains the same directives with more examples.

## GDATA file syntax

* GDATA files are text files.
* Comments start with // and go through end of line
* Blank lines and white space are ignored
* Element names must be unique in their class.  Names can contain only
  [A-Z][a-z][0-9]_ 
* Each element definition begins with a BEGIN_xxxx line and ends with an
  END_xxxx line, being xxxx the type of the element being defined (see below
  for details for each element type)
* A line can end in a '\' character, in which case it will be concatenated
  with the next line.  Multiple lines can be concatenated in a single
  logical one using this feature, for better readability

### BTILE data

* Btiles are internally composed by 8x8 pixel SP1 tiles, but this is handled
  transparently for you by the engine.
* Btile sizes are specified as ROWS anc COLS of character cells (8x8 pixel
  cells)
* Pixel data can also be obtained from a PNG file, see below for details
* There must be ROWS x COLS ATTR lines
* Pixels and attributes are specified in left to right, top to bottom order.

Example `BTILE` definition:

```
BEGIN_BTILE
        NAME    Rock01
	DATASET	home

        ROWS    2
        COLS    2

        PIXELS  ....######..############..##....
        PIXELS  ############..################..
        PIXELS  ##############..############....
        PIXELS  ############..##..####..######..
        PIXELS  ..############################..
        PIXELS  ################..############..
        PIXELS  ##########..################....
        PIXELS  ######....##################....
        PIXELS  ####..############..##..######..
        PIXELS  ####################....####....
        PIXELS  ..####################..##..##..
        PIXELS  ############..##########..##....
        PIXELS  ####..########....############..
        PIXELS  ############..####..####..####..
        PIXELS  ..########..################....
        PIXELS  ................................

        ATTR    INK_YELLOW | PAPER_BLACK | BRIGHT
        ATTR    INK_YELLOW | PAPER_BLACK
        ATTR    INK_YELLOW | PAPER_BLACK
        ATTR    INK_YELLOW | PAPER_BLACK

	// ...or load both pixels and attrs from PNG
        PNG_DATA      FILE=game_data/png/btile.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16

END_BTILE
```

`BTILE` attributes:

* `NAME`: the name of the btile
* `DATASET`: the btile will be automatically copied into any dataset that
  contains screens using this btile.  Additionally, the btile will be copied
  to the dataset specified in this attribute. This is useful for btiles used
  in the menu screen, since they must be in the `home` dataset.
* `ROWS`: number of character rows
* `COLS`: number of character columns
* `PIXELS`: pixel data.  Data must be COLS x 8 pixels (=bits) long.  Paper
  pixels must be specified as `..`, and ink pixels with `##`.  Yes, double
  characters :-). There must be ROWS x 8 PIXELS lines in the Btile definition.
* `ATTR`: specified the attributes for each of the character cells of the
  Btile. Standard z88dk ATTR definitions must be used (found in spectrum.h)
* `PNG_DATA`: instead of PIXELS and ATTR lines, pixel and attribute data can
  be extracted from a PNG image.  Arguments for this attribute are specified
  as `ARG=value` pairs separated by spacs in the same PNG_DATA line. 
  Possible arguments:

  * `FILE`: the PNG file where pixels are extracted from. File name relative
  to the repository top directory level.
  * `XPOS`, `YPOS`: pixel coordinates of the top left rectangle of pixels
  * `WIDTH`, `HEIGHT`: pixels dimensions of the rectangle of pixels
  * Attributes for the tile will be automatically assigned from the 2 colors
  used in each 8x8 cell.  If more than 2 colors are detected in a cell,
  warnings will be issued.  Also, if one of the 2 colors is black (#000000)
  it will be preferred as the background color.
  * For best results, you can use the ZX-Spectrum palette definition for
  GIMP and use it for coloring your PNG file with the tiles.
  * `PNG_HMIRROR`, `PNG_VMIRROR`, `PNG_ROTATE`: if these arguments have a
  value, a transformation is applied to the PNG data before extracting pixel
  data from it.  `PNG_HMIRROR=1` and `PNG_VMIRROR=1` apply horizontal and
  vertical mirroring as expected.  `PNG_ROTATE=n` rotates the PNG by `90*n`
  degrees counter-clockwise.  The previous `XPOS`, `YPOS`, `WIDTH`, `HEIGHT`
  values are relative to the transformed PNG.
* `CPC_PNG_DATA`: (optional, used only by `CPC_MODE 1`, `1_IMASK`, `0` and
  `0_IMASK` on the Amstrad CPC; mandatory in `CPC_MODE 0` and `0_IMASK`,
  #431, #432) art for the CPC in up to 4 colours per cell (16 in
  `CPC_MODE 0` and `0_IMASK`), which replaces the BTile's pixels
  and attributes in that mode. Arguments `FILE`, `XPOS`, `YPOS`,
  `WIDTH`, `HEIGHT`, all mandatory, as in `PNG_DATA` (no transformations).
  The art must cover the whole BTile with all its frames: `COLS * 8` pixels
  wide and `ROWS * 8 * FRAMES` lines; several `CPC_PNG_DATA` lines are
  stacked top to bottom. Draw it in CPC colours (each RGB component 00, 80
  or FF): a colour off those levels is taken as the nearest CPC colour, with
  a warning. Each pixel is drawn in the pen of its colour, which must be in
  the palette (see `CPC_PALETTE`): a colour that is not is an error, never
  drawn in a near pen. Without `CPC_PALETTE`, datagen's palette has room
  for 2 colours besides `DEFAULT_BG_ATTR`'s (14 in `CPC_MODE 0`), the ones
  used most in the game: give a `CPC_PALETTE` when the art needs others.
  ZX builds and `CPC_MODE 1_MONO` and `2` ignore it, so it usually goes in a
  `PATCH_BTILE` of the CPC overlay:

  ```
  // games/<game>/cpc464/game_data/patches/btiles/cpc_art.gdata
  PATCH_BTILE NAME=Live
	CPC_PNG_DATA	FILE=game_data/png/cpc_art.png XPOS=0 YPOS=0 WIDTH=8 HEIGHT=8
  END_BTILE
  ```

  A BTile with `CPC_PNG_DATA` may leave out its `PIXELS` and `ATTR`
  (#440), when the game is built only in `CPC_MODE 1`, `1_IMASK`, `0` or
  `0_IMASK`, which do not draw them (its attributes are then 0, which the
  CPC does not use); a ZX build and `CPC_MODE 1_MONO` and `2` draw the ZX
  art, and fail on such a BTile, naming it and what it lacks.

### SPRITE data

* Sprites are defined in the same way as Btiles. The new component is MASK,
  which sets the sprite mask when moving over the background.

* At the moment, Sprites are defined of type MASK. More types TBD.

Example `SPRITE` definition:

```
// Test sprite
BEGIN_SPRITE
	NAME	Ghost01
	ROWS	2
	COLS	2
//	TYPE	MASK

	FRAMES	2

	PIXELS	............######..............
	PIXELS	........##############..........
	PIXELS	....######################......
	PIXELS	....######################......
	PIXELS	..######....######....######....
	PIXELS	..####..####..##..####..####....
	PIXELS	######..##....##..##....######..
	PIXELS	######..##....##..##....######..
	PIXELS	########....######....########..
	PIXELS	##############################..
	PIXELS	######..######..######..######..
	PIXELS	####..##..##..##..##..##..####..
	PIXELS	##########..######..##########..
	PIXELS	##############################..
	PIXELS	######..######..######..######..
	PIXELS	..##......##......##......##....

	MASK	############......##############
	MASK	########..............##########
	MASK	####......................######
	MASK	####......................######
	MASK	##..........................####
	MASK	##..........................####
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	......##......##......##......##
	MASK	##..######..######..######..####

	PIXELS	............######..............
	PIXELS	........##############..........
	PIXELS	....######################......
	PIXELS	....######################......
	PIXELS	..######....######....######....
	PIXELS	..####..####..##..####..####....
	PIXELS	######....##..##....##..######..
	PIXELS	######....##..##....##..######..
	PIXELS	########....######....########..
	PIXELS	##############################..
	PIXELS	######..######..######..######..
	PIXELS	####..##..##..##..##..##..####..
	PIXELS	##########..######..##########..
	PIXELS	##############################..
	PIXELS	######..######..######..######..
	PIXELS	..##......##......##......##....

	MASK	############......##############
	MASK	########..............##########
	MASK	####......................######
	MASK	####......................######
	MASK	##..........................####
	MASK	##..........................####
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	..............................##
	MASK	......##......##......##......##
	MASK	##..######..######..######..####

	// or also...
        // frame 1
        PNG_DATA        FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
        PNG_MASK        FILE=game_data/png/sprite.png XPOS=8 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=ff0000

        // frame 2
        PNG_DATA        FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 FGCOLOR=000000
        PNG_MASK        FILE=game_data/png/sprite.png XPOS=24 YPOS=8 WIDTH=16 HEIGHT=16 MASKCOLOR=ff0000

END_SPRITE
```

`SPRITE` attributes:

* `NAME`, `ROWS`,`COLS`,`PIXELS`: these attributes are defined exactly the
  same way as in Btiles.
* `FRAMES`: sprites can be animated, this is used to specify the number of
  animation frames that will be defined. There should be enough data and
  mask pixels for all frames
* `MASK`: the transparent pixels, given like `PIXELS`. A pixel set in both
  `PIXELS` and `MASK` is drawn in ink on the ZX ((background AND mask) OR
  graphic), and the same in `CPC_MODE 1_MONO`. `CPC_MODE 1` cannot draw it
  (the background's pen OR the sprite's pen would give a third colour):
  datagen fails, naming the sprite, the frame, and the pixel's row and
  column in the frame (all from 0).
* `PNG_DATA`: as in Btiles, selects pixel data from a PNG image.  The
  BGCOLOR argument is not used, only the FGCOLOR is used to select ink
  pixels. `HMIRROR` and `VMIRROR` can be used.
* `PNG_MASK`: analogous to PNG_DATA, but selects sprite mask data instead.
  The new argument MASKCOLOR is used to specify the color that will be used
  as the mask. `HMIRROR` and `VMIRROR` can be used.
* `CPC_PNG_DATA`: (optional, used only by `CPC_MODE 1`, `1_IMASK`, `0` and
  `0_IMASK` on the Amstrad CPC; mandatory in `CPC_MODE 0` and `0_IMASK`,
  #431, #432) as in BTiles: CPC art in up to 4 colours (16 in `CPC_MODE 0`
  and `0_IMASK`), which replaces the sprite's `PIXELS`
  and `MASK` in that mode. Arguments `FILE`, `XPOS`, `YPOS`,
  `WIDTH`, `HEIGHT` and `MASKCOLOR`, all mandatory: the pixels of colour
  `MASKCOLOR` (`RRGGBB` in hex, the same in all the lines of a sprite) are
  transparent. `COLS * 8` pixels wide and `ROWS * 8 * FRAMES` lines in
  all, the frames one below the other. As in BTiles, a sprite with
  `CPC_PNG_DATA` may leave out its `PIXELS` and `MASK` (#440), which a ZX
  build and `CPC_MODE 1_MONO` and `2` need.
* `REAL_PIXEL_WIDTH`, `REAL_PIXEL_HEIGHT`: (optional) the real width and
  height in pixels of the sprite graphic, when smaller than `COLS * 8` and
  `ROWS * 8`. Only used for the hero's bullet sprite: DATAGEN computes from
  them the SP1 horizontal and vertical draw thresholds of the bullet
  (`BULLET_SPRITE_XTHRESH`, `BULLET_SPRITE_YTHRESH`), so that SP1 draws the
  sprite's last column (row) only when the shifted graphic reaches it. If not
  specified, the threshold is 1 (SP1's default). No effect with
  `GFX_BACKEND JSP`.
* `SEQUENCE`: (optional) defines an animation sequence for a sprite. 
  Sequences can be changed at different times during the sprite lifecycle. 
  More than one sequence can be defined.  There is always a default 'Main'
  sequence (even if it onoy has one frame), with all frames in order. This
  name is reserved, and no 'Main' sequence should be defined in user data.
  Arguments:
  * `NAME`: the name for the sequence
  * `FRAMES`: the sequence of frames, comma separated (no spaces). Frames
  are numbered starting at 0 (e.g. FRAMES=0,1,2,3)

A common arrangement for sprite graphics in PNG files is to draw the sprite
in B/W (#000000, #ffffff), and the mask in red (#ff0000)

Also, there is no need for a separate PNG for each sprite. You can define
all sprites and tiles in the same PNG file, and select pixel and mask data
for each of them by using coordinates in the PNG_DATA and PNG_MASK lines.

### SCREEN data

* Screens are where the game takes place. The hero (or heroes) move and can
  do things in it in order for the game to progress

* A map is composed of screens.  Screens can contain Btiles (decoration,
  obstacles), enemies (sprites), etc.

* Map geometry is not fixed, it must be defined by using hot zones.  The
  generated code is just a linear array of screen definitions, with the
  associated names and data


Example `SCREEN` definition:

```
BEGIN_SCREEN
	NAME		Screen01
	DATASET		0
	TITLE		"The Cavern"

	OBSTACLE	NAME=Tree01	ROW=8 COL=4
	OBSTACLE	NAME=Rock01	ROW=10 COL=12

	// Decoration for a hotzone must defined separately
	DECORATION	NAME=Stairs	ROW=16 COL=10
	HOTZONE		NAME=Stairs	ROW=17 COL=11 WIDTH=1 HEIGHT=2

	ENEMY  		NAME=Ghost1	SPRITE=Ghost01 COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=233 YMAX=8 INITX=70 INITY=8 DX=2 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=25 BOUNCE=1 SEQUENCE_A=Left SEQUENCE_B=Right INITIAL_SEQUENCE=Right CHANGE_SEQUENCE_HORIZ=1

	HERO		STARTUP_XPOS=20 STARTUP_YPOS=20

	ITEM		NAME=Heart	ROW=3 COL=6 ITEM_ID=0

	CRUMB		NAME=Crumb01	TYPE=RedPill ROW=5 COL=6
	CRUMB		NAME=Crumb02	TYPE=RedPill ROW=10 COL=10

	BACKGROUND	BTILE=Back01	ROW=1 COL=1 WIDTH=30 HEIGHT=22 PROBABILITY=140

	DEFINE		NAME=Ice	DIGRAPH=II	TYPE=OBSTACLE   BTILE=Ice01
	SCREEN_DATA	"    (2 x GAME_AREA_WIDTH spaces)    "
	... ( GAME_AREA_HEIGHT x  SCREEN_DATA lines)

END_SCREEN
```

`SCREEN` attributes:

* `NAME`: the name of the screen, used for referencing it from other
  elements

* `DATASET`: the number of the dataset where the screen should go.  It can
be an integer number starting at 0, or the special name `home`. If no
dataset is defined for a screen, the default value `home` is used.  This
default (and `home`) only applies to 48K games, where all screens go to the
home dataset anyway: in a 128K game every `SCREEN` needs a numeric
`DATASET`, and datagen stops with an error if one has none or has `home`.
Any other word (`HOME`) is an error on every platform.

* `TITLE`: an optional title for the screen that can be used in the game.
The title must be enclosed between double quotes ("")

* `OBSTACLE`: places an element on the screen. The Hero can not go through
this element (=obstacle) but s/he must move around. An OBSTACLE can be
animated (see below for details). Arguments:
  * `NAME`: the name of this obstacle
  * `BTILE`: the Btile that will be used to draw this obstacle
  * `ROW`, `COL`: position of the obstacle on the screen
  * `CAN_CHANGE_STATE`: 1 if it can change state, 0 if not.  With 1, the
  obstacle has a state, which the `ENABLE_BTILE` and `DISABLE_BTILE` flow
  actions change.  With 0 it has no state: it is always active and those
  actions ignore it.
  * `ACTIVE`: 1 if this obstacle is active at game start, 0 if not. 
  Obstacles with `CAN_CHANGE_STATE=1` can be activated and deactivated
  during the game, this setting defines the initial state.

  `ACTIVE` and `CAN_CHANGE_STATE` go together: write both or none. An
  obstacle with none of them is always active. This is the default, so
  write them only in one that can change state. datagen stops with an
  error, with the file and the line, if one is without the other, and also
  with `ACTIVE=0 CAN_CHANGE_STATE=0`, an obstacle that would never be active.

* `DECORATION`: places a decoration on the screen. The hero can go over it.
  Arguments are the same as for OBSTACLEs. A DECORATION can be animated (see
  below for details).

* `HARMFUL`: places a harmful decoration on the screen.  The hero gets
  killed/harmed if s/he goes over it.  Arguments are the same as for
  OBSTACLEs. A HARMFUL can be animated (see below for details).

* `HOTZONE`: a zone on the screen where something happens when the hero goes
  over it.  HOTZONEs are only definitions, not graphic elements, i.e.  they
  only define coordinate checks and actions to be done when inside.  If you
  want the hotzone to be decorated, you need to define a DECORATION that
  overlaps the HOTZONE (see the example). It suports the following
  arguments:
  * `ROW`,`COL`,`WIDTH`,`HEIGHT`: top-left position and width and height of
  the hot zone in char cells units
  * `X`,`Y`,`PIX_WIDTH`,`PIX_HEIGHT`: top-left position and width and height of
  the hot zone in pixel units. If both char and pixel specifications are
  used (they shouldn't!), the pixel-based ones are used
  * `ACTIVE`: 1 if this hotzone is active, 0 if not. Hot zones can be
  activated and deactivated during the game, this setting defined the
  initial state.
  * `CAN_CHANGE_STATE`: 1 if it can change state, 0 if not. With 1, the
  hotzone has a state, which the `ENABLE_HOTZONE` and `DISABLE_HOTZONE` flow
  actions change. With 0 it has no state: it is always active and those
  actions ignore it. `ACTIVE` and `CAN_CHANGE_STATE` go together, with the
  same errors as in an `OBSTACLE`.

* `HERO`: defines hero properties in this screen. Arguments:
  * `STARTUP_XPOS`,`STARTUP_YPOS`: startup hero coordinates in this screen,
    of this is the initial screen.

* `ITEM`: positions an inventory item on the screen. Arguments:
  * `NAME`: the name of the item
  * `BTILE`: the Btile that will be used to draw the item
  * `ROW`,`COL`: top left position of the item, in char cell coordinates

* `CRUMB`: positions a crumb on the screen. Arguments:
  * `NAME`: the name of the crumb
  * `TYPE`: the crumb type, must have been defined in `GAME_CONFIG` section
  * `ROW`,`COL`: top left position of the crumb, in char cell coordinates

* `ENEMY`: defines an enemy on the screen. Arguments:
  * `NAME`: a name for this enemy.  It is _not_ needed that it matches the
    sprite name
  * `SPRITE`: the name of the sprite to be used for this enemy
  * `COLOR`: the color of the enemy sprite. Must be an INK_* Spectrum
  constant. It is mandatory: without it the build stops with an error
  * `ACTIVE`: (optional) defines the state for the enemy at game start
  (0=disabled/1=enabled). If not specified, it is set to 1. A disabled
  enemy does not count as alive until it is enabled (`ENABLE_ENEMY`).
  * `MOVEMENT`: how the enemy moves. For the moment, this can be only
  `LINEAR`, and the following arguments refer to this movement type.
    * `XMIN`,`YMIN`,`XMAX`,`YMAX`: bounds for the enemy movement, in pixel
    coords. The sprite will never move outside this rectangle.
    * `BOUNCE`: 1 if the enemy bounces against obstacles, 0 if it goes through
    them. Enemies _always_ bounce against their bounding rectangles
    (XMIN,YMIN,XMAX,YMAX).
    * `INITX`,`INITY`: initial position for the sprite in pixel coords
    * `DX`,`DY`: coordinate increments when moving. Can be signed for defining
    the movement direction.
    * `SPEED_DELAY`: delay between different positions of the enemy (defines
    the speed of the enemy). Specified in 1/50s (screen frames)
    * `ANIMATION_DELAY`: delay between different sprites frames to be used for drawing
    the enemy, specified in 1/50s (screen frames)
    * `SEQUENCE_A`: (optional) name of the first animation sequence. If not
    specified, 'Main' is assumed
    * `SEQUENCE_B`: (optional) name of the second animation sequence. If not
    specified, 'Main' is assumed
    * `INITIAL_SEQUENCE`: (optional) name of the initial animation sequence.
    If not specified, 'Main' is assumed
    * `SEQUENCE_DELAY`: (optional) delay between animation sequence runs
    (screen frames). Minimum 1: specifying 0 means 256, that is, a delay of
    around 5 seconds. If not specified, default is 1.
    * `CHANGE_SEQUENCE_HORIZ`: (optional) if this flag is 1, the enemy sprite
    will switch from animation sequence A to B and viceversa when bouncing
    horizontally: sequence A for incrementing X, sequence B for decrementing X
    * `CHANGE_SEQUENCE_VERT`: (optional) if this flag is 1, the enemy sprite
    will switch from animation sequence A to B and viceversa when bouncing
    vertically: sequence A for incrementing Y, sequence B for decrementing Y
    * `CHANGE_SEQUENCE_HORIZ` and `CHANGE_SEQUENCE_VERT` animations should
    be used separately and never together in the same enemy.

* `BACKGROUND`: defines a background as a rectangle of repeated tiles.
Arguments:
  * `BTILE`: the name of the BTILE which will be repeated
  * `ROW`,`COL`: top-left corner of the rectangle that will be filled with
  btiles
  * `WIDTH`,`HEIGHT`: width and height in char cells of the rectangle to be
  filled
  * `PROBABILITY`: a value in 0-255 which maps to the probability [0..1]
  that each filling btile is generated. Useful for generating randomized
  backgrounds: stars, grass, water, etc.

* `SCREEN_DATA`: optional lines of digraphs characters, enclosed by quotes (").
A text representation of the screen map, with the different btiles
(obstacles and decorations) drawn by 2-char sequences. See
`game_data/map/Screen03.gdata` for an example). Only OBSTACLEs and
DECORATIONs can be drawn with this method. The remaining elements (ITEMs,
HOTZONEs, etc.) must be specified with the previous commands. There must be
GAME_AREA.HEIGHT lines, and the strings must be GAME_AREA.WIDTH * 2
characters long.

* `DEFINE`: define a graph for using it in SCREEN_DATA lines. Arguments:
  * `NAME`: a name for this graph. The BTILEs generated from SCREEN_DATA
  lines are named after it (`<NAME>_<number>`)
  * `DIGRAPH`: 2-char repsesentation of each character cell for the BTILE
  * `BTILE`: the btile name for this graph
  * `TYPE`: OBSTACLE or DECORATION

*Special Notes:*

- The order in which the elements are placed on the screen is the following:

  - If SCREEN_DATA lines exist, SCREEN_DATA elements are generated.  There
    must be exactly GAME_AREA_HEIGHT lines, and each line must be 2 x
    GAME_AREA_WIDTH characters long (not counting the enclosing quotes).

  - Remaining elements are positioned over the previous ones if there are any.

- OBSTACLEs, DECORATIONs and HARMFULs can be animated. This is achieved by
  specifying all of the following arguments, additionally to the regular
  element definition (all delays are specified in 1/50th os a second):

  - `ANIMATION_DELAY`: the delay between animation frames
  - `SEQUENCE_DELAY`: the delay between animation sequence runs (minimum 1:
    if 0, then this is 256 frames, that is ~5 seconds)
  - `SEQUENCE`: the name of the sequence to use for animation. The BTILE
    used for the element must have defined this sequence

- An animated element, and one that an `ENABLE_BTILE` or `DISABLE_BTILE`
  flow action names, must be one of the first 256 btiles of its screen
  (numbered from 0: the `OBSTACLE`, `DECORATION` and `HARMFUL` lines in
  their order, then the `SCREEN_DATA` btiles, then those a `PATCH_SCREEN`
  adds, in the same order): the engine keeps its index in 8 bits.  datagen stops with an error otherwise.

- A screen can have at most 255 asset states: one for the screen itself,
  one for each `ENEMY` and `CRUMB`, and one for each `OBSTACLE`,
  `DECORATION`, `HARMFUL` and `HOTZONE` that has a state
  (`CAN_CHANGE_STATE=1`), counting those a
  `PATCH_SCREEN` adds.  The engine keeps the state index in 8 bits, and
  0xFF means "no state".  datagen stops with an error otherwise.

### Patching automatically generated SCREEN definitions

The MAPGEN tool provided with RAGE1 can be used to automate most of the map
screen definition workflow (see [MAPGEN](MAPGEN.md) document for details on
how to use it).

This tool can generate the SCREEN definitions in the regular directory
(`game_data/map`) and for this reason, a patching mechanism has been
provided which can be used to add some definitions to an already existing screen.
This mechanism allows to have separate SCREEN definitions (which may be
automatically generated by MAPGEN) and custom user modifications in
different files.

The SCREEN configuration patches are also provided in regular GDATA files,
stored in directory `game_data/patches/map`. The syntax for a patch file is
the following:

```
PATCH_SCREEN NAME=AsylumGrass
	ENEMY           NAME=Nurse1       SPRITE=Nurse (...etc.)
	(...)
END_SCREEN
```

For the patch to be applied, a new `PATCH_SCREEN` directive has to be used,
which requires a `NAME=<some_name>` parameter.  Besides this, the elements
that can be included in the patching section are the same ones as indicated
above for a regular `BEGIN_SCREEN` section, but for a `NAME` other than the
screen's own, which is an error (#537).

`SCREEN_DATA` lines in a patch are a grid of their own: exactly
`GAME_AREA_HEIGHT` lines, compiled alone (the screen's own `SCREEN_DATA` is
not compiled again), with the digraphs the screen and the patch `DEFINE`.
Their btiles are added after the screen's btiles and the patch's other
btile lines.

### Generalised PATCH directives (cross-platform overlays)

In addition to `PATCH_SCREEN`, the parser supports the following
generalised `PATCH_*` directives for the other top-level sections
(introduced in Phase A2 of the multiplatform refactor — see
`doc/obsolete/multiplatform-plan/README.md` §5.11 for the design rationale):

- `PATCH_GAME_CONFIG` — enters `GAME_CONFIG` state on the already-loaded
  `$game_config`; every directive is replace-by-key. Use it to surgically
  override individual `GAME_CONFIG` fields (e.g. a per-platform overlay
  that adds a `CPC_COLOR_MAP` without restating the rest
  of the shared config). `TRACKER_SONG`, `SINGLE_USE_BLOB`... add to the
  list, after the original's. `PLATFORM` and `ZX_TARGET` are an error here:
  the Makefiles need the platform before datagen runs (#537).
- `PATCH_BTILE  NAME=<name>` — enters `BTILE` state on the named BTile
  (must already be loaded). The BTile is then compiled again, so the
  output is that of the original block with the patch's lines written
  instead of the ones they replace: a scalar directive (`ROWS`, `FRAMES`...)
  replaces its value; the lines of a list directive (`PIXELS`, `ATTR`,
  `CPC_PNG_DATA`) replace all the original's lines of it; `PNG_DATA`
  replaces the pixels and the attributes (`ATTR` too); a `SEQUENCE`
  replaces the original sequence of its `NAME`, or adds one.
- `PATCH_SPRITE NAME=<name>` — same shape for sprites: `PIXELS` and
  `PNG_DATA` replace the pixels, `MASK` and `PNG_MASK` the mask.
- `PATCH_HERO   NAME=<name>` — same shape for the loaded hero. The hero is
  compiled once, when all the files have been read, so each line of the
  patch gives the output of the same line written in the `HERO` (#537).

All four die with a clear "name not found" (or "not loaded yet") error
if the referenced entity hasn't been loaded yet. Load order is the
existing `Makefile.common` contract: regular files first, then every
file under `game_data/patches/<section>/`. The directories go in the order
of `GDATA_FILES` and `GDATA_PATCHES`, and the files of each one in the order
of the codes of the characters of their names (`$(sort)` of make), which does
not depend on the locale (#541).

The `Makefile.common` `GDATA_PATCHES` glob covers:

```
game_data/patches/map/*.gdata
game_data/patches/flow/*.gdata
game_data/patches/game_config/*.gdata
game_data/patches/btiles/*.gdata
game_data/patches/sprites/*.gdata
game_data/patches/heroes/*.gdata
```

These patch directories are also picked up under per-platform overlay
subtrees (e.g. `cpc6128/game_data/patches/game_config/*.gdata`) thanks
to the sibling-tree overlay copy in `make config` (see
`doc/obsolete/multiplatform-plan/assets.md` Phase A2-1).

Worked example — a per-platform overlay that adds a CPC colour map
without restating the shared `GAME_CONFIG`:

```
// games/<game>/cpc6128/game_data/patches/game_config/cpc_palette.gdata
PATCH_GAME_CONFIG
	CPC_COLOR_MAP	BLACK=0 WHITE=26 RED=6
END_GAME_CONFIG
```

The shared `game_data/game_config/Game.gdata` keeps all the other
`GAME_CONFIG` fields verbatim; only the CPC build sees the colour map.

There is no `PATCH_RULE` and no removal syntax in Phase 1: flow rules
already append via their normal `BEGIN_RULE` blocks, and removal of
list elements is deferred (matches `PATCH_SCREEN`'s existing
constraint).

### HERO data

* This element contains the definitions for the game hero.
* At the moment, only one `HERO` element can be defined per game.

Example `HERO` definition:

```
BEGIN_HERO
        NAME            Jorge
	SPRITE		Jorge
	COLOR		INK_WHITE
        SEQUENCE_UP     JorgeUp
        SEQUENCE_DOWN   JorgeDown
        SEQUENCE_LEFT   JorgeLeft
        SEQUENCE_RIGHT  JorgeRight
        STEADY_FRAMES   LEFT=5 RIGHT=7 UP=8 DOWN=9
        ANIMATION_DELAY 6
        HSTEP           1
        VSTEP           1
        LIVES           NUM_LIVES=3 BTILE=Live
	DAMAGE_MODE	ENEMY_DAMAGE=1 HEALTH_MAX=2 IMMUNITY_PERIOD=100 HEALTH_DISPLAY_FUNCTION=my_hero_display_health
        BULLET          SPRITE=Bullet01 SPRITE_FRAME_UP=0 SPRITE_FRAME_DOWN=1 SPRITE_FRAME_LEFT=2 SPRITE_FRAME_RIGHT=3 DX=3 DY=3 DELAY=0 MAX_BULLETS=4 RELOAD_DELAY=3 INITIALLY_ENABLED=0 WEAPON_ITEM=Knife AUTOFIRE=1 COLOR=INK_YELLOW
END_HERO
```

`HERO` attributes:

* `NAME`: a name for the hero
* `SPRITE`: the sprite to use when moving in each of the four directions. 
  The sprite can also have its own animation sequences.  The names used must
  match previous SPRITE graphic definitions
* `COLOR`: (optional) the colour of the hero sprite, one of the 8 `INK_*`
  Spectrum constants (`INK_BLACK` to `INK_WHITE`), as for an enemy: its ink
  replaces the ink of the cells the hero is drawn in, their paper and
  `BRIGHT` stay.  Without it the hero takes the ink of each cell it walks
  over, and disappears on a cell with the same ink and paper.  On the CPC it
  picks the hero sprite's pen instead (see `CPC_MODE`)
* `SEQUENCE_UP, SEQUENCE_DOWN, SEQUENCE_LEFT, SEQUENCE_RIGHT`: the names of
  the animation sequences that will be used for the four directions.
* `STEADY_FRAMES`: the sprite frame numbers to be used when the hero is in a
  steady position after having moved in a given direction.
* `ANIMATION_DELAY`: delay between hero animation frames, in 1/50s (screen
  frames)
* `HSTEP`, `VSTEP`: movement increments for the hero on each game loop
  cycle.  Can be fractional (e.g.  1.2 ), so this is a coarse measure of the
  movement speed.
* `LIVES`: the hero's lives. Arguments:
  * `NUM_LIVES`: number of lives at the start of the game. It must not be
  greater than `MAX_LIVES`
  * `BTILE`: the BTILE drawn once per life in the `LIVES_AREA`
  * `MAX_LIVES`: (optional) the maximum number of lives, 1-255, defaults to
  255.  `INC_LIVES` never takes the lives above it (nor wraps them past 255)
* `DAMAGE_MODE`: defines advanced configuration for the hero lives system.
  This setting is optional; if it is not specified, the simple schema of N
  lives and "enemy touch kills one life" is implemented.  Arguments:
  * `HEALTH_MAX`: (optional) health counter for each life, defaults to 1
  * `ENEMY_DAMAGE`: (optional) damage inflicted to hero health by 1 enemy
  impact, defaults to 1
  * `IMMUNITY_PERIOD`: (optional) period after an enemy impact during which
  the hero is immune to enemies (in frames - 1/50 s).  Defaults to 0.
  * `HEALTH_DISPLAY_FUNCTION`: (optional) the function to call when the
  health display neeeds to be updated (e.g. when a hit has been received).
  You must provide this function in some file in the `game_src` directory.
  The function must match the prototype `void my_function( void )`.
* `BULLET`: configures firing. Arguments;
  * `SPRITE`: sprite to use for the bullet. Must match a graphic sprite
    definition. Currently it _has_ to be a 1x1 cell sprite.
  * `DX`,`DY`: horizontal and vertical increments for moving bullets, in
    pixels
  * `DELAY`: delay between bullet positions (defines the speed of the
    bullet). In 1/50s (screen frames)
  * `MAX_BULLETS`: maximum number of bullets than can be active at the same
    time
  * `RELOAD_DELAY`: minimum deay between shots, in 1/50s
  * `SPRITE_FRAME_UP`, `SPRITE_FRAME_DOWN`, `SPRITE_FRAME_LEFT`,
  `SPRITE_FRAME_RIGHT`: (optional) sprite frames to use when shooting in
  each direction.  If any of them is not specified, default is 0.  This
  means that if you don't need to have different bullet graphics for
  different directions, just don't specify these and the bullets will all
  use frame 0 of the given sprite
  * `INITIALLY_ENABLED`: (optional) indicates if the hero has the weapon
  active at the beginning of the game (1, the default). If it is 0, a `WEAPON_ITEM`
  directive is needed, see below.
  * `WEAPON_ITEM`: when the weapon is not initially active, indicates which
  of the game Items will be considered the Weapon. The weapon will be
  enabled when the hero grabs this item.
  * `AUTOFIRE`: (optional) when set to 1, the hero shoots bullets as fast as
  allowed by the `RELOAD_DELAY` parameter by just keeping the fire button
  pressed.  If it is 0 or not defined (the default), the user will have to
  release the fire button and press again in order to shoot the next bullet.
  * `COLOR`: (optional) the colour of the bullets, an `INK_*` constant, as
  the hero's `COLOR`

  Shot direction: a bullet travels, horizontally or vertically only, in the
  direction the hero faces: the direction keys last held while it was
  alive, even when an obstacle or the game area border stopped it (down at
  game start and after losing a life, until a direction key is held). When
  those keys are a diagonal, the shot is horizontal, and this is intended:
  holding up+left or down+left shoots left, up+right or down+right shoots
  right, even when an obstacle lets the hero move only vertically. Such a
  shot is exactly a plain left or right shot (same starting point, beside
  the hero and vertically centred on it, `DX` steps, `SPRITE_FRAME_LEFT` or
  `SPRITE_FRAME_RIGHT`).

### GAME_CONFIG data

* This element contains miscelaneous game configuration which is related to
  the game itself, and not to any oher specific elements.

Example `GAME_CONFIG` definition:

```
BEGIN_GAME_CONFIG
        NAME            TestGame
	PLATFORM	zx48
	LOADING_SCREEN	PNG=loadscreen.png WAIT_ANY_KEY=1
	CUSTOM_CHARSET	FILE=character_data.ch8 RANGE=32-90
        SCREEN          INITIAL=1
        DEFAULT_BG_ATTR INK_CYAN | PAPER_BLACK
        SOUND           ENEMY_KILLED=BEEPFX_HIT_3
        SOUND           BULLET_SHOT=BEEPFX_SHOT_2
        SOUND           HERO_DIED=BEEPFX_NOPE
        SOUND           ITEM_GRABBED=BEEPFX_JUMP_2
        SOUND           CONTROLLER_SELECTED=BEEPFX_ITEM_3
        SOUND           GAME_WON=BEEPFX_SELECT_7
        SOUND           GAME_OVER=BEEPFX_JET_BURST
        GAME_FUNCTION   TYPE=MENU NAME=my_menu_screen FILE=my_menu_screen.c CODESET=1
        GAME_AREA       TOP=1 LEFT=1 BOTTOM=21 RIGHT=30
        LIVES_AREA      TOP=23 LEFT=1 BOTTOM=23 RIGHT=10
        INVENTORY_AREA  TOP=23 LEFT=21 BOTTOM=23 RIGHT=30
        DEBUG_AREA      TOP=0 LEFT=1 BOTTOM=0 RIGHT=15
	TITLE_AREA	TOP=23 LEFT=11 BOTTOM=23 RIGHT=20
	BINARY_DATA     FILE=game_data/png/loading_screen.scr SYMBOL=binary_stored_screen COMPRESS=1 CODESET=0
	CRUMB_TYPE	NAME=RedPill BTILE=RedPill ACTION_FUNCTION=redpill_grabbed FILE=crumb_functions.c CODESET=0 REQUIRED_ITEMS=INVENTORY_ITEM_ITEM1
        TRACKER         TYPE=arkos2 IN_GAME_SONG=in_game_song FX_CHANNEL=0 FX_VOLUME=10
        TRACKER_SONG    NAME=menu_song FILE=game_data/music/music1.aks
        TRACKER_SONG    NAME=in_game_song FILE=game_data/music/music2.aks
	TRACKER_FXTABLE	FILE=game_data/music/soundfx.aks
	CUSTOM_STATE_DATA	SIZE=8
        SINGLE_USE_BLOB NAME=dsbuf2 LOAD_ADDRESS=0x6100 ORG_ADDRESS=0xD200 RUN_ADDRESS=0xD212 COMPRESS=1
END_GAME_CONFIG
```

`GAME_CONFIG` attributes:

* `NAME`: the name of the game (Imagine :-)

* `PLATFORM`: the machine the game is built for: `zx48` or `zx128` (ZX
  Spectrum 48K or 128K; `zx128` includes automatic memory banking of
  assets), `cpc464` (Amstrad CPC 464, 64K, no banking; the same build boots
  on a 6128) or `cpc6128` (CPC 6128 with banking, memory map S, #413). Any other value
  is an error. `make build` builds the
  platform of the first `PLATFORM` line in `game_data/game_config/*.gdata`
  (`tools/detect-platform.sh`), it can't be in a `PATCH_GAME_CONFIG`;
  `make build PLATFORM=<platform>` builds another one, if the game has an
  overlay for it (`<game>/<platform>/game_data/`, see below; without one
  the build stops). A game built for a CPC platform must declare its
  platform with `PLATFORM`, not with `ZX_TARGET`. A ZX build (`datagen.pl
  -p zx48` or `-p zx128`) of a game that declares a CPC `PLATFORM` is an
  error. On a CPC platform the
  sprite engine is JSP (`GFX_BACKEND`, JSP by default there), and the
  settings `CPC_MODE`, `CPC_PALETTE`, `CPC_COLOR_MAP`,
  `CPC_FAST_SPRITES`, `CPC_SPRITE_SECOND_PEN`, `CPC_SCREEN_POSITION` and `CPC_ROM_FONT` below apply.
  See [USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), "Building for the Amstrad
  CPC".

  **Per-platform sibling overlay tree** (added in Phase A2 — see
  `doc/obsolete/multiplatform-plan/assets.md`): a game can ship an optional
  `<game>/<platform>/game_data/` and `<game>/<platform>/game_src/`
  subtree alongside the shared `game_data/` and `game_src/`. During
  `make config`, after copying the shared trees into `build/`, the
  per-platform overlay is copied on top (later `cp -r` wins, so shared
  files at the same relative path get shadowed). Combine with the
  generalised `PATCH_*` directives (see the "Generalised PATCH
  directives" section below) for surgical-merge semantics — the
  overlay restates only what changes. The overlay of the platform being
  built is used whether that platform is the declared one or one given with
  `make build PLATFORM=<platform>`; the second case needs the overlay's
  `game_data/` directory, a `game_src/` alone is not enough. The directory
  may be empty: the build then uses the shared `game_data/` as it is. Example:
  `games/minimal_jsp/cpc464/game_data/patches/game_config/cpc464.gdata`
  adds `CPC_MODE 1_MONO` to the ZX game `minimal_jsp`, and the
  `cpc464/game_src/menu_controllers.h` of `games/default_jsp` replaces the
  ZX joystick options of its menu with the CPC ones.

* `ZX_TARGET`: **permanent silent alias** for `PLATFORM`; one of the two is
  mandatory, a game without either is a build error. `ZX_TARGET` accepts `48` or
  `128` and maps internally to `PLATFORM zx48` / `PLATFORM zx128`. Kept
  forever (per cross-platform plan README §5.6) so external games and
  existing tooling that still spell the directive `ZX_TARGET` continue to
  build without any warning. New games should prefer `PLATFORM`.

* `CPC_MODE`: (optional, CPC platforms only) the video mode the game is
  built in on the Amstrad CPC. It selects JSP's mode and the byte format
  datagen gives the BTiles and sprites. A ZX build checks the value (any
  other value fails it) but otherwise ignores it, so it can go in the shared
  `game_data/` or in a CPC overlay. The six values side by side, with their
  memory and demo games: [USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), "CPC video
  modes". Values:
  * `1_MONO`: mode 1 in two colours, drawn from the same 1 bpp
  cells as on the ZX: pen 0 the paper and pen 1 the ink of
  `DEFAULT_BG_ATTR` (with its `BRIGHT`), for the whole screen. With a
  `CPC_PALETTE` (#514; an error before) each sprite is drawn whole in pen 1,
  2 or 3, by its `COLOR` (of the enemy, the hero or its bullets), while the
  BTiles and text stay in pen 1 on pen 0: a one-colour map with sprites of
  up to three colours, as a ZX game with `COLOR MODE=MONO` has, from the same
  1 bpp data. A sprite with no `COLOR` is drawn in pen 1. The pen is that of
  the CPC colour the `COLOR` becomes (`CPC_COLOR_MAP`), or of the nearest
  one, without a warning, as in `1`, but never pen 0's: a `COLOR` with no
  `BRIGHT` becomes one of the darker CPC colours, so map the ones used to
  the palette's (`CPC_COLOR_MAP WHITE=26` for white sprites in a pen of colour 26).
  All the sprites pay for it, those in pen 1 too: JSP's redraw of moving
  sprites takes 8 to 10 % longer, while the program is about 2 KB smaller
  (`external/jsp/doc/CPC-SPEED-OPTIMIZATION.md`, "Coloured MONO sprites").
  Without `CPC_PALETTE` the game is built as it was.
  * `1` (the default; `1_MONO` was, before #403): mode 1 in 4 colours
  (pens 0 to 3 of the palette, `CPC_PALETTE`).
  The same `game_data` as on the ZX is drawn in colour: in each 8x8 cell
  of a BTile the ink pixels take the pen of the cell's ink, and the paper
  pixels the pen of its paper (with `COLOR MODE=MONO`, of
  `GAMEAREA_ATTR`); a sprite is drawn in one pen, the colour that most of
  the enemies using it have, the hero's `COLOR` and the bullets' `COLOR`
  counting as one more enemy each (`DEFAULT_BG_ATTR`'s ink for a sprite
  none of them gives a colour), its clear pixels in pen 0; text in
  `DEFAULT_BG_ATTR`'s ink on its paper, whatever colour the game prints it
  in. Each ZX colour becomes a CPC colour (`CPC_COLOR_MAP`), and each CPC
  colour the pen of the palette nearest to it; when a cell's ink and paper
  are different colours that fall on the same pen, the ink takes the
  nearest other pen, so that the shape shows. Graphics take twice the
  memory of `1_MONO` (16 bytes a cell), and so does the font. For art with
  more than two colours in a cell, see `CPC_PNG_DATA` in BTiles and
  sprites.
  * `1_IMASK`: `1`, with sprites that keep only their graphic bytes (JSP's
  implicit mask, `external/jsp/doc/CPC-IMASK-DESIGN.md`): half the sprite
  data of `1`. Pen 0 is transparent in a sprite: its pixels in pen 0, which
  `1` draws in pen 0 where the mask does not keep the background, show the
  background, and its mask is not used: datagen warns of them in CPC art
  (`CPC_PNG_DATA`, #441, #448), naming the sprite, the frame, how many and
  the first one's row and column in the frame (from 0); not in ZX art,
  whose `MASK` outline is pen 0 by design. JSP's 256-byte mask table moves the
  start of JSP's tables 256 bytes lower (`0xAFB3` on the CPC 464). Everything else is as in `1`, and the settings
  of `1` below (`CPC_PALETTE`, `CPC_COLOR_MAP`, `CPC_PNG_DATA`) apply to
  `1_IMASK` too. `games/default_jsp` uses it on the CPC 464, where `1` does
  not fit (#399).
  * `2`: mode 2, 640x200 pixels in two colours, 80x25 cells (#430). The
  BTiles, sprites and font are the ZX 1 bpp cells as they are, as in
  `1_MONO` (mode 2's byte is the ZX one: 8 pixels, the leftmost in bit 7),
  in pen 0 the paper and pen 1 the ink of `DEFAULT_BG_ATTR` (with its
  `BRIGHT`), for the whole screen. A mode 2 pixel is half as wide as it is
  tall, so ZX art is drawn half as wide as on a ZX: the 32 ZX columns
  take 32 of the 80 cells (256 of the 640 pixels), and a square on the ZX
  is a rectangle twice as tall as it is wide. Art drawn for mode 2 (twice
  as many pixels across for the same width) is the game's own: datagen
  does not stretch it. `CPC_SCREEN_POSITION` places the 32 columns on the
  80 (`LEFT=24` centres them), and a CPC-only game can use all 80.
  `CPC_COLOR_MAP` and `CPC_PNG_DATA` are ignored, and `CPC_PALETTE` fails,
  as in `1_MONO`. JSP's tables take 4,173 bytes more than in `1_MONO`: on the
  CPC 464 they start at `0xA066`, below `load_limit`, and the program
  can grow up to them, to `0xA065`, with the stack below it, at
  `0x0040-0x00FF`, as in every mode (#456, #459, `doc/design/CPC-MEMORY-MAP.md`); on the CPC 6128 they start at `0x2066` and
  leave the dataset buffer `0x0100-0x2065`. `games/minimal_jsp_cpc_mode2`
  uses it.
  * `0`: mode 0, 160x200 pixels in 16 colours, 20x25 cells (#431). Pens 0
  to 15 of the palette (`CPC_PALETTE`). It draws CPC art only: every BTile
  and sprite needs `CPC_PNG_DATA`, and datagen stops, naming the first
  BTile or sprite without it (the ZX `PIXELS`, `MASK` and `ATTR`, when
  given, are read and checked, but not drawn: they may be left out, #440). Each pixel of the art is drawn in the
  pen of its colour, 4 bits a pixel: 32 bytes a cell, twice the memory of
  `1`, and so does the font, in `DEFAULT_BG_ATTR`'s ink on its paper as in
  `1` (`CPC_COLOR_MAP` applies to them). A mode 0 pixel is twice as wide as
  it is tall. The 20 columns are fewer than a ZX screen's 32, so a ZX map
  does not fit: the game's map, areas and positions are its own, 20
  columns wide at most, and a game shared with the ZX gives the CPC ones
  in its CPC overlay (its `map/` files and `GAME_CONFIG` replaced there).
  `CPC_SCREEN_POSITION` can move the game down one row, not right.
  `games/minimal_jsp_cpc_mode0` uses it.
  * `0_IMASK`: `0`, with sprites that keep only their graphic bytes, as
  `1_IMASK` does for `1` (#432): half the sprite data of `0`. Pen 0 is
  transparent in a sprite: its pixels in pen 0 of the palette show the
  background, as its `MASKCOLOR` pixels do, and datagen warns of them as
  in `1_IMASK` (#441). JSP's 256-byte mask table
  moves the start of JSP's tables 256 bytes lower (`0xB7CD` on the CPC 464).
  Everything else is as in `0`: 16 pens, CPC art only, 20 columns, and
  `CPC_PALETTE`, `CPC_COLOR_MAP` and `CPC_PNG_DATA` as there.
  `games/minimal_jsp_cpc_mode0_imask` uses it.

* `CPC_ROM_FONT`: (optional, CPC platforms only, #518) `1` (the default) or
  `0`. The program copies the CPC's own font, characters 33 to 127, from its
  ROM when it starts, and draws text with it. `0` leaves out that code and
  the copy, for a game that needs the memory: the copy is 760 bytes in
  `CPC_MODE 1_MONO` and `2`, 1520 in `1` and `1_IMASK` and 3040 in `0` and
  `0_IMASK`. Then only the characters of `CUSTOM_CHARSET` have a glyph, and
  the others are drawn as a space. A screen `TITLE` with such a character is
  an error. datagen does not know the texts that the game's own code prints
  (`gfx_print_string()`, `gfx_tile_put()` with a character, `debug_out()`):
  check them yourself. A game that draws its text with its own code or
  BTiles loses nothing. A ZX build checks the value but ignores it.

* `ENEMY_FRAME_ON_MOVE`: (optional, #524) `0` (the default) or `1`. With `1`, an
  enemy that moves shows its new animation frame at its next move, and not
  before. The enemies are drawn fewer times, so the game loop is faster. It is
  for every platform.

  An enemy has two independent delays: `ANIMATION_DELAY`, when its frame
  changes, and `SPEED_DELAY`, when it moves. With `0`, each of the two draws
  the enemy again. If they come in different game loops, the enemy is drawn
  twice: with the new frame in the old place, and then in the new place. With
  `1`, the new frame waits and is drawn with the next move. For example, with
  `SPEED_DELAY=3`:

  | Game loop | With `0` | With `1` |
  |---|---|---|
  | 1: the frame changes | drawn | not drawn, the new frame waits |
  | 2: nothing changes | not drawn | not drawn |
  | 3: the enemy moves | drawn | drawn, in the new place with the new frame |

  - A frame shows up to `SPEED_DELAY` - 1 loops late. The frames change at the
    same time as with `0`: only the drawing waits.
  - Use it only if no enemy has a `SPEED_DELAY` longer than its
    `ANIMATION_DELAY`. With a longer `SPEED_DELAY`, several frames can change
    between two moves, and only the last one is seen.
  - An enemy with `SPEED_DELAY=1` moves in every loop, so it gains nothing.
  - If an enemy turns and changes its sequence (`CHANGE_SEQUENCE_HORIZ`,
    `CHANGE_SEQUENCE_VERT`) in the move that would show a waiting frame, that
    frame is never seen: the new sequence starts instead.
  - Enemies that stand still (`DX=0 DY=0`) are not affected: each new frame is
    drawn at once.

* `SCREEN_STORE`: (optional, #530) how the scenery of the screens is stored.
  `BTILE` (the default): the BTILEs, and the list of the ones of each screen.
  `CELLMAP`: a packed grid of cells for each screen, and each different cell of the
  game once, for a game with many screens and many different cells. The screens look
  the same, and nothing else changes in the game's data. Both are for every platform:
  a game for several can have one in its `game_data/` and another in the
  overlay of a platform. [SCREEN-STORE.md](SCREEN-STORE.md) explains how to
  choose. Any other value fails, naming the `.gdata` file and line.

* `BIN_TARGET`: (optional, #532) the kinds of file to make for the platform that is
  built, one or more, separated by commas, e.g. `BIN_TARGET tap,vtdsk,nex`:

  | `PLATFORM` | Targets | Without `BIN_TARGET` |
  |---|---|---|
  | `zx48` | `tap`, `nex` | `tap` |
  | `zx128` | `tap`, `p3dsk`, `vtdsk`, `nex` | `tap` |
  | `cpc464` | `cdt`, `dsk` | `cdt` |
  | `cpc6128` | `dsk`, `cdt` | `dsk` |

  Upper and lower case are the same, and a target given twice counts once. If there is
  more than one line, for example one in `game_data/` and another one in the
  `PATCH_GAME_CONFIG` of an overlay, the last one counts whole; so
  a game for several platforms gives in each overlay the targets of its platform. A
  target of another platform, or none at all, is an error that names the `.gdata` file
  and line. [BIN-TARGETS.md](BIN-TARGETS.md) explains each target and the names of the
  files.

* `SHARED_BTILE_CELLS`: (optional, #516) stores once the BTile cells that several
  datasets use, in a block of memory that is always there, so that the datasets are
  smaller, e.g. `SHARED_BTILE_CELLS ENABLED=1 SIZE=2048`. For the ZX 128K and the
  CPC 6128; the ZX 48K and the CPC 464 ignore it. It has two options:

  - `ENABLED`: `1` for the block, `0` for none, the same as without the line.
  - `SIZE`: (optional, 2048 by default) the most bytes that the block can take, from
    1 to 16384, in decimal or in hexadecimal with `0x`.

  The build works out the addresses. If there is more than one line, for example one in
  `game_data/` and another one in the `PATCH_GAME_CONFIG` of an overlay, the last one
  counts whole. Any other option or value fails, naming the `.gdata` file and line.
  [SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md) explains when it is good.

* `CPC_PALETTE`: (optional, `CPC_MODE 1` and `0`, their `_IMASK` and
  `1_MONO` only) the CPC firmware colours (0 to 26) of pens 0 to 3, 4 numbers
  separated by commas, e.g. `CPC_PALETTE 0,20,6,24`; in `CPC_MODE 0` (#431)
  and `0_IMASK` (#432) the 16 of pens 0 to 15. In `CPC_MODE 1_MONO` (#514)
  the 4 are pen 0, the background, pen 1, the BTiles and text (they replace
  the paper and ink of `DEFAULT_BG_ATTR`), and pens 2 and 3, for sprites,
  which take their pen from their `COLOR` (see `1_MONO` in `CPC_MODE`);
  without it that mode has 2 colours and datagen chooses no palette.
  Pen 0 is the background: the cells nothing is drawn on, and the clear
  pixels of sprites. Without it, datagen chooses the palette: pen 0 the
  paper and pen 1 the ink of `DEFAULT_BG_ATTR`, and pens 2 and 3 (2 to 15
  in `CPC_MODE 0`) the other CPC colours used in most 8x8 cells of the
  BTiles and sprites (ink and paper of each BTile cell, the colour of each
  sprite, the colours of `CPC_PNG_DATA` art; the lower firmware number on
  a tie); a pen left over repeats pen 0. A BTile's cells count once for
  each time it is placed on the screens (its BTiles and `SCREEN_DATA`
  cells, the positions of a `BACKGROUND` times the chance its
  `PROBABILITY` gives each, its `ITEM`s and `CRUMB`s; once if it is placed
  on none, #474), a sprite's once per frame. The palette datagen chose is
  in a comment in `features.h`. A palette
  whose pens are all the same colour gets a warning. Other than 4 or 16
  numbers fails where it is read; 16 in `CPC_MODE 1` or `1_MONO`, or 4 in `CPC_MODE 0`
  (or their `_IMASK`) fails, naming the `.gdata` file and line, wherever `CPC_MODE` is in the
  game config. In `CPC_MODE 2`, whose 2 colours are
  `DEFAULT_BG_ATTR`'s paper and ink, it fails, naming the file and line
  (#441; it was ignored). Ignored on ZX.

* `CPC_COLOR_MAP`: (optional, `CPC_MODE 1`
  and `0`, their `_IMASK`, and `1_MONO` with a `CPC_PALETTE` only; in `0` and `0_IMASK` it decides only the colours of text, the art being
  CPC colours) which CPC firmware colour (0 to 26) each ZX colour becomes:
  `CPC_COLOR_MAP <COLOUR>=<n> [<COLOUR>=<n>...]`, where `<COLOUR>` is `BLACK`,
  `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW` or `WHITE`, or one of them
  with `BRIGHT_` before it for the colour with `BRIGHT` (e.g.
  `CPC_COLOR_MAP RED=6 BRIGHT_RED=15`). There can be several `CPC_COLOR_MAP`
  lines, also in a `PATCH_GAME_CONFIG`; if a colour is in more than one, the
  last counts. The colours not in any line take the CPC colours nearest to the
  ZX ones:

  | ZX colour | FW | with BRIGHT | FW |
  |---|---|---|---|
  | BLACK | 0 | BRIGHT_BLACK | 0 |
  | BLUE | 1 | BRIGHT_BLUE | 2 |
  | RED | 3 | BRIGHT_RED | 6 |
  | MAGENTA | 4 | BRIGHT_MAGENTA | 8 |
  | GREEN | 9 | BRIGHT_GREEN | 18 |
  | CYAN | 10 | BRIGHT_CYAN | 20 |
  | YELLOW | 12 | BRIGHT_YELLOW | 24 |
  | WHITE | 13 | BRIGHT_WHITE | 26 |

  The map decides the palette datagen chooses, and the pen of each ZX
  colour: to draw a ZX colour in a pen of `CPC_PALETTE`, map it to that
  pen's firmware colour. `CPC_MODE 1_MONO` ignores the map, except
  for the pens of sprites with a `CPC_PALETTE`. Ignored on ZX.

* `CPC_FAST_SPRITES`: (optional, `CPC_MODE 1_MONO` only, #521) `1` or `0`
  (the default). With `1`, the sprites that move are drawn in about a third less
  time, in the frames where nothing else changes on the screen. The picture is
  the same, and the game's data and code do not change.

  With `0`, the screen is drawn by cells of 8x8 pixels. A sprite that moves marks
  all the cells of its old and its new place. Then each marked cell is made
  again, the background and the sprites over it, and copied to the screen. This
  is right in all cases, but it does the work of a whole cell also where the
  sprite is only in one or two of its lines.

  With `1`, a sprite that moved does not mark cells. It is drawn over the
  background straight to the screen, in one go, and only the pixel lines of its
  old and new places. Sprites that touch each other (their old and new places
  share cell columns and pixel lines) are first put together in a small buffer,
  and then drawn in one go too: about a fifth less time for two of them.

  This way cannot be used always. It is decided again in each frame, and a sprite
  that cannot be drawn so is drawn by cells, as with `0`. The picture is never
  wrong: that frame only takes longer.

  | In this frame | How the sprites are drawn with `1` |
  |---|---|
  | the hero and an enemy move, apart from each other | the two in the fast way |
  | the hero moves and touches an enemy | the two together, in the fast way |
  | anything else changes a cell, **anywhere on the screen**: a tile, an animated BTILE, a counter, a text, a sprite that appears or disappears (a bullet, an enemy killed) | **all** by cells |
  | a sprite is over a cell that is drawn in front of the sprites (RAGE1 makes none, only game code that calls JSP) | that one by cells |
  | a sprite is partly outside its area | that one by cells |
  | the old and new places of a sprite take more than 8 cells across, or it moved 16 pixels or more | that one by cells |

  If a sprite that has to be drawn by cells touches another one, all the sprites
  that touch another one are drawn by cells in that frame. It is the same if two
  of those are one above the other without touching (in a column of three, the
  first and the last), or if together they are more than 64 lines high in one
  cell column.

  - **When to use it:** when the drawing of sprites is what slows the game loop,
    and the rest of the screen does not change in most frames. For example, a
    room with an enemy or two and the hero walking. In a game of 56 screens for
    the CPC 6128, hero walking and music on, a loop went from 35.0-47.8 ms to
    25.8-41.1 ms in four rooms of 2 and 3 enemies. Measure your own.
  - **When not to use it:** in a game that changes a tile, a counter or a text in
    most frames. It pays the memory and the slower full redraw for almost
    nothing. It also does little for a loop that is slow for another reason.
  - **Memory:** about 1.6 KB of the program, or 2.3 KB with coloured sprites (a
    `CPC_PALETTE`), with the buffer in them, and 3 bytes per sprite.
  - **Full redraw:** drawing the whole screen, as on entering one, takes 21 %
    longer, about 43 ms more: the code that draws cells is made shorter to pay
    for the rest.

  Only code that uses JSP's internals can notice it: its dirty cells and its
  table `jsp_frame_sprites` no longer say what moved
  (`external/jsp/doc/CPC-USAGE.md`, "Lone MONO sprites"). `1` in another
  `CPC_MODE` fails, naming the `.gdata` file and line, wherever `CPC_MODE` is
  in the game config. A ZX build checks the value but ignores it.

* `CPC_SPRITE_SECOND_PEN`: (optional, `CPC_MODE 1_MONO` with a `CPC_PALETTE`
  only) `1` or `0` (the default). With `1` a sprite can have three colours, black
  and two pens, in any pixel: the pen of its `COLOR`, as without it, and the
  second pen, **one for all the sprites of the game**. The mask and the graphic
  of each pixel say which:

  | mask | graphic | the pixel is |
  |---|---|---|
  | set | clear | transparent |
  | clear | clear | pen 0 |
  | clear | set | the pen of the sprite's `COLOR` |
  | set | set | the second pen |

  With one PNG for both, no pixel is of the last kind. Draw a PNG for the
  graphic, with the pixels of the two pens in `FGCOLOR`, and another for the
  mask, with the transparent pixels and those of the second pen in `MASKCOLOR`,
  and name them in `PNG_DATA` and `PNG_MASK`. A sprite that already has pixels
  set in both, which without this setting are drawn in the sprite's pen, changes
  colour.

  The second pen is pen 1, that of the BTiles, at the start. The game's code
  changes it with `jsp_mono_second_pen = <0 to 3>;`. A sprite shows the change
  when it is drawn again: to see it at once in all the sprites of the screen,
  move each one to the place where it is and call `gfx_update()`. It takes about
  0.1 KB of the program, and the sprites 1 to 5 % more time to draw. In another
  `CPC_MODE`, or without a `CPC_PALETTE`, `1` fails, naming the `.gdata` file and
  line. A ZX build checks the value but ignores it.

* `CPC_SCREEN_POSITION`: (optional, CPC platforms only) where the 32x24
  cells of a ZX screen sit on the CPC screen, which has 40x25 cells in mode
  1, 80x25 in mode 2 (`CPC_MODE 2`) and 20x25 in mode 0 (`CPC_MODE 0`).
  Arguments, both optional, default 0:
  * `TOP`: the CPC screen row of the game's row 0, 0 or 1
  * `LEFT`: the CPC screen column of the game's column 0, 0 to 8 (4
  centres a 32-column game); in `CPC_MODE 2` 0 to 48 (24 centres it, #430);
  in `CPC_MODE 0` only 0: its 20 columns are fewer than 32, so the game is
  as wide as the screen (#431)

  All the game's positions (areas, BTiles, sprites, hotzones...) count from
  that cell, and the rest of the CPC screen up and left of it stays blank.
  The game can use the cells right and below its 32x24, up to the CPC
  screen's edge: `40 - LEFT` columns (`80 - LEFT` in mode 2, 20 in mode 0)
  and `25 - TOP` rows. The default is the top left corner. A ZX build ignores it. A value
  out of range, not a number or an unknown argument fails, naming the
  `.gdata` file and line; the range is checked against the game's
  `CPC_MODE` wherever that is in the game config.

  On a CPC platform datagen checks that every `*_AREA` (`GAME_AREA`,
  `LIVES_AREA`, `INVENTORY_AREA`, `DEBUG_AREA`, `TITLE_AREA`) fits there:
  its `TOP` and `BOTTOM` must be `0` to `24 - TOP` and its `LEFT` and
  `RIGHT` `0` to `39 - LEFT` (`79 - LEFT` in mode 2, `19` in mode 0), with `TOP` and `LEFT` those of
  `CPC_SCREEN_POSITION` (0 when not given), wherever it is in the game
  config. An area that does not fit, or a value not given or not a number,
  fails, naming the area, its `.gdata` file and line, and the limit. With
  the default position every area that fits the ZX screen fits.

* `GFX_BACKEND`: (optional) the sprite library used to draw sprites:
  `SP1` or `JSP` (case-insensitive). If not specified, defaults to `SP1`
  on ZX platforms and to `JSP` on CPC platforms (#403, every CPC game
  since #405).
  `SPRITE_ENGINE`, its old name, is still accepted. SP1 is ZX only:
  datagen stops a CPC game that says `SP1` (#391); a ZX game that says it
  needs `GFX_BACKEND JSP` in its CPC overlay.
  See `ADDING-JSP-SPRITES.md` for the JSP backend. SP1 takes sprites from
  the heap; JSP takes them from a fixed pool of `GFX_JSP_MAX_SPRITES`
  sprites, and a JSP game has no heap: one that calls `malloc()` does not
  link (`undefined symbol: __malloc_heap`). Datagen sizes the pool as the
  most enemies on one screen + the hero + `MAX_BULLETS` (the same bound as
  the SP1 heap): the sprites the engine creates always fit, since a screen's
  enemy sprites are freed before the next screen's are created. The JSP build sizes JSP's sprite
  registry (`JSP_SPRITE_REGISTRY_SIZE`, the sprites it draws) to the same
  `GFX_JSP_MAX_SPRITES`, so every sprite of the pool is drawn; the registry
  count is 8-bit, so datagen stops a JSP game that needs more than 255
  sprites. Game code that creates sprites of its own past the pool gets
  none: a debug build (`RAGE1_DEBUG`) stops with `PANIC_SPRITE_IS_NULL`,
  and a release build does not check, so it goes on with a NULL sprite
  and undefined results (garbage on the screen or a crash). See
  `engine/include/rage1/gfx.h` for what else may differ between the
  backends.

* `LOADING_SCREEN`: allows to specify a 256x192 PNG/SCR image which will be used
  as a loading screen. One of `PNG` or `SCR` is mandatory, and only one can
  be specified. The last line counts, whole. On the ZX datagen writes the file
  to `build/generated/loading_screen` for the Makefiles (#537). Arguments:
  * `PNG`: The specified PNG will be converted to ZX format (SCR) and used
  for the SCREEN$ block
  * `SCR`: The specified SCR file (exactly 6912 bytes long) will be used
  as-is for the SCREEN$ block
  * `WAIT_ANY_KEY`: (optional) if set to 1, the game will stop just after
  loading and wait for a keypress (so that the loading screen can be enjoyed
  :-) ). If not set or set to 0, game will start right after loading.
  * `CPC_MODE`: (optional, CPC only, #442) the CPC screen mode of the
  loading screen, 0, 1 or 2; 1 when not given. It is independent of the
  game's own `CPC_MODE`. Ignored on ZX.

  On a CPC platform (#381) the loading screen is a `PNG` of the screen in
  its mode (`CPC_MODE`, #442): 320x200 pixels and at most 4 colours in mode
  1 (the default), 160x200 and 16 colours in mode 0, 640x200 and 2 colours
  in mode 2, each colour read as the nearest CPC firmware colour. Pen 0 is
  the colour most pixels have (and the border), then the others by use; a
  tie goes to the lower firmware colour. Datagen converts it
  (`lib/RAGE/CpcLoadingScreen.pm`, also `tools/png2cpcscr.pl`) into
  `build/generated/loading_screen.scr`, the 16K of the screen at `0xC000`,
  and `loadscreen_inks.inc`, the mode and the inks of its pens (16, 4 or
  2); a PNG of another size or with more colours fails the build. The game
  then starts with a loading screen stage, `GAME` on the disc and the tape
  (`engine/loader-cpc/loadscreen.asm`): it sets the mode and the inks,
  loads the file `SCREEN` into the screen, where it shows as it loads, then
  loads the rest (see USAGE-OVERVIEW, "What the build makes"). The game
  sets its own mode and inks when it starts.
  `WAIT_ANY_KEY` (#436): once everything is loaded, with the loading screen
  still shown, the game waits for a key (any key, joystick included) and
  for its release, then starts: on the CPC 464 the loading screen stage
  waits, on the CPC 6128 the boot stage, after the bank and SUB files (the
  engine does not wait, as it does on ZX). `SCR` (a ZX screen) is ignored
  on the CPC with a warning, and with it `WAIT_ANY_KEY`. A CPC 464 game
  with SUBs cannot have a loading screen yet: datagen fails, saying so
  (#441); a CPC 6128 game can.

* `COLOR`: (optional) specify is the game map is monochrome or has color
  attributes (btiles in monochrome maps are drawn with a single attribute,
  and ocuppy less memory).  If not specified, defaults to full color games. 
  Accepts 3 parameters:
  * `MODE`: can be either `FULL` or `MONO`
  * `GAMEAREA_ATTR`: must be specified when `MODE` is `MONO` to set the
  global attribute used for map tiles. It takes the colour tokens of
  `DEFAULT_BG_ATTR` (below), with no spaces (`GAMEAREA_ATTR=FG_WHITE|BG_BLACK`).
  * `RUNTIME_MONO`: (optional, only with `MODE=FULL`) 0, the default, or 1. With 1 the
  game can choose while it runs between the two looks: all the scenery in one attribute, or
  each cell in its own.

  `MODE` is fixed when the game is built. `RUNTIME_MONO=1` is for a game that wants both, for
  example to let the player choose a colour theme in the menu:

  | Setting | Attributes of the BTILEs | The scenery on the screen |
  |---|---|---|
  | `MODE=MONO GAMEAREA_ATTR=...` | not stored: less memory | all in one attribute |
  | `MODE=FULL` | stored | each cell in its own |
  | `MODE=FULL RUNTIME_MONO=1` | stored | the one or the other, as the game says |

  The game says it with one variable, `game_state.default_mono_attr`:

  ```c
  game_state.default_mono_attr = INK_GREEN | PAPER_BLACK;   // all the scenery in green
  game_state.default_mono_attr = 0;                         // each cell in its own colours
  ```

  - **At the start** it is 0, so a game that does not write it looks as without
    `RUNTIME_MONO`. The engine never changes it, so it stays from one game to the next.
  - **When it is seen:** the variable is read when something is drawn. If the game writes it
    in the menu, the first screen has it already. To change it in the middle of a game, draw
    again after it, with `map_draw_screen( game_state.current_screen_ptr )`,
    `hero_update_lives_display()` if the game has a `LIVES_AREA`, and `inventory_show()` if
    it has an inventory.
  - **What takes the attribute:** all the BTILEs, that is, obstacles, decorations, harmful
    BTILEs, backgrounds, items, crumbs, and those of the inventory and the lives.
  - **What does not:** the empty cells, and the place where a BTILE was taken out
    (`DEFAULT_BG_ATTR`); the text; and the ink of the sprites with `COLOR`, as all the enemies
    (their paper is that of the cells where they are). The hero and the bullets without
    `COLOR` take the whole attribute of those cells.
  - **Black on black** (`INK_BLACK | PAPER_BLACK`) is the value 0, so it cannot be the one for
    all. With `| BRIGHT` it looks the same and is not 0.
  - **Cost:** 6 to 14 bytes of the program, over a `MODE=FULL` game.
  - With `MODE=MONO` it is an error. On the CPC it is accepted and does nothing: there are no
    attributes there, and the colours are changed with the inks.

  [COLOUR-THEMES.md](COLOUR-THEMES.md) explains how to make the themes and their line in the
  menu, also on the CPC, and `games/colour_themes` is a complete example.

* `CUSTOM_CHARSET`: allows to specify a custom character set for the game.
  Arguments:
  * `FILE`: the file with character data, 8 bytes per character.  It is
  usually 768 bytes long (CH8 format, chars 32 to 127; see `RANGE`)
  * `RANGE`: (optional) two integer values seperated by a dash (e.g. 
  32-90).  Restricts the character range that will be replaced by the custom
  character set.  Only the data for the replaced chars will be included in
  the final game, so this is a way for reducing memory usage for the font if
  you are not using all characters in your game texts.  The file's first
  glyph is char 32, so the range must be MIN-MAX with 32 <= MIN <= MAX <=
  255.  A MAX above 127 needs a file longer than 768 bytes: 8 bytes per char
  from 32 to MAX.

* `SCREEN`: screen related settings. Arguments:
  * `INITIAL`: sets the initial screen for the game

* `DEFAULT_BG_ATTR`: default background attributes, defined as OR'ed
  constantes defined in spectrum.h

  `DEFAULT_BG_ATTR` and `COLOR`'s `GAMEAREA_ATTR` also take
  platform-neutral colour tokens (`lib/RAGE/Datagen/ColorTokens.pm`), which
  datagen turns into the ZX constants:
  * `FG_<COLOR>`: the ink, `INK_<COLOR>`
  * `BG_<COLOR>`: the paper, `PAPER_<COLOR>`
  * `FG_BRIGHT_<COLOR>`, `BG_BRIGHT_<COLOR>`: the same, with `BRIGHT`
  (`INK_<COLOR> | BRIGHT`, `PAPER_<COLOR> | BRIGHT`)

  `<COLOR>` is one of `BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`,
  `YELLOW` and `WHITE`. They mix with the ZX spellings, which pass
  unchanged, as do `BRIGHT` and `FLASH`: `FG_WHITE | BG_BLACK | BRIGHT` is
  `INK_WHITE | PAPER_BLACK | BRIGHT`. A token that is not one of these
  (`FG_ORANGE`) is left as it is, and the build fails on it.

* `SOUND`: assigns a sound to a given game event. On the ZX the value is the
  name of one of z88dk's beeper effects, `BEEPFX_*` (z88dk's `sound/bit.h`),
  e.g. `BULLET_SHOT=BEEPFX_SHOT_2`: datagen defines `SOUND_<EVENT>` as that
  value, and the engine plays it with `bit_beepfx()`, which takes a pointer
  to the effect, so a number (`BULLET_SHOT=2`) plays whatever is at that
  address. On the CPC the event plays a built-in AY effect, given by
  `CPC_SOUND_MAP` or by the kind of `BEEPFX_*` effect the value names (see
  `CPC_SOUND_MAP` below). Arguments (events):
  * `ENEMY_KILLED`: hero kills an enemy
  * `BULLET_SHOT`: hero shoots
  * `HERO_DIED`: hero dies
  * `ITEM_GRABBED`: hero grabs an item
  * `CONTROLLER_SELECTED`: controller is selected in main menu
  * `GAME_WON`: game is ended successfully
  * `GAME_OVER`: game is over because lives=0

* `CPC_SOUND_MAP`: (optional, CPC only; ZX builds ignore it) the AY effect a
  `SOUND` event plays on the Amstrad CPC, which has no beeper. Arguments are
  `EVENT=EFFECT` pairs, one or more per line, e.g. `CPC_SOUND_MAP
  GAME_OVER=NOPE BULLET_SHOT=SHOT`. `EFFECT` is one of the built-in effects
  (engine/src/audio_cpc_ay_sfx.c):
  * `SHOT`: a falling tone over noise
  * `HIT`: a short noise burst
  * `BOOM`: a long, low noise burst
  * `JUMP`: a rising tone
  * `ITEM`: a short, high rising tone
  * `BEEP`: a short beep
  * `NOPE`: a falling low tone
  * `ALARM`: a long, slowly falling tone

  A `SOUND` event without a `CPC_SOUND_MAP` entry plays the effect of the kind
  of beeper effect it names: `BEEPFX_SHOT_*` and `BEEPFX_ROBOBLIP` play
  `SHOT`; `BEEPFX_HIT_*`, `BEEPFX_CLANG` and `BEEPFX_DROP_*` `HIT`;
  `BEEPFX_BOOM_*`, `BEEPFX_JET_BURST`, `BEEPFX_POWER_OFF` and
  `BEEPFX_WATER_TAP` `BOOM`; `BEEPFX_JUMP_*`, `BEEPFX_GULP` and `BEEPFX_EAT`
  `JUMP`; `BEEPFX_ITEM_*`, `BEEPFX_PICK`, `BEEPFX_GRAB_*`, `BEEPFX_SCORE`,
  `BEEPFX_YEAH` and `BEEPFX_UH_HUH` `ITEM`; `BEEPFX_NOPE` and `BEEPFX_AWW`
  `NOPE`; `BEEPFX_ALARM_*` `ALARM`; any other value `BEEP`. So a game made
  for the ZX plays sensible effects on the CPC with no `CPC_SOUND_MAP`; give one
  only to change some. It usually goes in a `PATCH_GAME_CONFIG` of the CPC
  overlay:

  ```
  // games/<game>/cpc464/game_data/patches/game_config/cpc_sound.gdata
  PATCH_GAME_CONFIG
	CPC_SOUND_MAP	GAME_OVER=NOPE
  END_GAME_CONFIG
  ```

  On `cpc464`, `SOUND_<EVENT>` is a pointer to the effect; on `cpc6128`
  the effects and their code are in bank 4, with the tracker (#429), and
  `SOUND_<EVENT>` is the number of the effect, its place in the list above
  from 0. The engine's `audio_sfx_beeper_request()` / `audio_sfx_play()`
  (the `PLAY_SOUND` flow action, game code) play it on AY channel C, from
  the 50 Hz interrupt: unlike the beeper, it does not stop the game while it plays,
  and a new effect cuts the one playing. With tracker music, the effect
  takes channel C (and the noise generator, if it uses noise) while it
  plays. Game code that calls z88dk's `bit_beepfx()` directly does not build
  for the CPC: call `audio_sfx_play()` instead (`audio_sfx_beeper_play()`,
  its old name, still works). A `CPC_SOUND_MAP` entry
  for an event with no `SOUND`, or an effect that is not one of the above,
  is an error (on ZX too).

* `GAME_FUNCTION`: defines a special game function. These
  functions must be included in sources under `game_src` directory. All
  these functions take and return no arguments, and must work over the
  global `game_state` variable. Arguments:
  * `TYPE`: the type of function. Possible values:
    * `MENU`: the main menu, must end with the correct controller selected
      (the game starts with `CTRL_TYPE_KEYBOARD` selected, on ZX and CPC,
      so a game with no menu, or a menu that selects nothing, plays with
      the keyboard). It can also be used to redefine the default keys QAOP-SP (see the
      menu function in the example game `default`). To capture a raw key
      scancode in a custom redefine flow, call the input HAL helper
      `input_capture_scancode()` (declared in `rage1/input.h`); it blocks
      until a single key is pressed and returns its backend scancode. On
      ZX its body is not linked into every game: include
      `rage1/input_capture_scancode.h` from exactly one `game_src` file (as
      `games/default/game_src/kbd.c` does). This replaces the former
      per-game `kbd.c` helper `capture_key_scancode()`. Wait for the key's
      release (`input_wait_nokey()`) before capturing the next one, as
      `default` does (#357): otherwise a key still held is captured again,
      which on CPC (no blocking sound effect) is the normal case. The
      controller types are per platform: `CTRL_TYPE_KEYBOARD` everywhere,
      `CTRL_TYPE_KEMPSTON` and `CTRL_TYPE_SINCLAIR1` on ZX only,
      `CTRL_TYPE_JOY1` and `CTRL_TYPE_JOY2` (the CPC's two joysticks) on
      CPC only; a menu that names a type its platform does not have does
      not compile (see "Building for the Amstrad CPC" in
      [USAGE-OVERVIEW.md](USAGE-OVERVIEW.md)).
    * `INTRO`: intro screen, shown just after the menu and before beginning
    gameplay
    * `GAME_END`: this function will run when the game is ended successfully,
    i.e. the hero has completed the game objectives
    * `GAME_OVER`: this runs when the hero has lost all of his/her lives
    without completing the game objectives
    * `USER_INIT`: this function runs once when the game has just finished
    loading. It is a one-time initialization.
    * `USER_GAME_INIT`: this function runs once when a new gameplay is
    started.
    * `USER_GAME_LOOP`: this function runs once in every game loop. Use with
    care, this function can hurt performance badly!
    * `USER_CELLS_LOADED`: only on `zx128` and `cpc6128`, with `SCREEN_STORE CELLMAP`, and not
    in a CODESET. It runs each time that a screen is drawn, once the cells of its
    cell map are in low memory and before they are drawn, and it can change them there:
    for example, on the CPC, to draw in one pen what was in another. The functions to find
    the cells are in `rage1/cell_map.h`. On a machine where the cells are drawn from the
    program (`zx48`, `cpc464`) it is an error. See
    [COLOUR-THEMES.md](COLOUR-THEMES.md#changing-the-cells-of-a-screen).
    * `CUSTOM`: a generic function which will be included in the final
    binary. Mainly used to include it in a specific CODE SET with the
    relevant directive (see below)
  * `NAME`: the function name. Must follow C function naming conventions
  * `FILE`: (optional) the file name where the function is. It is accepted
    but not used: the build compiles the `.c` and `.asm` files in `game_src`,
    and for a function in CODESET N all the files in `game_src/codeset_N`
    (see [CODESET-TIPS.md](CODESET-TIPS.md))
  * `CODESET`: (optional) the codeset where the function must reside. If not
    specified, or we are compiling for 48K model or for `cpc464` (no banks,
    #365), all GAME_FUNCTIONs will go into lowmem area.  The value must be `home` or a valid CODESET number;
    any other value is an error, and so is a gap: the codesets of a game are 0, 1...
    in order, each one with some function or `BINARY_DATA`.  On `cpc6128` the valid numbers are 0 to 2,
    in the banks 5, 6 and 7 (`banking.cpc-banked.codeset_valid_banks` in
    `etc/rage1-config.yml`), and a codeset function must not draw: see
    "CODESETs on the CPC 6128" in [CODESET-DESIGN.md](CODESET-DESIGN.md)

* `GAME_AREA`, `LIVES_AREA`, `INVENTORY_AREA`, `DEBUG_AREA`, `TITLE_AREA`:
definitions for the different screen areas used by the game.  All of then
accept the following aguments:
  * `TOP`, `LEFT`, `BOTTOM`, `RIGHT`: (values are obvious)

  Each area must fit on the screen: on ZX `TOP` and `BOTTOM` must be `0`
  to `23` and `LEFT` and `RIGHT` `0` to `31`; on a CPC platform it must fit
  on the CPC screen from the cell `CPC_SCREEN_POSITION` gives (see there).
  An area that does not fit, or a value not given or not a number, fails,
  naming the area, its `.gdata` file and line, and the limit.

* `BINARY_DATA`: allows to include pieces of binary data from a given file
in your game.  Useful for embedding data that can be generated with external
tools.  More than one instance of `BINARY_DATA` can be specified, for
including different data pieces.  Arguments:
  * `FILE`: mandatory, specifies the file that contains the raw data that
    will be included in the game.
  * `OFFSET` and `SIZE`: optional, both specify the initial offset and size
    in bytes of the binary data that will be extracted from the file.  Ie
    they are not specified, the whole file is included
  * `SYMBOL`: mandatory, it specifies the name of the C symbol that your
    data will be made known as inside the program (that is, the variable
    name).  This symbol is declared as a byte array ( `uint8_t
    my_symbol_name[]` )
  * `CODESET`: optional, if using 128K mode it indicates the CODESET where
    the data will be loaded.  If not specified, the data block will be
    loaded in the home bank, and so it will be available from any function
    in your game.  If it is specified, the data will be available only from
    the functions that live in the same CODESET as the data. If compiling in
    48K mode, this setting is ignored and the data goes into the the main
    codeset.  In both modes the value must be `home` or a valid CODESET
    number, as for `GAME_FUNCTION`; any other value is an error.
  * `COMPRESS`: optional, if set to 1 the data will be stored compressed in
    the generated variable, ready to decompress with one of the ZX0
    decompression functions.

* `CRUMB_TYPE`: defines a new CRUMB type which may later be used in `SCREEN`
  definitions.  Arguments:
  * `NAME`: mandatory, specifies the name of the crumb type
  * `BTILE`: mandatory, specifies the BTILE that will be used to draw crumbs
    of this type
  * `REQUIRED_ITEMS`: (optional) specifies an item (or items) that need to
    be currently owned for the crumb to be grabbed by the player. More than
    one item can be specified by OR'ing values, e.g.
    `INVENTORY_ITEM_ITEM1|INVENTORY_ITEM_ITEM2`
  * `ACTION_FUNCTION`: (optional) specifies an additional function that will
    be called every time a crumb of this type is grabbed by the hero.  The
    function receives as a parameter a pointer to the crumb TYPE's entry in
    the global crumb types table (`&all_crumb_types[ type ]`), a `struct
    crumb_info_s` (see `engine/include/rage1/crumb.h`).  Datagen declares
    it in `game_data.h` as
    `extern void my_function( struct crumb_info_s *c );`
    so it must be defined with that signature.  Useful fields of
    `struct crumb_info_s`: `btile_num` (the BTILE of the crumb type),
    `counter` (how many crumbs of this type have been grabbed in this game,
    already including the current one) and `required_items`.  The function
    gets no information about the crumb instance that was grabbed: it
    cannot tell which crumb (screen, position) the hero walked over.
  * `FILE`: (optional) the file name where the function is.  It is
    accepted but not used: the build compiles the `.c` and `.asm` files in
    `game_src`, and for a function in CODESET N all the files in
    `game_src/codeset_N` (see [CODESET-TIPS.md](CODESET-TIPS.md))
  * `CODESET`: (optional) the codeset where the function must reside.  If
    not specified, or we are compiling for 48K model, it will go into lowmem
    area.  In a codeset, the engine calls it through a home stub generated
    by datagen, which pages the codeset in, passes the `struct crumb_info_s *`
    on and pages the previous bank back.  The value must be `home` or a
    valid CODESET number, as for `GAME_FUNCTION`; any other value is an error

* `TRACKER`: enables a music tracker in your game.  Currently Arkos 2 and
  Vortex trackers are supported, but other trackers can be easily integrated
  (open an issue if you need another one!).  It can be used on a 128K game
  and on a 48K game: a 48K Spectrum plays the music only with an external
  AY interface on the same ports as the 128K's internal AY (0xFFFD and
  0xBFFD).  On 128K the player and the songs are in banked memory; on 48K
  they are resident, in the main binary, so they take that much less free
  memory (`make mem` shows it).  On the Amstrad CPC (`cpc464` and
  `cpc6128`) both trackers play on the CPC's AY, which is driven through
  the 8255 PPI (Vortex2 since #360): on `cpc464` the player and the songs
  are resident, as on 48K; on `cpc6128` they are in bank 4, as on 128K
  (#413, #414).  The CPC AY runs at 1 MHz and the ZX AY at 1.7734 MHz.  The Arkos 2
  player uses note periods for the CPC's clock (see `TRACKER_SONG`); the
  Vortex2 player plays the song's own periods and divides them by 1.7734 when
  it writes them to the AY (#385, #513): notes, slides, vibrato, sample tone
  offsets, noise and hardware envelopes, so Vortex2 songs play at the ZX pitch.
  The CPC's periods are shorter, so rounding can leave one up to 870/period
  cents off (about 12 for a CPC period of 70, 25 for 35).  Arguments:
  * `TYPE`: (optional) currently only `arkos2` value is supported, and
    specified by default
  * `IN_GAME_SONG`: (optional) the song that the engine starts with each game.
    Without it no music starts with the game: rules or custom code can select
    and start a song.  Until then the sound effects of the tracker
    (`TRACKER_PLAY_FX`) are not heard: the player does not run while the
    music is stopped.
    The supplied name must be that of a song defined with a `TRACKER_SONG`
    directive (see below).
  * `FX_CHANNEL`: (optional) channel to be used for sound effects. Only 0,1
    or 2 can be specified. It needs a `TRACKER_FXTABLE`
  * `FX_VOLUME`: (optional) volume to use for sound effects. Range is 0-16
    (low to high), and default value is 16

* `TRACKER_SONG`: specifies a tracker song to be used for the game.  More
  than one song may be included.  Arkos files (`.aks`) can be used directly,
  provided that you configure your Arkos Tracker 2 directory (`tools`, `arkos`,
  `dir` in the game's `rage1-config.yml`) so that RAGE1
  can use the proper conversion tools.  Arguments:
  * `NAME`: the name of the song. It must be a valid C identifier (in short:
  letters, numbers and `_`)
  * `FILE`: the path of the song file
  * `ADDRESS`: (optional, #517) the song is kept packed with ZX0 in its bank
    and unpacked to this address (`0x1E00`, `$1E00` or decimal) when it is
    selected.  Without it nothing changes.  Only for Vortex2 songs (an
    Arkos 2 song only plays at the address where it was assembled) on
    `zx128` and `cpc6128`, and not for the first `TRACKER_SONG`, which the
    engine selects when the program starts, nor for the `IN_GAME_SONG`:
    datagen stops with an error on any of these

  **Packed songs.** A song with `ADDRESS` is unpacked to the memory where the
  datasets are unpacked: from `0x5B00` on `zx128` (its size is
  `BUILD_MAX_DATASET_SIZE` in `build/generated/game_data.h`), and from
  `0x0100` up to JSP's tables on `cpc6128`.  The build stops if a packed song
  is not whole inside it.  It does not check the song against the datasets,
  because what is right depends on when the song plays:
  * In the memory above the largest dataset (the build prints the size of
    each one) a song can play at any time.  With `SCREEN_STORE CELLMAP` the
    last `CELL_MAP_LOW_SIZE` bytes of the buffer
    (`build/generated/game_data.h`) hold the cells of the current screen: the
    song must end below them.  The build does not check it.
  * In the memory of the datasets it can only play while the game is not
    using them: a menu, an ending.  Selecting it destroys the current
    dataset, with the graphics of the current room: do not redraw anything of
    that room (its BTiles, its sprites) afterwards: only what is already on
    screen is still right.  When a game over or ending function starts, the
    hero and the enemies are still to be erased: the next `gfx_update()`
    redraws the cells where they were.  In those functions call
    `gfx_update()` once before selecting the song, or clear the area.  A new
    game loads its dataset again, and the engine stops the music before it
    does.  To go on with the same game, first stop or change the song and
    then call `dataset_activate_force( game_state.active_dataset )` and
    `map_draw_screen( game_state.current_screen_ptr )`, which puts back the
    cells of the cell map and starts the animated BTILEs again.  Do it only
    in a screen without enemies: their sprites are created when the screen is
    entered, and the pointers to them are in the dataset, so they are lost.
    With enemies on the screen, give the song an address above the largest
    dataset, as said above.
  * Two packed songs may share an address: only the selected one is there.

  The player reads the song from that memory, so nothing else may write there
  while the song plays, or between a `tracker_stop()` and the
  `tracker_start()` that continues it: the player would play rubbish, and it
  can crash the game.  Going to a screen of another dataset and
  `dataset_activate()` write there: with a song in the memory of the datasets,
  stop it before.  The engine does that only when a new game starts.  After
  such a write select the song again (or use `tracker_rewind()`): both unpack
  it again, also when it is the current song, and it starts from its beginning
  (a song that is not packed just goes on when it is selected again).

  Unpacking takes a few frames, with the music silent: 3.1 frames for a song
  of 2,835 bytes, measured on `zx128`.  `tracker_select_song()`,
  `tracker_rewind()` and `tracker_start()` one after the other unpack it
  twice; for a packed song leave the rewind out.

  On the Amstrad CPC the same Arkos 2 song plays with the note periods of
  the CPC's 1 MHz PSG clock, so its notes sound as on the ZX; its pitch
  effects (slides, vibrato) are period offsets and come out about 1.77 times
  wider. `tools/ay-music-check.sh <song.asm>` checks a song: the note
  period table of each machine, and the AY register writes of the CPC
  player against the ZX one, frame by frame (under `z88dk-ticks`).

* `TRACKER_FXTABLE`: specifies a tracker sound effects table to be used for
  the game, in Arkos 2 format (`.aks`). Again, make sure you configure
  correctly your Arkos Tracker 2 directory. Arguments:
  * `FILE`: the path of the sound FX file

* `CUSTOM_STATE_DATA`: reserves some data in the `game_state` structure for
  use by custom functions created by the user.  This is useful for passing
  information between code in lowmem and code in codesets, for example.  The
  size of the area to be reserved must be indicated with the mandatory SIZE
  parameter. The reserved area can be accessed via the
  `game_state.custom_data` byte array, and will have a maximum size of
  `CUSTOM_STATE_DATA_SIZE` bytes.

* `SINGLE_USE_BLOB`: load and runs a SUB (Single Use Blob). The SUBs run in
  the order of their lines, those of a `PATCH_GAME_CONFIG` after the others.
  Datagen writes the list to `build/generated/single_use_blobs`, one line per
  SUB, for the Makefiles and `loadertool.pl` (#537). Arguments:
  * `NAME`: (mandatory) a regular RAGE1 identifier used to refer to the SUB.
  * `LOAD_ADDRESS`: (mandatory) indicates where the blob will be loaded in
    the load stage
  * `ORG_ADDRESS`: (optional) indicates where the blob must be located for
    running.  If not specified LOAD_ADDRESS will be used as ORG_ADDRESS.
  * `RUN_ADDRESS`: (optional) indicates the entry point that will be called
    to execute the code.  If not specified, ORG_ADDRESS will be used as
    RUN_ADDRESS.
  * `COMPRESS`: (optional) if 1, the binary will be stored compresses, and
    will be decompressed to ORG_ADDRESS before being run. The data at
    ORG_ADDRESS will be overwritten, so make sure that area is free or
    contains unused data (e.g. an already execuited SUB). Only allowed in
    128K mode.
  * If LOAD_ADDRESS is different from ORG_ADDRESS, the block wil be
    exchanged temporarily from LOAD_ADDRESS to ORG_ADDRESS before running,
    and restored to the original location after it has finished.  See
    [SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md) for an explanation.
  * Addresses can be specified in decimal, or in hex notation, with '0x' or
    '$' prefixes
  * SUBs loaded at addresses below 0xC000 are only allowed in 128K mode. 
    SUBs at that address or above are allowed in both 48K and 128K modes.
  * On the CPC 464 a SUB may be loaded anywhere in `0x1400-0xA67B`, runs
    where it is loaded and cannot be compressed: see "SUBs on the CPC 464"
    in [SINGLE-USE-BLOBS.md](SINGLE-USE-BLOBS.md).

## Internals: per-platform PNG asset dispatcher

PNG-driven BTile and sprite handling (the `PNG_DATA` / `PNG_MASK`
directives above) is routed through a single dispatch seam so that
each platform can plug in its own asset pipeline without having to
edit the surrounding parser logic.

The seam is a single sub in `lib/RAGE/Datagen/PngDispatch.pm`, called
by the `.gdata` parser (`lib/RAGE/Datagen/Parser.pm`) for the `PNG_DATA`
/ `PNG_MASK` of BTiles and sprites:

```perl
dispatch_png_asset_handling( $ctx, $platform, $function_name, @args )
```

* `$ctx` is datagen's state (`RAGE::Datagen::Context`); the dispatcher
  reads the game's `CPC_MODE` and `COLOR` from `$ctx->{game_config}`.
* `$platform` is the value resolved from the `PLATFORM` directive in
  `game_config/Game.gdata` (see the `PLATFORM` and `ZX_TARGET`
  entries above); the parser passes `$ctx->{game_config}->{'platform'}`
  as it is at parse time.
* `$function_name` is the bare name of one of the PNG utility subs
  declared in `lib/RAGE/PNGFileUtils.pm` (`load_png_file`,
  `png_rotate`, `png_hmirror`, `png_vmirror`,
  `map_png_colors_to_zx_colors`, `png_to_pixels_and_attrs`,
  `pick_pixel_data_by_color_from_png`).
* `@args` are forwarded verbatim to the resolved sub.

Dispatch keys:

| Platform pattern | Behaviour |
| --- | --- |
| `/^zx/`  | Routes to the matching `RAGE::PNGFileUtils` sub (current ZX 48 / ZX 128 behaviour). |
| `/^cpc/` | `CPC_MODE 1_MONO`, `1`, `1_IMASK`, `2`, `0` and `0_IMASK`: the same route as ZX, the ZX pixels and attributes; in `1` and `1_IMASK`, `RAGE::AssetBackend` packs them later in the pens of their colours; `0` and `0_IMASK` do not draw them (`CPC_PNG_DATA` only). (`CPC_PNG_DATA` art does not go through this seam.) |
| default  | Hard error: `die "Unknown platform '<name>' in dispatch_png_asset_handling"`. |

Architectural convention (R10, 2026-06-06): **CPC asset conversion is
done in-process** by datagen's `RAGE::AssetBackend` (CPC Mode-1) — it no
longer shells out to cpctelera's `cpct_img2tileset` (that converter, its
`tools/cpc_asset_convert.pl` wrapper, and the `external/cpctelera`
submodule were all removed). New per-platform encoders are *not* added
inside `RAGE::PNGFileUtils`; the platform seam lives in
`lib/RAGE/Datagen/PngDispatch.pm`.

# FLOWGEN

Flowgen was a separate utility for compiling game scripts into code that can
be included in your game.  FLOWGEN functionality has been integrated into
DATAGEN.  The description of the data format and rules below still applies.

Code generated by Flowgen is intended to be run from the check_game_flags()
function which is part of the main game loop.

## Basic design

* All code generated by Flowgen is configured with rules based on the
  pattern WHEN-CHECK-DO

* All rules are assigned to one or more map_screens (from now on, "screens")

* Only the rules for the current screen are executed, for performance
  reasons

* Each screen has its own lists of rules that are executed at different
  moments in the game loop. Think of these lists as "hooks" for each screen
  to be called at certain times.

* For optimizing rule storage, there is a global rule table where each rule
  is defined but with no screen information. Then, each screen has
  several tables of pointers to rules to be executed at each moment. The
  different moments are identified by the WHEN clauses in the rules

* When a new "WHEN" moment is identified (that is: when we identify a new
  condition in the game loop where it would be interesting to execute
  hooks), we should define a new table in the flow_rules element of the
  map_screen_s struct (see below for the places already identified).

* The code at different points in the game loop only activates and
  deactivates game flags

* These game flags are processed and acted upon in check_game_flags()
  function. Most processing must take place here. There may be some reactions
  that may be executed at the place of detection (?)

* Before executing check_game_flags(), the function run_flow_rules() should
  be executed. This function checks and executes the FLOWGEN rules, it is
  the main loop of the scripting engine, and all FLOWGEN code is executed
  here

* A separate field `user_flags`, analogous to `game_flags`, exists in
  `game_state` structure. This user flags can be manipulated through FLOWGEN
  rules

* An additional field `loop_flags` exists in `game_state` structure.  This
  field contains flags for checks that are run during each iteration of the
  game loop, and that must be processed later in the same loop run.  All
  loop flags are reset at the beginning of each run of the game loop, except
  a pending WARP_TO_SCREEN, which survives until check_flow_rules() consumes
  it.  So a warp asked from an `__EVENTS__` rule, or from an ENTER_SCREEN
  rule after a screen switch, takes effect in the next iteration.

* A WARP_TO_SCREEN asked from an EXIT_SCREEN rule redirects the screen
  switch in progress.  The EXIT_SCREEN rules of the screen being left run
  after the warp was asked (by a hotzone, a GAME_LOOP rule, etc.) but
  before the switch, and the action replaces its destination: the game
  goes straight to the EXIT_SCREEN rule's DEST_SCREEN, with its
  DEST_HERO_X/DEST_HERO_Y; an omitted coordinate keeps the hero's current
  one on the screen being left, not the one of the original warp.  The
  original destination is never entered (its ENTER_SCREEN rules do not
  run); the new destination's ENTER_SCREEN rules run as usual.  There is
  still a single switch: the EXIT_SCREEN rules run once and do not run
  again for the redirected switch, so a redirect cannot loop.  If several
  EXIT_SCREEN rules warp, the last WARP_TO_SCREEN executed wins.  Use it to
  send every exit of a screen to one place, or, with a CHECK, to divert
  the hero elsewhere when a condition holds, without touching the
  hotzones.

* FLOWGEN rules can check game flags and loop flags (but can not modify
  them), and can check and modify user flags.

* FLOW VAR IDs are 0-255. VAR values can also be 0-255.

* A special 8-bit Screen Flags state can be checked and set/reset in flow
  rules (see below SCREEN_FLAG_IS_SET/RESET checks and
  SET/RESET_SCREEN_FLAGS actions).  The value to be checked/set/reset is the
  flags mask with the proper bit set to 1.  E.g.  if we are using bit 3 of
  the screen flags to signal something, the value we should use in the rule
  checks/actions would always be 0x08.  Don't think about it being 1 or 0
  for setting or resetting; the state of the bit is checked/set/reset by the
  specific functions themselves.

## Rule design

All rules follow the pattern:

`[WHEN_TO_RUN] [WHAT_TO_CHECK] [ACTION_TO_EXECUTE]`

* WHEN_TO_RUN: the point where the rule is checked and action executed if
check is successful. Options: 
  - [x] ENTER_SCREEN
  - [x] EXIT_SCREEN
  - [x] GAME_LOOP

* WHAT_TO_CHECK: the condition to check. Options:
  - [x] GAME_FLAG_IS_SET <flag>
  - [x] GAME_FLAG_IS_RESET <flag>
  - [x] LOOP_FLAG_IS_SET <flag>
  - [x] LOOP_FLAG_IS_RESET <flag>
  - [x] USER_FLAG_IS_SET <flag>
  - [x] USER_FLAG_IS_RESET <flag>
  - [x] ITEM_IS_OWNED <item_id> - item_id = 2^ITEM_NUMBER (in GDATA file)
  - [x] ITEM_IS_NOT_OWNED <item_id> - item_id = 2^ITEM_NUMBER (in GDATA file)
  - [x] LIVES_EQUAL <value>
  - [x] LIVES_MORE_THAN <value>
  - [x] LIVES_LESS_THAN <value>
  - [x] ENEMIES_ALIVE_EQUAL <value>
  - [x] ENEMIES_ALIVE_MORE_THAN <value>
  - [x] ENEMIES_ALIVE_LESS_THAN <value>
  - [x] ENEMIES_KILLED_EQUAL <value>
  - [x] ENEMIES_KILLED_MORE_THAN <value>
  - [x] ENEMIES_KILLED_LESS_THAN <value>
  - [x] CALL_CUSTOM_FUNCTION NAME=<function_name> [PARAM=<byte_param>] - function prototype: `uint8_t my_custom_check(uint8_t param)`
  - [x] HERO_OVER_HOTZONE <hotzone_name>
  - [x] SCREEN_FLAG_IS_SET <flag>
  - [x] SCREEN_FLAG_IS_RESET <flag>
  - [x] FLOW_VAR_EQUAL VAR_ID=<id> VALUE=<value>
  - [x] FLOW_VAR_MORE_THAN VAR_ID=<id> VALUE=<value>
  - [x] FLOW_VAR_LESS_THAN VAR_ID=<id> VALUE=<value>
  - [x] GAME_TIME_EQUAL <value> - value: seconds since game start
  - [x] GAME_TIME_MORE_THAN <value> - value: seconds since game start
  - [x] GAME_TIME_LESS_THAN <value> - value: seconds since game start
  - [x] GAME_EVENT_HAPPENED <event> - event: one of the `E_*` game events, see GAME-EVENTS.md

* ACTION_TO_EXECUTE:
  - [x] SET_USER_FLAG <flag>
  - [x] RESET_USER_FLAG <flag>
  - [x] INC_LIVES <num_lives> - lives stop at the hero's `MAX_LIVES` (default 255)
  - [x] PLAY_SOUND <fxid> - fxid: a `SOUND_<EVENT>` name, e.g. `PLAY_SOUND SOUND_ITEM_GRABBED`, for an event given a sound with `SOUND` in GAME_CONFIG; it builds on every platform and plays that event's sound (on the CPC its AY effect, see `CPC_SOUND_MAP`). The bit_beepfx ids of z88dk's `<sound/bit.h>` (`BEEPFX_*`) work on the ZX only: on the CPC the build fails with `Undefined identifier 'BEEPFX_...'`
  - [x] CALL_CUSTOM_FUNCTION NAME=<function_name> [PARAM=<byte_param>] - function prototype: `void my_custom_action(uint8_t param)`
  - [x] END_OF_GAME
  - [x] WARP_TO_SCREEN DEST_SCREEN=<screen_name> [DEST_HERO_X=<xxx>] [DEST_HERO_Y=<yyy>]
  - [x] ENABLE_HOTZONE <hotzone_name>
  - [x] DISABLE_HOTZONE <hotzone_name>
  - [x] ENABLE_BTILE <tile_name>
  - [x] DISABLE_BTILE <tile_name>
  - [x] ADD_TO_INVENTORY <item_id> - item_id = 2^ITEM_NUMBER (in GDATA file); if this completes the inventory, F_GAME_GOT_ALL_ITEMS is set, as when the last item is grabbed
  - [x] REMOVE_FROM_INVENTORY <item_id> - item_id = 2^ITEM_NUMBER (in GDATA file)
  - [x] SET_SCREEN_FLAG SCREEN=<screen_name> FLAG=<flag>
  - [x] RESET_SCREEN_FLAG SCREEN=<screen_name> FLAG=<flag>
  - [x] FLOW_VAR_STORE VAR_ID=<id> VALUE=<value>
  - [x] FLOW_VAR_INC VAR_ID=<id>
  - [x] FLOW_VAR_ADD VAR_ID=<id> VALUE=<value>
  - [x] FLOW_VAR_DEC VAR_ID=<id>
  - [x] FLOW_VAR_SUB VAR_ID=<id> VALUE=<value>
  - [x] TRACKER_SELECT_SONG <song_name>
  - [x] TRACKER_MUSIC_STOP
  - [x] TRACKER_MUSIC_START
  - [x] TRACKER_PLAY_FX  <fxid> - The number of the effect in your FX sound track (starts at 1!)
  - [x] HERO_ENABLE_WEAPON
  - [x] HERO_DISABLE_WEAPON
  - [x] ENABLE_ENEMY <enemy_name> - a disabled enemy counts as alive again (and `F_GAME_ALL_ENEMIES_KILLED` is reset); a killed enemy stays dead
  - [x] DISABLE_ENEMY <enemy_name> - the enemy no longer counts as alive; disabling the last alive enemy sets `F_GAME_ALL_ENEMIES_KILLED`, as killing it does
  - [x] CPC_SET_INK PEN=<pen> FW=<colour> - CPC only: pen `<pen>` (0 to 15, or `BORDER` for the border) takes colour `<colour>` from now on: a CPC firmware colour (0 to 26, as in `CPC_PALETTE`) or a colour name of `CPC_COLOR_MAP` (`BLACK`, `BLUE`, `RED`, `MAGENTA`, `GREEN`, `CYAN`, `YELLOW`, `WHITE`, with or without `BRIGHT_`), which becomes the firmware colour the game's `CPC_COLOR_MAP` gives it, or the default one of its table. Everything drawn in that pen changes colour at once. The change lasts until another `CPC_SET_INK` changes the pen again, or until the game ends: then the engine sets the game's own inks and border back (the pens `gfx_init` set at boot: `CPC_PALETTE`, or the ones datagen chose, and a black border), so the game end or game over screen, the menu, the intro and the next game start in them. The pen must be one the game's `CPC_MODE` draws in: 0 or 1 in `1_MONO` and `2`, 0 to 3 in `1`, `1_IMASK` and `1_MONO` with a `CPC_PALETTE` (#514), 0 to 15 in `0` and `0_IMASK`; another fails, naming the file and line (#441). Accepted on ZX, where it does nothing: datagen generates nothing for it (no table entry, and no engine function), and a rule whose only actions were `CPC_SET_INK` is left with none (its checks run, and it does nothing)

A rule may have no CHECK directives, in which case its DO actions will
always be run at proper moment specified in the WHEN directive. This can be
used for e.g. running a custom function on each game loop iteration, or
doing something specific on entering/exiting a screen (e.g. setting an
ULAplus palette, or selecting a specific music track)

## FLOWGEN Gdata file syntax

The data files for FLOWGEN rules are also in GDATA format.

Example FLOWGEN data file:

```
BEGIN_RULE
        SCREEN  Screen01
        WHEN    GAME_LOOP
        CHECK   LOOP_FLAG_IS_SET F_LOOP_ENEMY_HIT
	(...)
        DO      SET_USER_FLAG 0x0001
        DO      INC_LIVES 0x0001
END_RULE
```

Syntax:

* `BEGIN_RULE` and `END_RULE`: start and end of a rule definition

* `SCREEN`: mandatory. Specifies what screen this rule must be run on. If
  the rule is assigned to the special screen `__EVENTS__` then it is
  assigned to the global game events rule table

* `WHEN`: mandatory, except if screen is `__EVENTS__`.  Specifies when this
  rule must be run.  See previous section for valid values.  For
  `GAME_LOOP`: the rule will be checked on every iteration of the game loop,
  so be careful with rules in this table, they may heavily affect game
  performance.  When the rule is assigned to the `__EVENTS__` special name,
  the `WHEN` clause is ignored if present

* `CHECK`: specifies a condition to be checked.  See previous section for
  valid values.  There must be at least one `CHECK` and there may be more
  than one.  All the checks will be run in order and their results ANDed to
  get the final check result. Short circuit evaluation is used here, so put
  first the rules that are more likely to give a false result

* `DO`: specifies an action to be run if all the `CHECK` conditions in this
  rule are true. There must be at least one `DO` and there may be more than
  one. All the actions will be executed in order.

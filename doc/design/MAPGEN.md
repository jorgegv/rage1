# GAME MAP DESIGN WITH MAPGEN TOOL

Map screens in RAGE1 used to be created manually: BTILES were defined
manually from PNG data or text data, and then those BTILES were manually
placed on a grid; this procedure had to be done for each and all of the
screens that form the map of the game.

This is a tedious process, so a new MAPGEN tool and its associated workflow
was designed so that this procedure can be done in a quick and efficient
way, and the most boring stages can be automated.

The tool and workflow support the following functionalities:

- BTILE positioning by copy/paste

- Automatic generation of GDATA files for each of the map screens

- Automatic HOTZONE identification and creation (for screen switching)

- Automatic FLOW rule creation for screen-switching HOTZONEs

## Requirements

- A graphical image editor (e.g.  GIMP) that has the following features:

  - Can show a configurable grid when editing an image; this is quite
  convenient for knowing the character cells that are so important in
  Spectrum graphic design

  - Can read and write PNG files

- A recent version of RAGE1 which includes the new MAPGEN tool, which is
  capable of reading a big PNG file with the whole map and output the
  required GDATA files with some configuration

- The game BTILES that are used to draw the map screens must have been
  already drawn individually and stored in one or more PNG files (several or
  all all tiles can be stored in the same PNG file if desired).  They must
  be aligned to Spectrum character cells (i.e.  8x8 pixel cells).  This
  makes selecting BTILES for copy/paste much easier when you activate the
  8x8 grid.

The present document assumes that the graphical image editor used is GIMP.

## General MAPGEN Workflow

The way of working with GIMP for creating the map can be resumed in the
following points:

- The PNG file(s) where the BTILES are stored are opened in GIMP

- The GIMP grid is activated on all images and set to 8x8-pixel cells

- A big image is created for drawing, and initialized to color black.  This
  image will contain the whole game map.

  - The grid will also be activated on this image

  - On this image, only copy/paste from the other PNG image is allowed.  No
    manual editing is allowed, so that the MAPGEN tool can do its work
    without problems later

  - All copy/paste activity on this image must be strictly aligned to the
    8x8 grid

- The game screens are created by just copying/pasting from the original
  BTILE PNGs into the main map image: go to the PNG, select a BTILE (zoom in
  and use the grid for ensuring the correct tile is copied), copy it and
  then paste it in the main map (also ensuring correct grid alignment)

- This procedure can be done quite fast and can be repeated until the whole
  game map has been drawn.

- Once the map is drawn, the HOTZONEs that allow special events to happen
  when the Hero walks over them can also be drawn on the same map: solid
  rectangles filled in green (or any other special color) shall be used, and
  can be placed anywhere on the map.  If the rectangle covers two different
  screens, the corresponding HOTZONEs will be considered screen-switching
  HOTZONEs.

Finally, the main map will need to be exported to PNG format so that it can
be read by the MAPGEN tool described in the next section.

## MAPGEN Tool

MAPGEN is a tool that uses the main map generated with the workflow
described before, and the PNG files with the BTILES, and generates GDATA
files for all the individual screens in the map, including BTILE and HOTZONE
references, and FLOW rules for screen-switching HOTZONEs.

Some assumptions:

- Screen dimensions and BTILE positioning are specified always in cell
  coords (_not_ pixel coords)

- The game screens are all the same size (R rows x C columns)

- The input data is all in PNG format

Input data:

- PNG file(s) with BTILE graphic data.  Each PNG BTILE file has an
  associated TILEDEF (.tiledef) file which indicates the name, position,
  size and default tile type (OBSTACLE, ITEM, DECORATION, CRUMB, HARMFUL) for each of
  the BTILEs included in a given PNG file.

  TILEDEF files should be very easy to generate by hand when opening the PNG
  file and activating the grid.  A tiledef file is composed of lines with
  the following format, one line per BTILE (example):

  ```
  wall_2x4 2 3 2 4 obstacle
  ```

  The previous line would define a BTILE named `wall_2x4`, which is at row
  2, column 3, is 2 cells wide and 4 cells high, and has a default type of
  `OBSTACLE`.  All cell coordinates are zero-based.

  Comments are allowed, starting with the `#` char and up to the end of the
  line.  Blank lines are ignored.

  MAPGEN looks for a TILEDEF BTILE as a whole on the map only if it has 6
  cells or more: a smaller one would save no memory.  Besides, MAPGEN makes
  a 1x1 BTILE (type OBSTACLE) of each different 8x8 cell of the BTILE PNG
  files, named after the PNG file and the cell position (e.g.
  `test_tiles_r0_cell_r004c005`), and every cell of the map that is not
  empty (only black and the HOTZONE color) and not part of a whole BTILE is
  matched as one of these 1x1 BTILEs.  So a BTILE of fewer than 6 cells
  goes on the map as its separate 1x1 cells.

  Except the DECORATION, ITEM, CRUMB and HARMFUL BTILEs: as 1x1 cells they
  would be obstacles, so MAPGEN looks for these as a whole at any size (e.g.
  a 1x1 crumb or a 2x2 item), and places them with their type.  A 1x1 one
  takes the place of the 1x1 cell of the same graphics.  Only the OBSTACLE
  BTILEs of fewer than 6 cells go on the map as their 1x1 cells.

  With the option `--coalesce-tiny-btiles`, MAPGEN joins the 1x1 cells of
  each screen that are next to each other into bigger rectangular synthetic
  BTILEs, of 6 cells or more, named `synth_<map>_NNNNN` after the map PNG
  file (any character of its name other than letters, digits and `_`
  becomes `_`).

- PNG file with the Main Map, as generated by the previous workflow.  The
  map PNG can optionally have an associated MAPDEF file (.mapdef), which can
  be used to specify metadata for each of the screens defined in the map
  (e.g.  screen name, hero default position, etc.)

- Screen dimensions in rows and columns (R and C values mentioned above)

- Game Area top-left coordinates (in cells): these are needed for correct
  HOTZONE generation, since HOTZONE coordinates are specified relative to
  the full Spectrum screen.

- Width and Height of the Hero sprite (in pixels): these are needed for
  correctly generating screen-switching HOTZONEs, since the hero sprite needs
  to be positioned outside of the destination screen HOTZONE to avoid
  screen-switching loops

Output:

- One GDATA file per screen, inside the `map` directory under the
  `game_data`directory.  Each screen GDATA file contains all BTILES that
  form the screen, HOTZONE definitions (which connect to adjacent screens)
  and positioning data for all items of any type

- One GDATA file per screen, inside the `flow` directory under the
  `game_data` directory, with the needed HOTZONE flow rules needed for
  screen-switching

- One GDATA file per BTILE used on the map, `btiles/auto_<name>.gdata`
  under the `game_data` directory: the whole BTILEs are named after the PNG
  file and their TILEDEF name (e.g. `test_tiles_r0_wall_4x2`), and the 1x1
  and synthetic ones as described above.  No BTILE definitions for the map
  need to be written by hand.

- If the option `--generate-check-map` option was supplied, the tool also
  generates a check-map file: a PNG file with the same dimensions of the
  original Main Map PNG, which contains outlines of all the matched elements
  drawn on their respective positions.  There are different colors for each
  type of element: white (screen outlines), red (btiles), green (hotzones),
  blue (items) and yellow (crumbs).

  The purpose of this file is to visually check that the objects identified
  by the tool (drawn on the check-map) match the Main Map and nothing is
  left unindentified.

- If the option `--auto-hotzones` option was supplied, MAPGEN tries to
  automatically identify the screen-switching HOTZONEs in the map, by
  matching rectangles of background color at the borders between screens
  which overlap both screens (it tries to find "holes" between screens).  It
  then automatically defines screen-switching HOTZONEs.

  The background color and the width of the generated HOTZONEs can be
  specified with additional options (`--auto-hotzone-bgcolor` and
  `--auto-hotzone-width`).  Their default values are black (000000) and 8
  pixels, respectively.

- HOTZONEs drawn on the map are always identified, with or without
  `--auto-hotzones`: they are rectangles of the color given with
  `--hotzone-color` (default: green, 00FF00), of 4x4 pixels or more.
  An area of that color drawn out of the BTILEs that gives no HOTZONE
  because it is smaller is an error.  The pixels of that color in the
  graphics of the BTILEs are not part of any HOTZONE.  A cell of a drawn
  HOTZONE that is equal to a BTILE cell is taken as that BTILE: there is a
  warning for each BTILE on the map with cells filled with that color.

- The colors of `--hotzone-color` and `--auto-hotzone-bgcolor` must be among
  the 15 ZX colors, in capitals or in lower case.

Remarks:

- Only non-empty screens are generated.  Even if the map is MxN screens in
  size, empty screens will not be generated (so no memory is wasted).  A
  HOTZONE drawn on one, or on the border with one, is left out with a
  warning.

## Example MAPGEN Usage

The following section illustrates the workflow previously indicated.

- First, the BTILE files and their associated TILEDEF files must be created.
  BTILEs are stored in one or more PNG files, similar to the following one:

  ![](../manual/img/test-tiles.png)

  The associated TILEDEF file must be named the same as the PNG file but
  with a `.tiledef` extension instead of `.png`, and must be stored in the
  same directory as the BTILE PNG file.

  The TILEDEF file looks like the following example:

  ```
  candy			0 0 2 2 item
  candy_holder		0 2 2 2 decoration
  spot_1			0 4 2 2 decoration
  spot_2			0 6 2 2 decoration
  ball			0 8 2 2 item
  ball_holder		0 10 2 2 decoration
  desk			0 12 4 3 obstacle
  chair_right		0 16 2 2 obstacle
  chair_left		0 18 2 2 obstacle
  truck			2 0 2 2 item
  truck_holder		2 2 2 2 decoration
  shovel			2 4 2 2 item
  shovel_holder		2 6 2 2 decoration
  pencil			2 8 2 2 item
  pencil_holder		2 10 2 2 decoration
  bed			4 0 5 3 obstacle
  wall_1x1        4 5 1 1 obstacle
  wall_2x1        4 5 2 1 obstacle
  wall_1x2        4 5 1 2 obstacle
  wall_2x2        4 5 2 2 obstacle
  wall_4x2        4 5 4 2 obstacle
  ```

- The Main Map will be drawn by copying/pasting 8x8 cells from the BTILEs
  file. All decoration and item btiles can be put on the map, together with
  HOTZONEs.

  When finished, the example Main Map may look like this (HOTZONEs are in
  green color):

  ![](../manual/img/demo-map-3x2-screens-24x16-with-switch-zones.png)

  The optional associated MAPDEF file must be named the same as the PNG file but
  with a `.mapdef` extension instead of `.png`, and must be stored in the
  same directory as the Map PNG file.

  The MAPDEF file looks like the following example:

  ```
  # syntax:
  # <row> <col> <key>=<value> ...
  #
  0 0 name=StartScreen dataset=0 hero.startup_xpos=28 hero.startup_ypos=28 title=The_Start
  0 1 name=Corridor dataset=0 hero.startup_xpos=28 hero.startup_ypos=28 title=The_Corridor
  0 2 name=Dungeon dataset=0 hero.startup_xpos=28 hero.startup_ypos=58 title=The_Dungeon
  1 1 name=Stairs dataset=0 hero.startup_xpos=28 hero.startup_ypos=28 title=The_Stairs
  ```

  Each line gives the row and column of a screen in the map (from 0) and
  then its settings, separated by blanks; keys are case-insensitive.  Blank
  lines and `#` comments are ignored, and a setting without `=` is an error:

  - `name`: the screen name.  A screen with no name is called
    `AutoScreen_<row>_<col>` (e.g. `AutoScreen_001_000`).  Two screens with
    the same name are an error.
  - `title`: the screen `TITLE`, with each `_` turned into a space.
  - any other `key=value` becomes the line `KEY value` of the screen, e.g.
    `dataset=0` gives `DATASET 0`.
  - keys with a dot are grouped into one line: `hero.startup_xpos=28
    hero.startup_ypos=28` gives `HERO STARTUP_XPOS=28 STARTUP_YPOS=28`.

- The MAPGEN tool will be used to generate the GDATA files. A command line
  similar to the following one will be used, from the RAGE1 directory (it
  is a single command):

  ```
  tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
      --game-data-dir new_game_data \
      --generate-check-map \
      --game-area-top 0 --game-area-left 0 \
      --hero-sprite-width 16 --hero-sprite-height 16 \
      games/mapgen/game_data/png/test-tiles.png \
      games/mapgen/game_data/png/demo-map-3x2-screens-24x16-with-switch-zones.png
  ```

  This will generate the following output (`...` stands for lines left out
  here):

  ```
  Checking input files...
  -- Map PNG: games/mapgen/game_data/png/demo-map-3x2-screens-24x16-with-switch-zones.png
  -- BTile PNG: games/mapgen/game_data/png/test-tiles.png
  Loading BTILEs...
  -- Generating BTILE data...
  -- File games/mapgen/game_data/png/test-tiles.png: read 784 BTILEs
  -- Sorting BTILEs...
  -- Total candidate BTILEs defined: 588
  Processing Main Map...
  -- Loaded Main Map: 576x256 pixels, 32 rows x 72 columns (8x8 cells)
  -- Main Map has 2 rows of 3 screens each
  -- Screen metadata loaded from MAPDEF file
  Identifying BTILEs in Main Map...
  -- Screen (0,0): matched 15 BTILEs, 48 tiny 1x1 BTILEs
  -- Screen (0,1): matched 6 BTILEs, 71 tiny 1x1 BTILEs
  -- Screen (0,2): matched 6 BTILEs, 56 tiny 1x1 BTILEs
  -- Screen (1,0): matched 8 BTILEs, 66 tiny 1x1 BTILEs
  -- Screen (1,1): matched 7 BTILEs, 76 tiny 1x1 BTILEs
  -- Screen (1,2): matched 13 BTILEs, 106 tiny 1x1 BTILEs
  Scanning HOTZONEs...
  -- Identified 7 global HOTZONEs
  -- 6 HOTZONEs were split between screens
  -- 13 HOTZONEs were identified
  Generating Check-Map file...
  -- Check-Map file new_game_data/check/demo-map-3x2-screens-24x16-with-switch-zones-check-map.png was created
  Generating Screen GDATA files...
  -- File new_game_data/map/AutoScreen_001_000.gdata for screen 'AutoScreen_001_000' was created
  -- File new_game_data/map/AutoScreen_001_002.gdata for screen 'AutoScreen_001_002' was created
  -- File new_game_data/map/Corridor.gdata for screen 'Corridor' was created
  -- File new_game_data/map/Dungeon.gdata for screen 'Dungeon' was created
  -- File new_game_data/map/Stairs.gdata for screen 'Stairs' was created
  -- File new_game_data/map/StartScreen.gdata for screen 'StartScreen' was created
  Generating BTile GDATA files...
  -- File new_game_data/btiles/auto_test_tiles_r0_cell_r000c016.gdata for BTILE 'test_tiles_r0_cell_r000c016' was created
  ...
  -- File new_game_data/btiles/auto_test_tiles_r0_candy.gdata for BTILE 'test_tiles_r0_candy' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_candy_holder.gdata for BTILE 'test_tiles_r0_candy_holder' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_spot_1.gdata for BTILE 'test_tiles_r0_spot_1' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_desk.gdata for BTILE 'test_tiles_r0_desk' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_truck.gdata for BTILE 'test_tiles_r0_truck' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_truck_holder.gdata for BTILE 'test_tiles_r0_truck_holder' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_shovel.gdata for BTILE 'test_tiles_r0_shovel' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_shovel_holder.gdata for BTILE 'test_tiles_r0_shovel_holder' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_bed.gdata for BTILE 'test_tiles_r0_bed' was created
  -- File new_game_data/btiles/auto_test_tiles_r0_wall_4x2.gdata for BTILE 'test_tiles_r0_wall_4x2' was created
  Generating Flow GDATA files...
  -- File new_game_data/flow/AutoScreen_001_000.gdata: for screen 'AutoScreen_001_000' was created
  -- File new_game_data/flow/AutoScreen_001_002.gdata: for screen 'AutoScreen_001_002' was created
  -- File new_game_data/flow/Corridor.gdata: for screen 'Corridor' was created
  -- File new_game_data/flow/Dungeon.gdata: for screen 'Dungeon' was created
  -- File new_game_data/flow/Stairs.gdata: for screen 'Stairs' was created
  -- File new_game_data/flow/StartScreen.gdata: for screen 'StartScreen' was created
  MAPGEN Execution successful!
  ```

  Each screen has its count of whole BTILEs and of 1x1 cells.

- Since the `--generate-check-map` option was supplied, MAPGEN generates a
  check-map file like the following:

  ![](../manual/img/demo-map-3x2-screens-24x16-with-switch-zones-check-map.png)

  The check-map can be compared to the original Main Map PNG to verify that
  all BTILEs, ITEMs and HOTZONEs have been correctly identified.

- Alternatively, the Main Map may not have screen-switching HOTZONEs drawn,
  and instead rely on MAPGEN's hability to identify them automatically. 
  Here is the alternative version of the Main Map without screen-switching
  HOTZONEs:

  ![](../manual/img/demo-map-3x2-screens-24x16.png)

- MAPGEN should be invoked with the additional `--auto-hotzones` option, and
  then, the following check-map would be generated:

  ![](../manual/img/demo-map-3x2-screens-24x16-check-map.png)

  As it can be seen, the tool has successfully identified the needed
  screen-switching HOTZONEs, which were previously specified manually.

After the successful execution of MAPGEN, the generated GDATA files can be
added to your game project and compiled in the usual way.  The screens and
their switching automations should have been defined for you and the hero
should be able to move freely inside the map, with screen switches happening
automatically as needed.

Hopefully, the process of editing a _big_ map has been quite simplified, and
now you just need to take care of the special zones of your game, since the
main map is automatically generated.

Now you can continue adding features to your game!

## Fully working example

If you just want to test a demo map with a simple test game, you can just
follow this simple steps:

- The `INITIAL` setting on the `SCREEN` line of
  `games/mapgen/game_data/game_config/Game.gdata` must be `StartScreen` (the
  starting screen defined in the demo map `.mapdef` file); it already is

- Run the following commands in the base directory of the RAGE1
distribution:

```
cd games/mapgen

# optional, a demo of BTILEGEN: this creates definitions for the test btiles
# (the game does not need them: mapgen writes the BTILEs the map uses)
../../tools/btilegen.pl game_data/png/test-tiles.png > game_data/btiles/autobtiles.gdata

# this analyzes the map and creates all the needed map data, BTILEs included
../../tools/mapgen.pl --screen-cols 24 --screen-rows 16 \
	--game-data-dir game_data --game-area-top 1 --game-area-left 1 \
	--hero-sprite-width 16 --hero-sprite-height 16 --auto-hotzones \
	--generate-check-map \
	game_data/png/test-tiles.png \
	game_data/png/demo-map-3x2-screens-24x16.png

# go home and build
cd ../..
make  build target_game=games/mapgen
```

At this point the test game has been compiled with the demo map and the file
`game-zx48.tap` has been generated (`make build-mapgen` runs these same
BTILEGEN, MAPGEN and build steps).  You can just run `make run` to execute the TAP file in
JNext (or `make run-fuse` in FUSE) to test it.

No BTILE definitions have to be written or generated for the map: MAPGEN
writes the ones it uses (`btiles/auto_*.gdata`).
[BTILEGEN](BTILEGEN.md) is a separate tool, which writes a BTILE definition
for each line of a TILEDEF file; `make build-mapgen` runs it only as a
demo, and the game does not need its output (`btiles/autobtiles.gdata`).

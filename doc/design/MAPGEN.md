# GAME MAP DESIGN WITH MAPGEN TOOL

MAPGEN (`tools/mapgen.pl`) makes the screens of a game from a picture of the whole map. How to use
it is in the [manual](../manual/15-MAPGEN.md): the images, the format of the
[TILEDEF](../manual/15-MAPGEN.md#the-tiledef-file) and
[MAPDEF](../manual/15-MAPGEN.md#the-mapdef-file) files, the
[hotzones](../manual/15-MAPGEN.md#step-3-the-doors), the
[options](../manual/15-MAPGEN.md#step-4-run-mapgen), the
[check map](../manual/15-MAPGEN.md#step-5-look-at-the-check-map) and the
[files that it writes](../manual/15-MAPGEN.md#what-mapgen-writes).
[MAPGEN-DESIGN.md](MAPGEN-DESIGN.md) says how it works inside. This document has the reasons, and
the details that the manual leaves out.

## Why

Map screens in RAGE1 used to be created manually: BTILES were defined from PNG data or text data,
and then placed on a grid, one line for each, in all of the screens of the map. This is tedious.
With MAPGEN, a BTILE is positioned by copy/paste in an image editor, and the GDATA files of the
screens, the HOTZONEs between them and the FLOW rules that switch from one to the other are written
by the tool, as many times as the map changes.

That is why nothing else can be drawn on the map, and all must be aligned to the 8x8 grid: MAPGEN
only recognises cells that are equal to those of the BTILE files.

## Details

- MAPGEN looks for an OBSTACLE as a whole on the map only if it has 6 cells or more: a smaller one
  would save no memory. Smaller ones go on the map as their separate 1x1 cells. As 1x1 cells are
  obstacles, a DECORATION, ITEM, CRUMB or HARMFUL would lose its type that way, so MAPGEN looks for
  these as a whole at any size. A 1x1 one takes the place of the 1x1 cell of the same graphics.

- For the same reason `--coalesce-tiny-btiles` only joins 1x1 cells into BTILEs of 6 cells or more.
  They are named `synth_<map>_NNNNN` after the map PNG file (any character of its name other than
  letters, digits and `_` becomes `_`).

- The keys of a MAPDEF file can be written in capitals or in lower case. MAPGEN only knows `name`
  and `title`: it copies any other one to the screen as it is, so new SCREEN settings need no change
  in the tool.

- MAPGEN does not know the machine: one map can be for several. So its limits are those of the largest
  screen, 80x25 cells (CPC mode 2), and datagen checks the `GAME_AREA` of each machine. The sizes are in
  the [manual](../manual/15-MAPGEN.md#the-size-of-the-screens).

- The place of the game area is an option because the positions of the BTILEs and the HOTZONEs of a
  SCREEN are relative to the whole screen of the machine, ZX or CPC, not to the game area. The size of
  the hero is another one because he must be put outside of the HOTZONE of the screen where he arrives,
  or he would go back at once.

- The automatic HOTZONEs are looked for in the cells of the obstacles, not in the pixels of the map. The
  hero goes through at any position where 5 pixels of him are over the HOTZONE (`COLLISION_TOLERANCE`, in
  `engine/src/collision.c`), and keeps his position along the border. So for each position, MAPGEN checks
  if he can reach the border there, and if he can appear at the other side without an obstacle or HARMFUL
  BTILE below him. The HOTZONE of each side is as long as the hole, or shorter if it would fire in a
  position where he cannot appear. In a hole smaller than twice the hero less 9 pixels, no HOTZONE fires in
  all the good positions and in no bad one, so there is a warning.

- With `--cpc-colors`, two cells are the same one if the 64 pixels have the same CPC colours, and the
  BTILEs are written with CPC_PNG_DATA. The art of a BTILE always comes from a tileset, never from the
  map: so the rotated and mirrored graphics must be in a tileset, as CPC_PNG_DATA cannot rotate nor
  mirror, and `--coalesce-tiny-btiles` cannot be used. A cell drawn only in the hotzone colour and black that is
  a rotated or mirrored cell of a tileset is an error, not a hotzone.

- Empty screens are not written, so no memory is wasted on them.

## Example

`games/mapgen` is a game whose map is made by MAPGEN. In the RAGE1 directory, `make build-mapgen` runs
BTILEGEN and MAPGEN in the directory of the game, and builds it; the commands are in the `Makefile`.
The game does not need [BTILEGEN](BTILEGEN.md): it is run only as a demo, and its output
(`btiles/autobtiles.gdata`) is not used by the map.

# MEMORY BUILD TIPS

You can mangle the RAGE1 memory layout for the 128K games to a certain
amount, mainly by moving around the INT table and stack, which are
approximately in the middle of the memory map.

You can move the INT table and stack by setting `iv_table_addr`,
`isr_vector_byte`, `isr_vector_address` and `base_code_address` in the
`interrupts`, `zx128` section of your game's own `rage1-config.yml` (see
[USAGE-OVERVIEW.md](USAGE-OVERVIEW.md), "Changing the engine configuration
for one game"; the defaults are in RAGE1's `etc/rage1-config.yml`).  The
four values go together, by the rules in [MEMORY-MAP.md](MEMORY-MAP.md),
which also has an example: `iv_table_addr` alone is not enough, and the
build stops if they do not match.  Follow also these guidelines:

- The INT table can NEVER be stored below address 0x8000. This is the
  absolute minimum value you can set in `iv_table_addr`

- Uncompressed datasets are stored during the game at address 0x5B00, and
  above it a bit of space is also needed for the sprites used in the
  dataset, just beloe thw INT table.  So if you move the INT table up in
  memory, you can have bigger DATASETs.

- Bigger uncompressed DATASETs mean there are more possibilities of sharing
  tiles between the screens belonging to each DATASET, but take care: the
  _compressed_ datasets must fit into the upper memory banks (they are
  stored there and decompressed in realtime to 0x5B00 during the game).

- Also you need to take into account the code that is running in lowmem.

- In general, use the `make mem` target after a successful build to get a
  detailed memory map, and see if you can move things from one place to
  another and where the free space is.

- If the datasets do not fit in the memory banks, or in the buffer at 0x5B00,
  try the other way to store the screens before you move anything: it is one
  line, `SCREEN_STORE`, and both of them can be measured with `make mem`. See
  [SCREEN-STORE.md](SCREEN-STORE.md).

- If the datasets have many tiles in common, another line,
  `SHARED_BTILE_CELLS ENABLED=1 SIZE=2048`, stores them only once, in the free
  memory above the program. See [SHARED-BTILE-CELLS.md](SHARED-BTILE-CELLS.md).

- When you have a big game and your memory banks are almost full, it's a bit
  of a trial and error process until you find the optimal layout of your
  game's assets.

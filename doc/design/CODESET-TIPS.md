# CODESET TIPS

- For custom game functions which reside in low memory, just drop them in
  `game_src` directory, and define them in the GAME_CONFIG section.

- If you want to put custom game functions in a CODESET, you must do the
  following:
  - Drop the source files for CODESET N into the `game_src/codeset_N`
    directory (e.g. `game_src/codeset_0/user_functions.c` in the `blobs`
    test game).  All the files in that directory go into the CODESET.  A
    `game_src/codeset_N` directory that no GAME_FUNCTION, CRUMB_TYPE or
    BINARY_DATA puts in CODESET N is not compiled.
  - Define each function in the GAME_CONFIG section with a GAME_FUNCTION
    line with the CODESET parameter, e.g. `GAME_FUNCTION TYPE=USER_INIT
    NAME=my_user_init FILE=user_functions.c CODESET=0` (see `GAME_FUNCTION`
    in [the manual](../manual/12-GAME-FUNCTIONS.md)).
  - No low memory stub is needed: datagen generates the calls to the
    function.  In 128K mode they go through `codeset_call_function`, which
    switches to the CODESET bank.

- In 48K mode CODESETs are not used: datagen moves the files in
  `game_src/codeset_N` into `game_src`, so they are compiled into the main
  program and the functions are called directly.  A file in
  `game_src/codeset_N` must not have the same name as a file in `game_src`,
  or datagen stops with an error.  CODESET code reaches home data through
  `all_codeset_assets` as in 128K mode: datagen generates that structure in
  home memory, pointing at the home data, so the same source builds and
  runs on both targets (see CODESET-DESIGN.md).

- See [CODESET-DESIGN.md](CODESET-DESIGN.md) for the restrictions on CODESET
  code and how CODESET functions are called.

# tests/datagen — datagen.pl unit and behavioural regression tests

Unit tests of the `RAGE::` modules of datagen, which build nothing. `make
test-tools` runs them with the rest of tier T (`tests/tools/`):

- `cpcgfx_pack.t` — the packing of CPC pixels, `RAGE::CPCGfx`, against bytes
  written by hand.
- `cpcgfx_sprite_compat.t` — the same bytes as JSP's `gfxgen.pl`.
- `png_dispatch.t` — the PNG dispatcher, `RAGE::Datagen::PngDispatch`.

End-to-end tests, which no make target runs (they build a game in `build/` and
write into `games/` while they run; T-datagen-20 checks `PATCH_GAME_CONFIG` in
tier T). They exercise individual `datagen.pl` mechanisms by
dropping transient fixture files into an existing test game, running
`make build-<game>`, and asserting properties of the generated headers
or final TAP.

Each of them is self-contained: it creates its own fixtures, runs a real
build, asserts, then cleans up the fixtures on exit (including on
failure, via `trap cleanup EXIT`).

- `test_patch_game_config.sh` — A2-5. Asserts that
  `PATCH_GAME_CONFIG` with a `CPC_COLOR_MAP`-only override
  builds cleanly, leaves non-patched shared fields verbatim
  (LIVES_AREA, etc.), and parses the CPC directive without error
  (dropped on ZX as expected; consumed by CPC builds in Phase A5+).
  See `doc/obsolete/multiplatform-plan/README.md` §5.11 and
  `doc/obsolete/multiplatform-plan/assets.md` §1.4 / Phase A2.

Run a single test:

    perl tests/datagen/png_dispatch.t
    bash tests/datagen/test_patch_game_config.sh

Tier I (`tests/integration/`) covers visual /
screenshot-level regressions. This directory covers datagen-internal
behaviour that doesn't show up at the screenshot level.

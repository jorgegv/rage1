# Historical experiments

Prototypes, proof-of-concept programs and measurement reports made while
developing RAGE1. They are kept for reference only: they are not tests, no
build or test target uses them, and they are not maintained (some have
hard-coded host paths or refer to engine files that no longer exist).

Most of them lived in `tests/` until #133 (task 10 of `doc/testing/TEST-PLAN.md`),
which moved them here; the test suite is in `tests/` (see `tests/README.md`).

| Path | What it is |
|---|---|
| `arkos/` | Arkos Tracker 2 player proof of concept: Disark conversion, and the check that the player assembles to the same bytes with RASM, PASMO and z80asm |
| `banked_data/`, `easy-banking/` | Small programs trying z88dk 128K banking for data and code |
| `banked_engine_migration/` | Memory reports taken while moving engine code to banked memory |
| `cbd_compress/` | Cell Bytes Deduplication (btile data dedupe) prototypes; see `doc/design/BTILE-DATA-DEDUPE.md`. Its `.dmp` cells are reused by T-btile-01 as `tests/tools/fixtures/btile/<game>.cells` |
| `code_size_opt/` | Memory reports of code size optimisation steps |
| `dataset_bank_optimizer/` | Dataset-to-bank packing prototype; its dataset sizes are reused by T-banktool-03 as `tests/tools/fixtures/banktool/dataset-sizes.txt` |
| `dataset_optimizer/` | Build error logs from dataset optimisation work |
| `forced_org_data/` | Data placed at a forced ORG address with z88dk |
| `local_var_unoptimization/` | Reports of local-variable and calling convention optimisations (lowmem and banked code) |
| `test1.c`, `test2.c`, `beeptest.c`, `textbox.c` | Early engine test programs (their make targets were removed in #133) |
| `layout/`, `szxdata/` | Program that printed the `game_state` field offsets through the ZX Printer (in Fuse), and the SZX-dump script made from them for `default`; superseded by `tests/lib/offsets.c` (compile-time offsets). They were at the top level until #133 |
| `fx.c` | Plays the z88dk beeper effects |
| `test_attr_extract.pl`, `test.png` | PNG attribute/pixel extraction check; repeated by T-png-01, which has a copy of the image as `tests/tools/fixtures/png/test.png` |

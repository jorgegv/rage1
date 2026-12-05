# #129 paused by owner (2026-12-05 09:26)

## Done
- Read rules.md, TEST-PLAN.md §1-§4, §10 (D-01), §12 task 6.
- Read Makefile.common, Makefile-48, Makefile-128, zpragma-*.inc, mmap.inc,
  etc/rage1-config.yml, engine/src/memory.c, engine/src/interrupts.c.
- One build: `LANG=C make build target_game=games/minimal` (48K SP1), rc=0.
  Log: ~/tmp/gh129-minimal.log. Warnings seen: btile.c:176 and :182
  "warning 110", map.c:71 "warning 85" (matches the plan's initial allowlist).
- Inspected main.map: section `__<name>_head/_tail` symbols are present
  (e.g. `__CODE_head = $5F00`, `__bss_*`), and SP1 config constants
  (`SP1V_ATTRBUFFER = $D1FF`, ...) usable for B-06/B-07.

## Not done (nothing written yet; no code in this branch)
- tests/lib/buildcheck.pl (B-05, B-06, B-07, B-08, B-22) and
  tests/build/warnings.allow + B-02 log check.
- Builds of minimal_jsp, default, default_jsp; broken-input fixtures;
  `make all-test-builds`.

## Open findings to resolve on resume
- external/jsp submodule is NOT initialized in this worktree: JSP builds
  will fail until it is (needs a decision: `git submodule update --init`
  fetches from the network, or reuse the main checkout's module).
- 48K IV table addresses (0xD000 / 0xE000) are hard-coded in
  engine/src/interrupts.c, not in rage1-config.yml; derivable only from
  REGISTER_SP in zpragma-48*.inc or `__register_sp` in main.map (to check).
- Still to locate: where SP1 data start (0xD1ED) and JSP data start
  (0xE840) appear in the map files.

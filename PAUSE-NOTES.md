# #127 paused by owner (2026-12-05)

## Done (analysis only, no code written)
- Read rules.md, TEST-PLAN.md §1-§3, §5.6, §12, Appendix A; JNEXT script language docs.
- Built games/minimal (48K, RAGE1_DEBUG=1) in this worktree: OK (build artifacts are gitignored).
- Findings from that build:
  - main.map line format: `NAME = $ADDR ; addr|const, public|local, , module, section, file:line`.
  - `_service_interrupt` (IM2_DEFINE_ISR wrapper) is in engine/src/interrupts.c.lis; `reti` (ed4d)
    is at +10 from the label (0x3e -> 0x48), matching Appendix A.
  - code_compiler functions are `_name` symbols with section `code_compiler`; locals are `l_*`;
    `__code_compiler_tail` exists in main.map.
  - JNEXT filter bounds and `var` initial values accept expressions with `@sym` and earlier vars.
  - rt_reset_game must mirror game_loop.c: map_exit_screen(cur), game_state_reset_initial(),
    hero_update_lives_display / HERO_HEALTH_DISPLAY_FUNCTION / inventory_show (feature-guarded),
    tracker_select_song(TRACKER_IN_GAME_SONG)+tracker_rewind()+tracker_start(); include
    rage1/memory.h so 128K banked trampolines (banked_function_defs.h) apply.

## Planned design (not implemented)
- tests/lib/rt/rt.c, rt.h: magic port 0xCAFF, line mode; `CASE <id> PASS` /
  `CASE <id> FAIL check=<n> got=<x> want=<y> fails=<k>` (decimal); `EV <code> <arg>`.
- tests/lib/offsets.c: `const uint16_t OFF_* = offsetof(...)` with BUILD_FEATURE guards; compiled
  right after a build via the Makefile `%.o: %.c` rule (copy to build/, `make -f Makefile-<48|128>
  build/offsets.o`) so flags match; jdspp.pl parses `_OFF_*:` + defw from the .lis into `var`s.
- tests/lib/jdspp.pl: @@banked:/@@codeset<N>:/@@opt:, function ranges, ISR RETI offset from
  listing, #include (scenario dir, then SHARED=), plus T-lib-03 in tests/tools/ with fixtures from
  real 48K/128K SP1/JSP builds.

## Left
- Everything above, the JNEXT rt proof (48K minimal + one 128K game), T-lib-03,
  `LANG=C make all-test-builds`, plan edits for any deviation.

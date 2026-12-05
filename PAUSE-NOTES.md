# #125 (tests/lib/jnext.sh) paused by the owner, 2026-12-05 09:26

## Done
- Read rules.md and TEST-PLAN.md §1-§3, §5.6, §9, §12 and Appendix A.
- Built games/minimal in this worktree (`LANG=C make build target_game=games/minimal`, exit 0;
  untracked artifacts only: game.tap, main.map). Symbols found in main.map: `_run_main_game_loop`
  $7635, `_check_flow_rules` $74E8, `_interrupt_enable_periodic_isr_tasks` $7A60, `_main` $7AC0.
- No code written. Nothing committed except this note.

## Verified on JNEXT 1.5.1 (scratch dir ~/tmp/gh125-scratch, per-run JNEXT_CONFIG_DIR, card hard link, --sdcard-readonly)
- Missing card: exit 0, log has `could not extract ... will not boot` lines; stderr empty with --log-file.
- `--magic-port 0xCAFF --magic-port-mode line`: a script `out 0xCAFF <byte>` goes through the magic
  port (line lands on raw stderr, no prefix) and logs `MUTATE port out 0xCAFF = 0x45 by 2`.
- Input MUTATE formats: `MUTATE key matrix [5,4] pressed|released at the next frame edge by 2`,
  `MUTATE joystick left = 0x010 by 2`, `MUTATE key pulse [1,0] for 2 frames, queued by 2`.
- Script log line format: `[hh:mm:ss.mmm] [debugger] [info] [jds F:10 C:6150160] <msg> [client 2]`.
- `jnext --version` prints a log line then `jnext 1.5.1` (take the last `^jnext ` line).
- Default card on this host: ~/.jnext/sdcard/cspect-next-1gb-fixed.img (no jnext-sdcard.img).

## Interface split with #124 (from the main session)
- testlib.sh (#124) owns all parsing and verdicts on run artifacts: CASE/EV extraction from run.log
  and magic.out, log fail-safes, missing-card lines, MUTATE check. API:
  `tl_account <variant> <target> <jnext-exit-status|-> <run-dir> [extra CASE files...]`.
- jnext.sh (#125) only: binary and SD-card discovery/validation, per-run JNEXT_CONFIG_DIR and card
  hard link, frame bound, wall-clock timeout, running JNEXT, writing run.log, magic.out and other
  artifacts into the run dir, returning JNEXT's raw exit status (124 on timeout).

## Planned design (not yet written)
- `tests/lib/jnext.sh --out DIR --machine 48k|128k --tap F --map F --script F --frames N [-- extra args]`;
  env JNEXT, JNEXT_SD_CARD, JNEXT_VERSION (mismatch -> WARNING line), JNEXT_TIMEOUT.
- Exit: JNEXT's raw status; 124 timeout; 2 = setup error (JNEXT never starts; a script never returns 2).
- DIR gets run.log, magic.out, jnext.out (binary+version, card, command, exit), test-main.map
  (map copy, name differs from the tape), jnext/ (config dir; card hard link removed on exit,
  fallback to the card path if `ln` fails across filesystems). CI must never upload jnext/.
- Self-check: tests/tools/lib-jnext.t with a fake jnext in tests/tools/fixtures/jnext/.
- Told impl-124 this interface (second message supersedes the first, which had parsing in jnext.sh).

## Left
- Write jnext.sh and the self-check; edit §3.4 / task 2 of TEST-PLAN.md to record the split and
  what "magic port check" means; smoke runs on minimal (reach `run_main_game_loop` -> 0; frame
  bound -> 3; missing symbol -> 1); `LANG=C make all-test-builds`; independent review; commit.

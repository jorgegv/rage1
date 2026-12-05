# #124 pause notes (2026-12-05)

Paused by the owner before any code was written. This commit adds only this file.

## Done
- Read rules.md and TEST-PLAN.md §1–§3, §5, §9, §11–§13, plus Appendix A, and issues #124/#125/#127.
- Agreed the split with the coordinator (accepted and relayed to #125). testlib.sh owns
  CASE/EV extraction from run.log/magic.out/extra files, the log fail-safes (SCRIPT ERROR always
  fails; ASSERT FAILED/SCRIPT STOP fail the run on exit 0), the missing-card lines and the MUTATE
  check (input allowed; `MUTATE reg HL` only right after a `SRAND ` line; anything with MUTATES=1).
  API: `tl_account <variant> <target> <exit|-> <run-dir> [extra CASE files...]`.
  jnext.sh (#125) does no parsing. It writes run.log, magic.out, jnext.out, test-main.map and
  jnext/ into `--out DIR`, and returns JNEXT's raw exit status (124 = timeout, 2 = setup error).

## Left (planned design, nothing implemented)
- tests/lib/testlib.sh: tl_conf_load (validates targets, PRIMARY within VARIANTS, CASES_<v>,
  XFAIL `key:#digits`, FRAMES, MUTATES), tl_conf_pairs, tl_conf_cases (`@t1,t2` suffix),
  tl_xfail_issue (keys C, C@V, C@T, C@V@T; tier B IDs `B-nn@game` match by equality),
  tl_case_lines, tl_log_problems, tl_account (always returns 0; sets counters), tl_summary.
- tests/Makefile, included at the end of the top Makefile: test, test-full, test-build,
  test-tools (prove -r tests/tools; fail on "TODO passed"), test-units, test-integration,
  test-perf, test-update-refs (ONLY required). A missing runner prints NOT IMPLEMENTED and
  exits 1. Pin JNEXT_VERSION=1.5.1 and export it.
- tests/tools/T-lib-01.t (Perl) with scenario fixtures under tests/tools/fixtures/lib-01/
  (~29 scenarios, one per verdict/rule in §3.3 and the T-lib-01 row), plus conf-parsing tests.
- tests/README.md; add `tests/results/` to .gitignore; edit TEST-PLAN.md task 1/2 text and
  §3.3 for the accounting side of the split.
- Verify: T-lib-01 via `make test-tools`, `LANG=C make all-test-builds`, independent review.
- Reply to impl-125: its corrected interface (raw status, no parsing) matches the split.

## Verified
Nothing. No code exists yet.

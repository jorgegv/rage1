# tests/lib/testlib.sh - shared helpers of the RAGE1 test runners
#
# test.conf parsing and per-case result accounting, as specified in
# doc/testing/TEST-PLAN.md §3.2 (test.conf), §3.3 (accounting) and §3.4 (run
# log checks). Source it from a bash script that runs with `set -euo pipefail`.
#
# Typical runner:
#
#   . tests/lib/testlib.sh
#   tl_conf_load tests/units/<prog>/test.conf
#   while read -r variant target; do
#       ... build ...
#       status=0; tests/lib/jnext.sh --out "$dir" ... || status=$?
#       tl_account "$variant" "$target" "$status" "$dir" [extra CASE files...]
#   done < <(tl_conf_pairs "$FULL")
#   tl_summary
#
# (the loop must not run in a subshell, e.g. after a pipe, or the counters
# are lost)

TL_TARGETS="48:sp1 48:jsp 128:sp1 128:jsp"

TL_N_PASS=0
TL_N_FAIL=0
TL_N_XFAIL=0
TL_N_XPASS=0
TL_N_MISSING=0
TL_N_SKIP=0
TL_N_ERROR=0
TL_RUNS_OK=0
TL_RUNS_FAILED=0
TL_LAST_RUN=""

tl_err() {
    echo "ERROR: $*" >&2
}

# tl_shard
# With SHARD=<i>/<n> in the environment (i from 1), true for one call in n:
# the runner calls it once per build and skips it if false, so n runs with
# SHARD=1/n to n/n share out the builds (test-full.yaml). Without SHARD, true.
TL_SHARD_K=0
if [ -n "${SHARD:-}" ] && { ! [[ "$SHARD" =~ ^([1-9][0-9]*)/([1-9][0-9]*)$ ]] || [ "${BASH_REMATCH[1]}" -gt "${BASH_REMATCH[2]}" ]; }; then
    tl_err "SHARD must be <i>/<n>, i from 1 to n: '$SHARD'"
    exit 1
fi
tl_shard() {
    [ -n "${SHARD:-}" ] || return 0
    TL_SHARD_K=$((TL_SHARD_K + 1))
    [ $(((TL_SHARD_K - 1) % ${SHARD#*/} + 1)) -eq "${SHARD%/*}" ]
}

# tl_conf_load <test.conf>
# Sources a test.conf and validates it. Keys: VARIANTS, PRIMARY, CASES_<variant>,
# XFAIL, FRAMES, MUTATES, POSTCHECK, AUDIO_LOG, JNEXT_ARGS (tier U); CASES, GAME,
# RELEASE, SHARED (tier I, no variants). Returns 1 with a message on any error.
tl_conf_load() {
    local conf="$1" v e var id t rc=0
    local -A tl_vt=()

    for v in $(compgen -v CASES_ || true); do unset "$v"; done
    unset VARIANTS PRIMARY CASES XFAIL FRAMES MUTATES POSTCHECK AUDIO_LOG JNEXT_ARGS GAME RELEASE SHARED

    if [ ! -f "$conf" ]; then tl_err "$conf: no such file"; return 1; fi
    # shellcheck source=/dev/null
    . "$conf"

    VARIANTS=${VARIANTS-}
    PRIMARY=${PRIMARY-}
    XFAIL=${XFAIL-}
    FRAMES=${FRAMES-}
    MUTATES=${MUTATES:-0}
    POSTCHECK=${POSTCHECK-}
    AUDIO_LOG=${AUDIO_LOG:-0}
    JNEXT_ARGS=${JNEXT_ARGS-}

    if [ -n "$FRAMES" ] && ! [[ "$FRAMES" =~ ^[1-9][0-9]*$ ]]; then
        tl_err "$conf: FRAMES must be a positive integer: '$FRAMES'"; rc=1
    fi
    if [ "$MUTATES" != 0 ] && [ "$MUTATES" != 1 ]; then
        tl_err "$conf: MUTATES must be 0 or 1: '$MUTATES'"; rc=1
    fi
    if [ "$AUDIO_LOG" != 0 ] && [ "$AUDIO_LOG" != 1 ]; then
        tl_err "$conf: AUDIO_LOG must be 0 or 1: '$AUDIO_LOG'"; rc=1
    fi

    for e in $VARIANTS; do
        v=${e%%@*}
        if [ "$v" = "$e" ] || [ -z "${e#*@}" ] || ! [[ "$v" =~ ^[A-Za-z0-9_]+$ ]]; then
            tl_err "$conf: VARIANTS entry is not <variant>@<target>[,<target>...]: '$e'"; rc=1; continue
        fi
        if [ -n "${tl_vt[$v]-}" ]; then tl_err "$conf: variant '$v' listed twice in VARIANTS"; rc=1; fi
        tl_vt[$v]=",${e#*@},"
        for t in ${tl_vt[$v]//,/ }; do
            if ! [[ " $TL_TARGETS " == *" $t "* ]]; then tl_err "$conf: unknown target '$t' in '$e'"; rc=1; fi
        done
        var="CASES_$v"
        if [ -z "${!var+set}" ]; then tl_err "$conf: variant '$v' has no $var"; rc=1; fi
    done

    for e in $PRIMARY; do
        v=${e%%@*}
        if [ "$v" = "$e" ] || [ -z "${e#*@}" ] || [ -z "${tl_vt[$v]-}" ]; then
            tl_err "$conf: PRIMARY entry '$e' names no variant of VARIANTS"; rc=1; continue
        fi
        for t in $(echo "${e#*@}" | tr ',' ' '); do
            if [[ "${tl_vt[$v]}" != *",$t,"* ]]; then
                tl_err "$conf: PRIMARY entry '$e': target '$t' is not one of variant '$v' in VARIANTS"; rc=1
            fi
        done
    done

    for var in CASES $(compgen -v CASES_ || true); do
        for e in ${!var-}; do
            id=${e%%@*}
            if [ "$id" != "$e" ]; then
                if [ -z "${e#*@}" ]; then tl_err "$conf: $var: empty target list in '$e'"; rc=1; fi
                for t in $(echo "${e#*@}" | tr ',' ' '); do
                    if ! [[ " $TL_TARGETS " == *" $t "* ]]; then tl_err "$conf: $var: unknown target '$t' in '$e'"; rc=1; fi
                done
            fi
        done
    done

    for e in $XFAIL; do
        if ! [[ "$e" =~ ^[^:#@][^[:space:]]*:(#[0-9]+|D-[0-9]+)$ ]]; then
            tl_err "$conf: XFAIL entry is not <case>[@<variant>][@<target>]:#<issue> (or :D-<nn>): '$e'"; rc=1
        fi
    done

    return $rc
}

# tl_conf_pairs [full]
# Prints the "<variant> <target>" pairs to run: PRIMARY, or every pair of
# VARIANTS when the argument is 1.
tl_conf_pairs() {
    local list e t
    if [ "${1:-0}" = 1 ]; then list=$VARIANTS; else list=$PRIMARY; fi
    for e in $list; do
        for t in $(echo "${e#*@}" | tr ',' ' '); do
            echo "${e%%@*} $t"
        done
    done
}

# tl_conf_cases <variant> <target>
# Prints the case IDs the run must report: CASES_<variant> (CASES when the
# variant is empty), keeping a case with a @<target>[,<target>...] suffix only
# on those targets.
tl_conf_cases() {
    local var=CASES e
    if [ -n "$1" ]; then var="CASES_$1"; fi
    for e in ${!var-}; do
        if [ "${e%%@*}" = "$e" ]; then
            echo "$e"
        elif [[ ",${e#*@}," == *",$2,"* ]]; then
            echo "${e%%@*}"
        fi
    done
}

# tl_xfail_issue <case> <variant> <target>
# If the case is XFAIL-listed for this variant and target, prints its issue
# ("#nnn", or "D-nn" for a plan defect not filed yet) and returns 0. Keys: <case>, <case>@<variant>, <case>@<target>,
# <case>@<variant>@<target>.
tl_xfail_issue() {
    local c="$1" v="$2" t="$3" e key
    for e in ${XFAIL-}; do
        key=${e%:*}
        if [ "$key" = "$c" ] ||
           { [ -n "$v" ] && [ "$key" = "$c@$v" ]; } ||
           { [ -n "$t" ] && [ "$key" = "$c@$t" ]; } ||
           { [ -n "$v" ] && [ -n "$t" ] && [ "$key" = "$c@$v@$t" ]; }; then
            echo "${e##*:}"
            return 0
        fi
    done
    return 1
}

# tl_tag_lines <tag> <file>...  (internal)
tl_tag_lines() {
    local tag="$1" f
    shift
    for f in "$@"; do
        [ -f "$f" ] || continue
        sed -E 's/^.*\[jds F:[0-9]+ C:[0-9]+\] //; s/ \[client [0-9]+\]$//; s/\r$//' "$f" |
            grep -E "^$tag( |\$)" || true
    done
}

# tl_case_lines <file>...
# Prints the CASE lines of the given files (run.log, magic.out, build check,
# scrcmp.pl and POSTCHECK output), with JNEXT's log prefix
# ("[...] [jds F:n C:n] ") and " [client N]" suffix stripped.
tl_case_lines() {
    tl_tag_lines CASE "$@"
}

# tl_ev_lines <file>...
# Prints the EV lines (game-event trace, §3.5/§3.8) of the given files
# (magic.out: rt_event; run.log: script EV lines), stripped like
# tl_case_lines. They are not accounted: POSTCHECK compares them with a
# reference trace.
tl_ev_lines() {
    tl_tag_lines EV "$@"
}

# tl_pos_extract <run.log> <dir>
# Writes <dir>/<name>.pos for every "POS <name> BEGIN" ... "POS END" block of
# the script log (§3.8, tests/lib/capture.jds): its ENGINE, SPR and BTILE
# lines, stripped like tl_case_lines (other lines logged meanwhile are left
# out). Returns 1, with a message, on a block that is not closed or a stray
# "POS END".
tl_pos_extract() {
    [ -f "$1" ] || return 0
    sed -E 's/^.*\[jds F:[0-9]+ C:[0-9]+\] //; s/ \[client [0-9]+\]$//; s/\r$//' "$1" |
        awk -v dir="$2" '
            /^POS [^ \/]+ BEGIN$/ {
                if (name != "") { print "tl_pos_extract: POS block " name " not closed" > "/dev/stderr"; bad = 1; close(f) }
                name = $2; f = dir "/" name ".pos"; printf "" > f; next
            }
            /^POS END$/ {
                if (name == "") { print "tl_pos_extract: POS END without POS BEGIN" > "/dev/stderr"; bad = 1 }
                else close(f)
                name = ""; next
            }
            name != "" && /^(ENGINE|SPR|BTILE) / { print > f }
            END {
                if (name != "") { print "tl_pos_extract: POS block " name " not closed" > "/dev/stderr"; bad = 1 }
                exit bad
            }'
}

# tl_log_problems <run.log> <jnext exit status> <MUTATES>
# Prints one line per run.log problem that fails the run (§3.3, §3.4):
# SCRIPT ERROR (always); missing-card lines (always); ASSERT FAILED or
# SCRIPT STOP with exit status 0; a MUTATE line other than input, or a
# "MUTATE reg HL" not directly after a "SRAND " log line (unless MUTATES=1).
tl_log_problems() {
    [ -f "$1" ] || return 0
    awk -v st="$2" -v mut="$3" '
        {
            msg = $0
            sub(/^.*\[jds F:[0-9]+ C:[0-9]+\] /, "", msg)
            sub(/ \[client [0-9]+\]$/, "", msg)
        }
        /SCRIPT ERROR/                          { print "script error: " $0 }
        /will not boot|could not extract/       { print "SD card problem: " $0 }
        st == "0" && /ASSERT FAILED|SCRIPT STOP/ { print "exit 0 despite: " $0 }
        mut != "1" && / MUTATE / {
            m = $0
            sub(/^.* MUTATE /, "", m)
            if (!(m ~ /^(key matrix|key pulse|joystick) / || (m ~ /^reg HL / && prev ~ /^SRAND /)))
                print "forbidden MUTATE: " $0
        }
        { prev = msg }
    ' "$1"
}

# tl_verdict <VERDICT> <case> <label> [details]  (internal)
tl_verdict() {
    local verdict="$1" id="$2" label="$3" detail="${4-}"
    printf '%-7s %s [%s]%s\n' "$verdict" "$id" "$label" "${detail:+ $detail}"
    case "$verdict" in
        PASS)    TL_N_PASS=$((TL_N_PASS + 1)) ;;
        FAIL)    TL_N_FAIL=$((TL_N_FAIL + 1)) ;;
        XFAIL)   TL_N_XFAIL=$((TL_N_XFAIL + 1)) ;;
        XPASS)   TL_N_XPASS=$((TL_N_XPASS + 1)) ;;
        MISSING) TL_N_MISSING=$((TL_N_MISSING + 1)) ;;
        SKIP)    TL_N_SKIP=$((TL_N_SKIP + 1)) ;;
        *)       TL_N_ERROR=$((TL_N_ERROR + 1)) ;;
    esac
}

# tl_account <variant> <target> <status> <run-dir> [extra CASE files...]
# Accounts one run (one variant@target; tier I and tier B pass an empty
# variant and target) against the loaded test.conf. <status> is JNEXT's raw
# exit status as returned by jnext.sh, or "-" when no emulator run took place
# (failed build, tier B). Reads <run-dir>/run.log and <run-dir>/magic.out if
# they exist. Prints one line per case, then "RUN <label> PASS|XFAIL|FAIL"
# (preceded by a PROBLEM line per reason the run failed), updates the
# counters for tl_summary and sets TL_LAST_RUN. Always returns 0.
tl_account() {
    local v="$1" t="$2" status="$3" dir="$4"
    shift 4
    local label line id verdict detail issue n_bad=0 all_xfail=1 n_unrep_xfail=0 alone=1 exception=0
    local n_runtime=0 n_skip=0 failed=0
    local -a order=() problems=()
    local -A rep=() det=() count=() listed=()

    if [ -n "$v" ]; then label="$v@$t"; else label=$(basename "$dir"); fi

    # reported cases, in order of appearance
    while IFS= read -r line; do
        read -r _ id verdict detail <<<"$line" || true
        id=${id-}; verdict=${verdict-}; detail=${detail-}
        if [ -z "$id" ]; then
            problems+=("malformed CASE line: '$line'"); continue
        fi
        if [ -z "${count[$id]-}" ]; then order+=("$id"); count[$id]=0; fi
        count[$id]=$((count[$id] + 1))
        rep[$id]=$verdict
        det[$id]=$detail
    done < <(if [ "$status" != - ]; then tl_case_lines "$dir/run.log" "$dir/magic.out"; fi; tl_case_lines "$@")

    while IFS= read -r id; do
        [ -n "$id" ] && listed[$id]=1
    done < <(tl_conf_cases "$v" "$t")

    # exit status 3: XFAIL exception (§3.3) for the runtime cases (not B-nn)
    # that did not pass (reported FAIL, or listed and unreported); it also
    # needs an unreported XFAIL case (the one whose defect plausibly stopped
    # the run), or a variant whose runtime cases are all XFAIL-listed (an
    # "alone" variant, where the stop can hide nothing else): in a mixed
    # variant, a stop after every XFAIL case has reported is not explained
    if [ "$status" = 3 ]; then
        for id in "${!listed[@]}"; do
            [[ "$id" == B-* ]] && continue
            tl_xfail_issue "$id" "$v" "$t" >/dev/null || alone=0
        done
        for id in "${!listed[@]}" "${order[@]}"; do
            [[ "$id" == B-* ]] && continue
            if [ -z "${rep[$id]-}" ] || [ "${rep[$id]}" = FAIL ]; then
                n_bad=$((n_bad + 1))
                if tl_xfail_issue "$id" "$v" "$t" >/dev/null; then
                    [ -n "${rep[$id]-}" ] || n_unrep_xfail=$((n_unrep_xfail + 1))
                else
                    all_xfail=0
                fi
            fi
        done
    fi

    if [ "$status" != - ]; then
        while IFS= read -r line; do
            problems+=("$line")
        done < <(tl_log_problems "$dir/run.log" "$status" "$MUTATES")
    fi

    case "$status" in
        -|0) ;;
        3)
            if [ ${#problems[@]} -gt 0 ]; then
                :   # the run fails anyway: no exception
            elif [ "$n_bad" -eq 0 ]; then
                problems+=("jnext exit 3 (stop, failed assert or frame bound) with no failed runtime case")
            elif [ "$all_xfail" = 0 ]; then
                problems+=("jnext exit 3 (stop, failed assert or frame bound) with a non-XFAIL case failed or unreported")
            elif [ "$n_unrep_xfail" -eq 0 ] && [ "$alone" = 0 ]; then
                problems+=("jnext exit 3 (stop, failed assert or frame bound) after every XFAIL case reported, in a variant with other cases")
            else
                exception=1
            fi ;;
        1)   problems+=("jnext exit 1 (load, script or capture error)") ;;
        2)   problems+=("jnext exit 2 (runner setup error, JNEXT not started)") ;;
        124) problems+=("jnext exit 124 (wall-clock timeout)") ;;
        *)
            if [[ "$status" =~ ^[0-9]+$ ]] && [ "$status" -gt 128 ]; then
                problems+=("jnext killed by signal $((status - 128))")
            else
                problems+=("jnext exit $status")
            fi ;;
    esac

    for id in "${order[@]}"; do
        [[ "$id" == B-* ]] || n_runtime=$((n_runtime + 1))
        verdict=${rep[$id]}
        detail=${det[$id]}
        if [ "${count[$id]}" -gt 1 ]; then
            tl_verdict ERROR "$id" "$label" "reported ${count[$id]} times"
            failed=1
        elif [[ "$id" != B-* ]] && [ -z "${listed[$id]-}" ]; then
            tl_verdict ERROR "$id" "$label" "reported but not listed for this run"
            failed=1
        elif [ "$verdict" = PASS ]; then
            if issue=$(tl_xfail_issue "$id" "$v" "$t"); then
                tl_verdict XPASS "$id" "$label" "listed as XFAIL $issue but passed"
                failed=1
            else
                tl_verdict PASS "$id" "$label" "$detail"
            fi
        elif [ "$verdict" = FAIL ]; then
            if issue=$(tl_xfail_issue "$id" "$v" "$t"); then
                tl_verdict XFAIL "$id" "$label" "$issue $detail"
            else
                tl_verdict FAIL "$id" "$label" "$detail"
                failed=1
            fi
        elif [ "$verdict" = XFAIL ] && [[ "$detail" =~ ^#[0-9]+($|\ ) ]]; then
            # in-guest XFAIL (§3.3): a known defect whose appearance depends
            # on the build's layout, reported only when the script's probe
            # saw it; accounted once, whether test.conf lists it or not
            tl_verdict XFAIL "$id" "$label" "$detail"
        elif [ "$verdict" = SKIP ] && [ -n "$detail" ]; then
            [[ "$id" == B-* ]] || n_skip=$((n_skip + 1))
            tl_verdict SKIP "$id" "$label" "$detail"
        else
            tl_verdict ERROR "$id" "$label" "malformed CASE line: 'CASE $id $verdict${detail:+ $detail}'"
            failed=1
        fi
    done

    for id in $(tl_conf_cases "$v" "$t"); do
        [ -n "${count[$id]-}" ] && continue
        [[ "$id" == B-* ]] || n_runtime=$((n_runtime + 1))
        if [ "$exception" = 1 ] && issue=$(tl_xfail_issue "$id" "$v" "$t"); then
            tl_verdict XFAIL "$id" "$label" "$issue unreported, jnext exit 3"
        else
            tl_verdict MISSING "$id" "$label" "listed but not reported"
            failed=1
        fi
    done

    # build checks (B-nn) always report, so they do not count here; a run of
    # build checks only (tier B) has n_runtime 0 and is not checked
    if [ ${#order[@]} -eq 0 ] && [ "$n_runtime" -eq 0 ]; then
        problems+=("no case listed or reported")
    elif [ "$n_runtime" -gt 0 ] && [ "$n_runtime" -eq "$n_skip" ]; then
        problems+=("every runtime case skipped")
    fi

    for line in "${problems[@]}"; do
        echo "PROBLEM [$label] $line"
    done

    if [ ${#problems[@]} -gt 0 ]; then failed=1; fi

    if [ "$failed" = 1 ]; then
        TL_LAST_RUN=FAIL
        TL_RUNS_FAILED=$((TL_RUNS_FAILED + 1))
    elif [ "$exception" = 1 ]; then
        TL_LAST_RUN=XFAIL
        TL_RUNS_OK=$((TL_RUNS_OK + 1))
    else
        TL_LAST_RUN=PASS
        TL_RUNS_OK=$((TL_RUNS_OK + 1))
    fi
    echo "RUN     [$label] $TL_LAST_RUN"
    return 0
}

# tl_summary
# Prints the summary of every run accounted so far; returns 1 if anything
# failed (FAIL, XPASS, MISSING, runner error, failed run) or nothing ran.
tl_summary() {
    echo "SUMMARY: $TL_N_PASS PASS, $TL_N_FAIL FAIL, $TL_N_XFAIL XFAIL, $TL_N_XPASS XPASS," \
         "$TL_N_MISSING MISSING, $TL_N_SKIP SKIP, $TL_N_ERROR ERROR;" \
         "runs: $TL_RUNS_OK ok, $TL_RUNS_FAILED failed"
    if [ "$TL_RUNS_FAILED" -gt 0 ] || [ $((TL_N_FAIL + TL_N_XPASS + TL_N_MISSING + TL_N_ERROR)) -gt 0 ] ||
       [ "$TL_RUNS_OK" -eq 0 ]; then
        echo "RESULT: FAIL"
        return 1
    fi
    echo "RESULT: PASS"
    return 0
}

#!/usr/bin/env bash
# tests/build/run.sh - tier B runner (doc/testing/TEST-PLAN.md §4)
#
# Builds every tier B configuration, one at a time in the shared build/
# directory, and accounts its checks with tests/lib/testlib.sh:
#
#   <game>          native target: make build-<game>, for every games/<game>
#   <game>@release  minimal and default staged without the DEBUG_AREA line
#   template        make new-game, then make build of the new game
#
# Each build reports CASE B-01@<tag> (the build exits 0) and, if it built,
# the tests/lib/buildcheck.pl checks of that build (B-02 on its log). Known
# failures are listed in tests/build/test.conf (XFAIL= only), keyed
# B-nn@<tag>. Logs and staged games go to tests/results/build/<tag>/.
#
# Tier U builds report their own B-01 and build checks (tests/lib/run-units.sh,
# §3.2 step 5). FULL=1 is accepted for the forced-target builds (B-21, task 14),
# which do not exist yet.
#
# Usage (from the repository root): tests/build/run.sh  (or make test-build)

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh

RESULTS=tests/results/build
RELEASE_GAMES="minimal default"

tl_conf_load tests/build/test.conf

# tb_build <tag> <command...>
# Runs one build into $RESULTS/<tag>/build.log and accounts B-01 and the
# build checks as run <tag>.
tb_build() {
    local tag="$1" dir="$RESULTS/$1" status=0
    shift
    mkdir -p "$dir"
    echo "===== build $tag"
    LANG=C "$@" >"$dir/build.log" 2>&1 || status=$?
    if [ "$status" -eq 0 ]; then
        echo "CASE B-01@$tag PASS" >"$dir/build.cases"
        perl tests/lib/buildcheck.pl -t "$tag" -l "$dir/build.log" >>"$dir/build.cases" 2>&1 || status=$?
        # 1 = some check failed; anything else means the checks did not all run
        if [ "$status" -gt 1 ]; then
            tl_err "buildcheck.pl exit $status for $tag (see $dir/build.cases)"
            rc=1
        fi
    else
        echo "CASE B-01@$tag FAIL make exit $status, see $dir/build.log" >"$dir/build.cases"
    fi
    tl_account "" "" - "$dir" "$dir/build.cases"
}

# tb_stage_release <game>: copy of games/<game> without its DEBUG_AREA line
tb_stage_release() {
    local game="$1" dir="$RESULTS/$1@release/game"
    rm -rf "$dir"
    mkdir -p "$dir"
    cp -r "games/$game/game_data" "games/$game/game_src" "$dir/"
    if ! grep -qE '^[[:space:]]*DEBUG_AREA[[:space:]]' "$dir/game_data/game_config/Game.gdata"; then
        tl_err "games/$game has no DEBUG_AREA line: the release build would equal the native one"
        return 1
    fi
    sed -i -E '/^[[:space:]]*DEBUG_AREA[[:space:]]/d' "$dir/game_data/game_config/Game.gdata"
}

rc=0

for game in $(ls -1 games); do
    tb_build "$game" make -s "build-$game"
done

for game in $RELEASE_GAMES; do
    tb_stage_release "$game" || { rc=1; continue; }
    tb_build "$game@release" make -s build target_game="$RESULTS/$game@release/game"
done

rm -rf "$RESULTS/template"
mkdir -p "$RESULTS/template"
if make -s new-game target="$RESULTS/template/game" >"$RESULTS/template/new-game.log" 2>&1; then
    tb_build template make -s build target_game="$RESULTS/template/game"
else
    echo "CASE B-01@template FAIL make new-game failed, see $RESULTS/template/new-game.log" >"$RESULTS/template/build.cases"
    tl_account "" "" - "$RESULTS/template" "$RESULTS/template/build.cases"
fi

tl_summary || rc=1
exit $rc

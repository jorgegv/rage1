#!/usr/bin/env bash
# tests/build/run.sh - tier B runner (doc/testing/TEST-PLAN.md §4)
#
# Builds every tier B configuration, one at a time in the shared build/
# directory, and accounts its checks with tests/lib/testlib.sh:
#
#   <game>          native target: make build-<game>, for every games/<game>
#                   (mapgen also reports B-15: games/mapgen left unchanged)
#   <game>@release  minimal and default staged without the DEBUG_AREA line
#   template        make new-game, then make build of the new game
#   maxds           sub_bufs_128 with dataset 0 grown to the size datagen
#                   allows (B-04, B-08; D-01), built with PERL_HASH_SEED=0
#   <game>@repro    B-14a/b for minimal and default: three more clean builds
#                   (no build checks)
#
# Each build reports CASE B-01@<tag> (the build exits 0) and, if it built,
# the tests/lib/buildcheck.pl checks of that build (B-02 and B-16a/b on its
# log). Known failures are listed in tests/build/test.conf (XFAIL= only),
# keyed B-nn@<tag>. Logs and staged games go to tests/results/build/<tag>/.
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
REPRO_GAMES="minimal default"
MAXDS_GAME=sub_bufs_128

tl_conf_load tests/build/test.conf

# tb_build <tag> <command...>
# Runs one build into $RESULTS/<tag>/build.log and writes B-01 and the build
# checks to $RESULTS/<tag>/build.cases (accounted by tb_account).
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
            echo "CASE B-checks@$tag FAIL buildcheck.pl exit $status: the build checks did not all run, see $dir/build.cases" >>"$dir/build.cases"
            rc=1
        fi
    else
        echo "CASE B-01@$tag FAIL make exit $status, see $dir/build.log" >"$dir/build.cases"
    fi
}

# tb_account <tag>: accounts $RESULTS/<tag>/build.cases as run <tag>
tb_account() {
    tl_account "" "" - "$RESULTS/$1" "$RESULTS/$1/build.cases"
}

# tb_stage_release <game>: copy of games/<game> without its DEBUG_AREA line
tb_stage_release() {
    local game="$1" dir="$RESULTS/$1@release/game"
    rm -rf "$dir"
    mkdir -p "$dir"
    if ! cp -r "games/$game/game_data" "games/$game/game_src" "$dir/"; then
        tl_err "cannot copy games/$game to $dir"
        return 1
    fi
    if ! grep -qE '^[[:space:]]*DEBUG_AREA[[:space:]]' "$dir/game_data/game_config/Game.gdata"; then
        tl_err "games/$game has no DEBUG_AREA line: the release build would equal the native one"
        return 1
    fi
    sed -i -E '/^[[:space:]]*DEBUG_AREA[[:space:]]/d' "$dir/game_data/game_config/Game.gdata"
}

# tb_git_state <path>: changed, untracked and ignored files under <path>
tb_git_state() {
    local out
    out=$(git status --porcelain --untracked-files=all --ignored -- "$1" 2>&1) || out="git status failed: $out"
    echo "$out"
}

# tb_b15 <state before>: B-15, make build-mapgen leaves games/mapgen unchanged
tb_b15() {
    local after
    after=$(tb_git_state games/mapgen)
    if [ -n "$1" ]; then
        echo "CASE B-15@mapgen FAIL games/mapgen was not clean before the build: $(printf '%s' "$1" | tr '\n' ' ')"
    elif [ -n "$after" ]; then
        echo "CASE B-15@mapgen FAIL make build-mapgen changed games/mapgen: $(printf '%s' "$after" | tr '\n' ' ')"
    else
        echo "CASE B-15@mapgen PASS"
    fi
}

# tb_maxds_measure <cells>: datagen and the datasets of the staged maxds game
# with <cells> pad cells; prints "<dataset_0 size> <BUILD_MAX_DATASET_SIZE>"
tb_maxds_measure() {
    local game="$RESULTS/maxds/game"
    perl tests/build/maxds_pad.pl "$1" >"$game/game_data/btiles/MaxdsPad.gdata" || return 1
    {
        make -s clean && make -s ZX_TARGET=128 config target_game="$game" &&
            make -s ZX_TARGET=128 data && make -s -f Makefile-128 datasets
    } >>"$RESULTS/maxds/measure.log" 2>&1 || return 1
    echo "$(stat -c %s build/generated/datasets/dataset_0.bin.save)" \
         "$(awk '$2 == "BUILD_MAX_DATASET_SIZE" { print $3 }' build/generated/game_data.h)"
}

# tb_stage_maxds: copy of games/$MAXDS_GAME whose dataset 0 is padded with
# distinct btile cells (tests/build/maxds_pad.pl) up to the largest size
# that is not above datagen's limit, BUILD_MAX_DATASET_SIZE. The size grows
# linearly with the cells: two measures (33 and 65 cells, both btiles
# present) give the growth per cell. All with PERL_HASH_SEED=0 (D-02).
tb_stage_maxds() {
    local game="$RESULTS/maxds/game" m1 m2 s1 s2 max n
    rm -rf "$RESULTS/maxds"
    mkdir -p "$game"
    cp -r "games/$MAXDS_GAME/game_data" "games/$MAXDS_GAME/game_src" "$game/"
    if ! m1=$(tb_maxds_measure 33) || ! m2=$(tb_maxds_measure 65); then
        tl_err "maxds: measure build failed, see $RESULTS/maxds/measure.log"
        return 1
    fi
    read -r s1 max <<<"$m1"
    read -r s2 _ <<<"$m2"
    if ! [[ "$s1 $s2 $max" =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]] || [ "$s2" -le "$s1" ] || [ "$max" -lt "$s1" ]; then
        tl_err "maxds: unusable measures: dataset_0 $s1 bytes at 33 cells, $s2 at 65, limit '$max'"
        return 1
    fi
    n=$(( 33 + (max - s1) * 32 / (s2 - s1) ))
    echo "maxds: dataset_0 $s1 bytes at 33 cells, $s2 at 65, datagen limit $max: $n cells" | tee -a "$RESULTS/maxds/measure.log"
    perl tests/build/maxds_pad.pl "$n" >"$game/game_data/btiles/MaxdsPad.gdata"
}

# tb_repro <game>: B-14a/b, run <game>@repro. Three clean builds: two with
# PERL_HASH_SEED=0 must give the same game.tap (B-14b), and one with
# PERL_HASH_SEED=1 must give that game.tap too (B-14a: the output does not
# depend on Perl's hash order; fixed seeds make the outcome deterministic,
# while unseeded builds would differ only by chance).
tb_repro() {
    local game="$1" tag="$1@repro" dir="$RESULTS/$1@repro" n seed id out
    rm -rf "$dir"
    mkdir -p "$dir"
    : >"$dir/build.cases"
    echo "===== build $tag"
    for n in 1 2 3; do
        seed=0
        if [ "$n" = 3 ]; then seed=1; fi
        if PERL_HASH_SEED=$seed LANG=C make -s "build-$game" >"$dir/build-$n.log" 2>&1; then
            cp game.tap "$dir/game-$n.tap"
        fi
    done
    for n in 2 3; do
        if [ "$n" = 2 ]; then id=B-14b; else id=B-14a; fi
        if [ ! -f "$dir/game-1.tap" ] || [ ! -f "$dir/game-$n.tap" ]; then
            echo "CASE $id@$game FAIL a build failed, see $dir/build-1.log and $dir/build-$n.log"
        elif out=$(cmp "$dir/game-1.tap" "$dir/game-$n.tap" 2>&1); then
            echo "CASE $id@$game PASS"
        else
            echo "CASE $id@$game FAIL game.tap of build 1 (PERL_HASH_SEED=0) and build $n (PERL_HASH_SEED=$((n - 2))) differ: $out"
        fi
    done >>"$dir/build.cases"
}

rc=0

for game in $(ls -1 games); do
    if [ "$game" = mapgen ]; then b15_before=$(tb_git_state games/mapgen); fi
    tb_build "$game" make -s "build-$game"
    if [ "$game" = mapgen ]; then tb_b15 "$b15_before" >>"$RESULTS/$game/build.cases"; fi
    tb_account "$game"
done

for game in $RELEASE_GAMES; do
    if tb_stage_release "$game"; then
        tb_build "$game@release" make -s build target_game="$RESULTS/$game@release/game"
    else
        echo "CASE B-01@$game@release FAIL staging failed (copy of games/$game, or no DEBUG_AREA line to remove): see the ERROR line above" >"$RESULTS/$game@release/build.cases"
        rc=1
    fi
    tb_account "$game@release"
done

rm -rf "$RESULTS/template"
mkdir -p "$RESULTS/template"
if make -s new-game target="$RESULTS/template/game" >"$RESULTS/template/new-game.log" 2>&1; then
    tb_build template make -s build target_game="$RESULTS/template/game"
else
    echo "CASE B-01@template FAIL make new-game failed, see $RESULTS/template/new-game.log" >"$RESULTS/template/build.cases"
fi
tb_account template

echo "===== stage maxds"
if PERL_HASH_SEED=0 LANG=C tb_stage_maxds; then
    tb_build maxds env PERL_HASH_SEED=0 make -s build target_game="$RESULTS/maxds/game"
else
    echo "CASE B-01@maxds FAIL staging failed, see $RESULTS/maxds/measure.log" >"$RESULTS/maxds/build.cases"
fi
tb_account maxds

for game in $REPRO_GAMES; do
    tb_repro "$game"
    tb_account "$game@repro"
done

tl_summary || rc=1
exit $rc

#!/usr/bin/env bash
# tests/build/run.sh - tier B runner (doc/testing/TEST-PLAN.md §4)
#
# Builds every tier B configuration, one at a time in the shared build/
# directory, and accounts its checks with tests/lib/testlib.sh:
#
#   <game>          native target: make build-<game>, for every ZX game of
#                   games/ (tb_zx_game; the CPC games of games/ are parked,
#                   and skipped)
#                   (mapgen also reports B-15: games/mapgen left unchanged)
#   <game>@<platform>
#                   the CPC builds of CPC_GAMES: make build
#                   target_game=games/<game> PLATFORM=<platform> (the game
#                   with its <platform>/ overlay; #348); buildcheck.pl gives
#                   them B-02, B-20, B-23 (link map against memory map F3, #382,
#                   or map S on cpc6128, #426) and B-24 (C listings, #483)
#   <game>@release  minimal and default staged without the DEBUG_AREA line
#   <game>@noweapon default (SP1) and default_jsp (JSP), 128K, staged without
#                   the hero's BULLET line (D-52, #193: they must link)
#   template        make new-game (offline, tb_stage_git), then make build
#                   target_game=<the new game>
#   maxds           sub_bufs_128 with dataset 0 grown to the size datagen
#                   allows (B-04, B-08; D-01, #219), with PERL_HASH_SEED=0
#   <game>@repro    B-14a/b/c for minimal and default: four more clean builds
#                   (no build checks)
#   invalid         B-03: staged invalid configurations must fail with their
#                   message and leave no TAP (they stop in datagen or
#                   before it: no compiler runs)
#   external        B-18: games made by make new-game, with RAGE1 (the
#                   commit under test, HEAD) as their rage1 submodule or
#                   clone; make build in the game directory (Makefile.game)
#   <game>@build48, <game>@build128
#                   B-21, only with FULL=1 (make test-full): the forced
#                   builds of tests/build/forced.txt; the ones that build
#                   must reach main() in JNEXT (tests/lib/jnext.sh)
#
# Each build reports CASE B-01@<tag> (the build exits 0) and, if it built,
# B-20@<tag> (make mem) and the tests/lib/buildcheck.pl checks of that
# build (B-02 and B-16a/b on its log). Known failures are listed in
# tests/build/test.conf (XFAIL= only), keyed B-nn@<tag>. Logs and staged
# games go to tests/results/build/<tag>/.
#
# Tier U builds report their own B-01 and build checks (tests/lib/run-units.sh,
# §3.2 step 5).
#
# Usage (from the repository root): tests/build/run.sh  (or make test-build)
# FULL=1 adds B-21 (make test-full); it needs JNEXT and an SD card (JNEXT,
# JNEXT_SD_CARD, JNEXT_SD_SHA256: see tests/lib/jnext.sh).
#
# For CI, where the builds and JNEXT run in different environments
# (TEST-PLAN.md §9, test-full), B-21 splits in two, as tier U does:
#   BUILD_ONLY=1 FULL=1  everything as above, but the forced builds that
#                        built are not booted: their TAP and main.map
#                        stay in their run directory, unaccounted (no
#                        build.cases)
#   NOBUILD=1 FULL=1     no builds: boots and accounts only the forced builds
#                        an earlier BUILD_ONLY=1 run left unaccounted; a
#                        missing build is CASE B-21-run@<tag> FAIL
#
# test-fast (TEST-PLAN.md §9) runs tier B in two parallel jobs, #251:
#   PART=native          only the native-target builds of games/
#   PART=variants        only the other runs (the CPC builds, since #426:
#                        native ran 37 min of its 60 with the cpc464 ones;
#                        release, noweapon, template, maxds, invalid,
#                        external, repro; with FULL=1 B-21)
#   PART unset           every run, as above
# SHARD=i/n             only one of those runs in n (testlib.sh, tl_shard): the
#                       nightly has PART=variants in two jobs; not with NOBUILD=1

set -euo pipefail

cd "$(dirname "$0")/../.."
. tests/lib/testlib.sh

RESULTS=tests/results/build
FULL=${FULL:-0}
BUILD_ONLY=${BUILD_ONLY:-0}
NOBUILD=${NOBUILD:-0}
PART=${PART:-}
BOOT_FRAMES=3000    # B-21: JNEXT frame bound for reaching main()
RELEASE_GAMES="minimal default"
NOWEAPON_GAMES="default default_jsp"
REPRO_GAMES="minimal default"
MAXDS_GAME=sub_bufs_128
# CPC builds, <game>@<platform> (#348; cpc6128: #426); T-cov-01 reads this line
CPC_GAMES="minimal_jsp@cpc464 minimal_jsp_cpc_mode1@cpc464 minimal_jsp_cpc_mode2@cpc464 minimal_jsp_cpc_mode0@cpc464 minimal_jsp_cpc_mode0_imask@cpc464 cpc-banked-test@cpc6128 default_jsp@cpc6128 sub_bufs_128@cpc6128"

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
        # B-20: make mem must exit 0 with nothing on stderr; buildcheck.pl
        # checks its report
        local mem_status=0 mem_opt=()
        LANG=C make -s mem >"$dir/mem.log" 2>"$dir/mem.err" || mem_status=$?
        if [ "$mem_status" -ne 0 ] || [ -s "$dir/mem.err" ]; then
            echo "CASE B-20@$tag FAIL make mem exit $mem_status, stderr: $(head -c 300 "$dir/mem.err" | tr '\n' ' ')" >>"$dir/build.cases"
        else
            mem_opt=(-m "$dir/mem.log")
        fi
        perl tests/lib/buildcheck.pl -t "$tag" -l "$dir/build.log" "${mem_opt[@]}" >>"$dir/build.cases" 2>&1 || status=$?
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

# tb_zx_game <game>: games/<game> declares a ZX platform (PLATFORM zx48 or
# zx128, or the legacy ZX_TARGET 48 or 128), as tools/detect-platform.sh reads it
tb_zx_game() {
    [[ "$(tools/detect-platform.sh "games/$1" 2>/dev/null)" == zx* ]]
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

# tb_stage_noweapon <game>: copy of games/<game> without the hero's BULLET line
tb_stage_noweapon() {
    local game="$1" dir="$RESULTS/$1@noweapon/game"
    rm -rf "$dir"
    mkdir -p "$dir"
    if ! cp -r "games/$game/game_data" "games/$game/game_src" "$dir/"; then
        tl_err "cannot copy games/$game to $dir"
        return 1
    fi
    if ! grep -rqE '^[[:space:]]*BULLET[[:space:]]' "$dir/game_data/heroes"; then
        tl_err "games/$game has no hero BULLET line: the build would equal the native one"
        return 1
    fi
    find "$dir/game_data/heroes" -name '*.gdata' -exec sed -i -E '/^[[:space:]]*BULLET[[:space:]]/d' {} +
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

# tb_repro <game>: B-14a/b/c, run <game>@repro. Four clean builds: two with
# PERL_HASH_SEED=0 must give the same TAP (B-14b), one with
# PERL_HASH_SEED=1 must give that TAP too (B-14a: the output does not
# depend on Perl's hash order; fixed seeds make the outcome deterministic),
# and so must one with no PERL_HASH_SEED in the environment (B-14c: the
# build as users run it; D-02, #217).
tb_repro() {
    local game="$1" tag="$1@repro" dir="$RESULTS/$1@repro" n id out
    local -a envs=( '' 'PERL_HASH_SEED=0' 'PERL_HASH_SEED=0' 'PERL_HASH_SEED=1' '-u PERL_HASH_SEED' )
    local -a ids=( '' '' B-14b B-14a B-14c )
    rm -rf "$dir"
    mkdir -p "$dir"
    : >"$dir/build.cases"
    echo "===== build $tag"
    for n in 1 2 3 4; do
        # shellcheck disable=SC2086 # envs[n] is one or two env(1) arguments
        if env ${envs[n]} LANG=C make -s "build-$game" >"$dir/build-$n.log" 2>&1; then
            cp game-zx*.tap "$dir/game-$n.tap"
        fi
    done
    for n in 2 3 4; do
        id=${ids[n]}
        if [ ! -f "$dir/game-1.tap" ] || [ ! -f "$dir/game-$n.tap" ]; then
            echo "CASE $id@$game FAIL a build failed, see $dir/build-1.log and $dir/build-$n.log"
        elif out=$(cmp "$dir/game-1.tap" "$dir/game-$n.tap" 2>&1); then
            echo "CASE $id@$game PASS"
        else
            echo "CASE $id@$game FAIL the TAP of build 1 (${envs[1]}) and build $n (env ${envs[n]}) differ: $out"
        fi
    done >>"$dir/build.cases"
}

# tb_invalid <case id> <game> <sed script> <build|data> <regex>
# B-03: one invalid configuration, a copy of games/<game> in
# $RESULTS/invalid/<case id>/game with the sed script applied to its
# Game.gdata. "build" runs make build on it; "data" runs make clean and
# make config, then the case is make data (datagen as the build runs it).
# The case passes if make fails, the log has a line matching the extended
# regex (case matters) and neither a TAP nor build/generated/game_data.c
# (removed first) exists afterwards. Appends its CASE line to
# $RESULTS/invalid/build.cases.
tb_invalid() {
    local id="$1" game="$2" edit="$3" mode="$4" regex="$5"
    local dir="$RESULTS/invalid/$1" cases="$RESULTS/invalid/build.cases" gdata status=0
    gdata="$dir/game/game_data/game_config/Game.gdata"
    echo "===== invalid $id"
    rm -rf "$dir"
    mkdir -p "$dir/game"
    if ! cp -r "games/$game/game_data" "games/$game/game_src" "$dir/game/" ||
       ! sed -i -E "$edit" "$gdata" || cmp -s "$gdata" "games/$game/game_data/game_config/Game.gdata"; then
        echo "CASE $id FAIL staging failed: copy of games/$game, or the edit '$edit' changed nothing in Game.gdata" >>"$cases"
        return
    fi
    rm -f game-zx*.tap build/generated/game_data.c
    if [ "$mode" = data ]; then
        if ! { LANG=C make -s clean && LANG=C make -s config target_game="$dir/game"; } >"$dir/config.log" 2>&1; then
            echo "CASE $id FAIL make clean/config failed, see $dir/config.log" >>"$cases"
            return
        fi
        LANG=C make -s data >"$dir/build.log" 2>&1 || status=$?
    else
        LANG=C make -s build target_game="$dir/game" >"$dir/build.log" 2>&1 || status=$?
    fi
    if [ "$status" -eq 0 ]; then
        echo "CASE $id FAIL make $mode exited 0, see $dir/build.log" >>"$cases"
    elif ! grep -qE -- "$regex" "$dir/build.log"; then
        echo "CASE $id FAIL make $mode exit $status without a line matching '$regex', see $dir/build.log" >>"$cases"
    elif compgen -G 'game-zx*.tap' >/dev/null || [ -e build/generated/game_data.c ]; then
        echo "CASE $id FAIL make $mode exit $status, but it left a TAP or build/generated/game_data.c" >>"$cases"
    else
        echo "CASE $id PASS" >>"$cases"
    fi
}

# tb_stage_git <dir>: local stand-ins for the repositories make new-game
# clones, so that it runs offline: <dir>/upstream.git, a local bare
# repository whose main is the commit under test (HEAD), and <dir>/jsp.git,
# a local bare copy of this checkout's external/jsp whose main is the commit
# HEAD records. Sets sha (HEAD) and rec (the recorded JSP commit), and
# exports the git environment the caller runs in from then on (call it in a
# subshell): the test's own config, <dir>/gitconfig (file protocol allowed,
# the JSP URL of .gitmodules mapped to jsp.git), instead of the user's and
# the system's, so a user alias cannot hide a git command that does not
# exist (D-27, #242), and only the file protocol allowed. The repository
# under test is read with the default git config, as any other test.
# --update-shallow: CI checks out depth 1, and a fetch from a shallow
# repository otherwise rejects the ref (and still exits 0: the checks after
# each fetch make an incomplete staging fail).
tb_stage_git() {
    local dir="$1" abs root
    root=$(pwd)
    abs=$(realpath "$dir")
    sha=$(git rev-parse HEAD) &&
    rec=$(git rev-parse "HEAD:external/jsp") &&
    printf '[protocol "file"]\n\tallow = always\n[url "%s"]\n\tinsteadOf = https://github.com/jorgegv/jsp.git\n[user]\n\tname = B-18\n\temail = b18@localhost\n' \
        "$abs/jsp.git" >"$dir/gitconfig" &&
    git init -q --bare "$dir/upstream.git" &&
    git -C "$dir/upstream.git" fetch -q --update-shallow "$root" HEAD:refs/heads/main &&
    [ "$(git -C "$dir/upstream.git" rev-parse --verify -q refs/heads/main)" = "$sha" ] &&
    git init -q --bare "$dir/jsp.git" &&
    git -C "$dir/jsp.git" fetch -q --update-shallow "$root/external/jsp" '+refs/*:refs/src/*' &&
    git -C "$dir/jsp.git" fetch -q --update-shallow "$root/external/jsp" HEAD:refs/src/HEAD &&
    git -C "$dir/jsp.git" cat-file -e "$rec^{commit}" &&
    git -C "$dir/jsp.git" update-ref refs/heads/main "$rec" &&
    export GIT_ALLOW_PROTOCOL=file GIT_CONFIG_GLOBAL="$abs/gitconfig" GIT_CONFIG_NOSYSTEM=1 LANG=C &&
    git -C "$dir/upstream.git" symbolic-ref HEAD refs/heads/main &&
    git -C "$dir/jsp.git" symbolic-ref HEAD refs/heads/main
}

# tb_external: B-18, run external: the game build schema of #287. RAGE1 is
# the game's 'rage1' directory, a git submodule (or a plain clone if the
# game is not a git repository), and the game's Makefile is two lines that
# include $(RAGE1DIR)/Makefile.game, RAGE1DIR defaulting to rage1. Games are
# made by make new-game with RAGE1REPO set to upstream.git, offline
# (tb_stage_git). Cases:
#   B-18   make build in the game made in an empty git repository exits 0
#          and leaves its TAP there
#   B-18b  that make new-game wrote the two-line Makefile and added RAGE1 as
#          the submodule 'rage1' (in .gitmodules, staged at HEAD), with
#          external/jsp at the commit HEAD records
#   B-18c  make new-game in a directory that is not a git repository (but
#          inside this checkout's work tree) makes 'rage1' a plain clone at
#          HEAD, with external/jsp at the recorded commit, and leaves this
#          checkout's .gitmodules alone
#   B-18d  every RAGE1 target that Makefile.game runs (cd ... && make
#          <target>) exists in the game's rage1 (make -n)
#   B-18e  the shared sibling layout: in a game with no rage1 directory,
#          make RAGE1DIR=../rage1 uses ../rage1 (make info names it, and
#          make -n build builds the game there)
#   B-18f  make z88dk-check (run by make build) exits 0 and warns if the
#          z88dk commit in zcc's banner is not listed in etc/z88dk-version
#          (also with the listed build number: the commit is what counts,
#          #271), or if the banner has no commit, and is silent if it is
#          listed, also abbreviated to 7 digits (a fake zcc first on PATH)
# Staging failures report B-18-setup instead.
tb_external() (
    local dir="$RESULTS/external" abs root sha rec status=0 t targets missing out v
    root=$(pwd)
    rm -rf "$dir"
    mkdir -p "$dir"
    abs=$(realpath "$dir")
    echo "===== build external"
    if ! { tb_stage_git "$dir" &&
           git init -q "$dir/game" &&
           make -s new-game target="$dir/game" RAGE1REPO="$abs/upstream.git" &&
           mkdir -p "$dir/plain" &&
           make -s new-game target="$dir/plain/game" RAGE1REPO="$abs/upstream.git"; } >"$dir/setup.log" 2>&1; then
        echo "CASE B-18-setup@external FAIL staging repositories or make new-game failed, see $dir/setup.log" >"$dir/build.cases"
        return
    fi
    echo "CASE B-18-setup@external PASS" >"$dir/build.cases"

    ( cd "$dir/game" && make build ) >"$dir/build.log" 2>&1 || status=$?
    if [ "$status" -ne 0 ]; then
        echo "CASE B-18@external FAIL make build in the game directory exit $status, see $dir/build.log"
    elif [ ! -s "$dir/game/game-zx48.tap" ]; then
        echo "CASE B-18@external FAIL make build exited 0 but left no game-zx48.tap in the game directory"
    else
        echo "CASE B-18@external PASS"
    fi >>"$dir/build.cases"

    if [ "$(cat "$dir/game/Makefile" 2>&1)" != "$(printf 'RAGE1DIR ?= rage1\ninclude $(RAGE1DIR)/Makefile.game')" ]; then
        echo "CASE B-18b@external FAIL the game's Makefile is not the two lines that include \$(RAGE1DIR)/Makefile.game"
    elif [ "$(git -C "$dir/game" config -f .gitmodules submodule.rage1.path 2>&1)" != rage1 ] ||
         [ "$(git -C "$dir/game" config -f .gitmodules submodule.rage1.url 2>&1)" != "$abs/upstream.git" ] ||
         [ "$(git -C "$dir/game" ls-files -s rage1 2>&1 | awk '{print $1, $2}')" != "160000 $sha" ]; then
        echo "CASE B-18b@external FAIL rage1 is not a submodule of the game at the commit under test $sha (from $abs/upstream.git), see $dir/setup.log"
    elif [ "$(git -C "$dir/game/rage1/external/jsp" rev-parse HEAD 2>&1)" != "$rec" ]; then
        echo "CASE B-18b@external FAIL the game's rage1/external/jsp is not at the recorded commit $rec"
    else
        echo "CASE B-18b@external PASS"
    fi >>"$dir/build.cases"

    if [ -e "$dir/plain/game/.gitmodules" ] || [ ! -d "$dir/plain/game/rage1/.git" ] ||
       [ "$(git -C "$dir/plain/game/rage1" rev-parse HEAD 2>&1)" != "$sha" ]; then
        echo "CASE B-18c@external FAIL rage1 is not a plain clone at the commit under test $sha in a game that is not a git repository, see $dir/setup.log"
    elif [ "$(git -C "$dir/plain/game/rage1/external/jsp" rev-parse HEAD 2>&1)" != "$rec" ]; then
        echo "CASE B-18c@external FAIL the plain clone's external/jsp is not at the recorded commit $rec"
    elif git config -f "$root/.gitmodules" --get submodule.rage1.path >/dev/null 2>&1; then
        echo "CASE B-18c@external FAIL make new-game added a submodule rage1 to this checkout's .gitmodules"
    else
        echo "CASE B-18c@external PASS"
    fi >>"$dir/build.cases"

    targets=$(grep -oE '&& make [a-z0-9-]+' "$dir/game/rage1/Makefile.game" | awk '{print $3}' | sort -u) || true
    missing=""
    for t in $targets; do
        make -s -n -C "$dir/game/rage1" "$t" target_game="$abs/game" >/dev/null 2>&1 || missing="$missing $t"
    done
    if [ -z "$targets" ]; then
        echo "CASE B-18d@external FAIL no 'cd ... && make <target>' line found in Makefile.game"
    elif [ -n "$missing" ]; then
        echo "CASE B-18d@external FAIL Makefile.game runs RAGE1 targets that do not exist:$missing"
    else
        echo "CASE B-18d@external PASS"
    fi >>"$dir/build.cases"

    status=0
    { mkdir -p "$dir/sibling/game" &&
      cp -r "$dir/plain/game/game_data" "$dir/plain/game/game_src" "$dir/plain/game/Makefile" "$dir/sibling/game/" &&
      mv "$dir/plain/game/rage1" "$dir/sibling/rage1" &&
      ( cd "$dir/sibling/game" && make RAGE1DIR=../rage1 info && make -n RAGE1DIR=../rage1 build ); } >"$dir/sibling.log" 2>&1 || status=$?
    if [ "$status" -ne 0 ]; then
        echo "CASE B-18e@external FAIL make RAGE1DIR=../rage1 info or make -n build exit $status, see $dir/sibling.log"
    elif ! grep -qxF "RAGE1 Directory: $abs/sibling/rage1" "$dir/sibling.log" ||
         ! grep -qF "cd '$abs/sibling/rage1' && make build target_game='$abs/sibling/game'" "$dir/sibling.log"; then
        echo "CASE B-18e@external FAIL make RAGE1DIR=../rage1 does not build the game in ../rage1, see $dir/sibling.log"
    else
        echo "CASE B-18e@external PASS"
    fi >>"$dir/build.cases"

    # a fake zcc that prints only the banner in B18_ZCC_BANNER
    mkdir -p "$dir/fakebin"
    printf '#!/bin/sh\necho "$B18_ZCC_BANNER"\nexit 1\n' >"$dir/fakebin/zcc"
    chmod +x "$dir/fakebin/zcc"
    v=$(grep -oE '^[0-9a-f]{7,}' "$dir/game/rage1/etc/z88dk-version" | head -1) || true
    out=""
    for t in "listed:zcc - Frontend for the z88dk Cross-C Compiler - v26997-$v-20261210" \
             "short:zcc - Frontend for the z88dk Cross-C Compiler - v1-${v:0:7}-20240101" \
             "samebuild:zcc - Frontend for the z88dk Cross-C Compiler - v26997-fedcba9876-20261210" \
             "other:zcc - Frontend for the z88dk Cross-C Compiler - v1-0123456789-20240101" \
             "none:zcc - Frontend for the z88dk Cross-C Compiler"; do
        status=0
        ( cd "$dir/game" && PATH="$abs/fakebin:$PATH" B18_ZCC_BANNER="${t#*:}" make z88dk-check ) >"$dir/z88dk-${t%%:*}.log" 2>&1 || status=$?
        if [ "$status" -ne 0 ]; then
            out="$out ${t%%:*}: exit $status;"
        fi
    done
    if [ -z "$v" ]; then
        echo "CASE B-18f@external FAIL no commit listed in etc/z88dk-version"
    elif [ -n "$out" ]; then
        echo "CASE B-18f@external FAIL make z88dk-check failed (it must only warn):$out see $dir/z88dk-*.log"
    elif grep -q WARNING "$dir/z88dk-listed.log"; then
        echo "CASE B-18f@external FAIL make z88dk-check warns for the listed commit $v, see $dir/z88dk-listed.log"
    elif grep -q WARNING "$dir/z88dk-short.log"; then
        echo "CASE B-18f@external FAIL make z88dk-check warns for the listed commit abbreviated to ${v:0:7}, see $dir/z88dk-short.log"
    elif ! grep -q "WARNING: z88dk commit fedcba9876 is installed" "$dir/z88dk-samebuild.log"; then
        echo "CASE B-18f@external FAIL make z88dk-check does not warn for the unlisted commit fedcba9876 with the listed build number, see $dir/z88dk-samebuild.log"
    elif ! grep -q "WARNING: z88dk commit 0123456789 is installed" "$dir/z88dk-other.log"; then
        echo "CASE B-18f@external FAIL make z88dk-check does not warn for the unlisted commit 0123456789, see $dir/z88dk-other.log"
    elif ! grep -q "WARNING: cannot read the z88dk version" "$dir/z88dk-none.log"; then
        echo "CASE B-18f@external FAIL make z88dk-check does not warn for a banner with no commit, see $dir/z88dk-none.log"
    else
        echo "CASE B-18f@external PASS"
    fi >>"$dir/build.cases"
)

# tb_forced <game> <48|128> <build|reject> [regex]: B-21, run
# <game>@build<target>: make build<target> of games/<game>. "reject": make
# fails with a log line matching the extended regex. "build": make exits 0
# and the TAP reaches main() in JNEXT on the forced machine
# (tests/build/boot.jds, BOOT_FRAMES frames). Only a clean JNEXT run decides
# B-21: exit 0 (main() reached) or 3 (frame bound, main() not reached) with
# no run.log problem (tl_log_problems); anything else (cannot start JNEXT,
# script or load error, timeout, signal) is a harness failure, reported as
# B-21-run@<tag> FAIL (never XFAIL-listed) with no B-21 verdict.
tb_forced() {
    local game="$1" zx="$2" expect="$3" regex="${4-}" tag="$1@build$2" dir="$RESULTS/$1@build$2" status=0
    rm -rf "$dir"
    mkdir -p "$dir"
    echo "===== build $tag"
    LANG=C make -s "build$zx" target_game="games/$game" >"$dir/build.log" 2>&1 || status=$?
    if [ "$expect" = reject ]; then
        if [ "$status" -eq 0 ]; then
            echo "CASE B-21@$tag FAIL make build$zx exited 0, expected a rejection matching '$regex'"
        elif ! grep -qE -- "$regex" "$dir/build.log"; then
            echo "CASE B-21@$tag FAIL make build$zx exit $status without a line matching '$regex', see $dir/build.log"
        else
            echo "CASE B-21@$tag PASS"
        fi
    elif [ "$status" -ne 0 ]; then
        echo "CASE B-21@$tag FAIL make build$zx exit $status, see $dir/build.log"
    elif ! cp "game-zx$zx.tap" main.map "$dir/" 2>"$dir/jnext.log"; then
        echo "CASE B-21-run@$tag FAIL cannot copy the TAP and main.map of the build, see $dir/jnext.log"
    elif [ "$BUILD_ONLY" != 1 ]; then
        tb_forced_boot "$tag" "$zx" "$dir"
    fi >"$dir/build.cases"
    # BUILD_ONLY=1: a build left for NOBUILD=1 has no build.cases
    [ -s "$dir/build.cases" ] || rm -f "$dir/build.cases"
}

# tb_forced_boot <tag> <48|128> <dir>: the JNEXT half of a B-21 "build"
# entry, on the TAP and main.map in <dir>; prints its CASE lines
tb_forced_boot() {
    local tag="$1" zx="$2" dir="$3" jstatus=0 problems
    tests/lib/jnext.sh --out "$dir" --machine "${zx}k" --tap "$dir/game-zx$zx.tap" --map "$dir/main.map" \
        --script tests/build/boot.jds --frames "$BOOT_FRAMES" >"$dir/jnext.log" 2>&1 || jstatus=$?
    problems=$(tl_log_problems "$dir/run.log" "$jstatus" 0 | tr '\n' ' ')
    if { [ "$jstatus" != 0 ] && [ "$jstatus" != 3 ]; } || [ -n "$problems" ]; then
        echo "CASE B-21-run@$tag FAIL JNEXT run unusable: jnext exit $jstatus${problems:+, $problems}, see $dir/jnext.log"
    elif [ "$jstatus" = 0 ]; then
        echo "CASE B-21-run@$tag PASS"
        echo "CASE B-21@$tag PASS"
    else
        echo "CASE B-21-run@$tag PASS"
        echo "CASE B-21@$tag FAIL built, but main() not reached in JNEXT (${zx}k, $BOOT_FRAMES frames, jnext exit 3), see $dir/jnext.log"
    fi
}

# tb_forced_nobuild: NOBUILD=1, boots and accounts the "build" entries of
# tests/build/forced.txt that a BUILD_ONLY=1 run left without build.cases
tb_forced_nobuild() {
    local game zx expect regex tag dir n=0
    while read -r game zx expect regex; do
        tag="$game@build$zx"
        dir="$RESULTS/$tag"
        if [ "$expect" != build ] || [ -e "$dir/build.cases" ]; then continue; fi
        echo "===== boot $tag"
        mkdir -p "$dir"
        if [ -f "$dir/game-zx$zx.tap" ] && [ -f "$dir/main.map" ]; then
            tb_forced_boot "$tag" "$zx" "$dir" >"$dir/build.cases" </dev/null
        else
            echo "CASE B-21-run@$tag FAIL NOBUILD=1: no build in $dir (run BUILD_ONLY=1 FULL=1 first)" >"$dir/build.cases"
        fi
        tb_account "$tag"
        n=$((n + 1))
    done < <(grep -vE '^[[:space:]]*(#|$)' tests/build/forced.txt)
    if [ "$n" = 0 ]; then
        echo "NOBUILD: nothing to boot, the BUILD_ONLY=1 run accounted every forced build"
        exit 0
    fi
}

rc=0

case "$PART" in
    ''|native|variants) ;;
    *) tl_err "PART must be native or variants (or unset for every run): '$PART'"; exit 1 ;;
esac

if [ "$NOBUILD" = 1 ]; then
    if [ "$FULL" != 1 ]; then
        tl_err "NOBUILD=1 only boots B-21's forced builds: it needs FULL=1"
        exit 1
    fi
    tb_forced_nobuild
    tl_summary || rc=1
    exit $rc
fi

if [ "$PART" != variants ]; then
    for game in $(ls -1 games); do
        if ! tb_zx_game "$game"; then
            echo "===== skip $game: not a ZX game (the CPC games of games/ are parked; CPC builds: CPC_GAMES)"
            continue
        fi
        tl_shard || continue
        if [ "$game" = mapgen ]; then b15_before=$(tb_git_state games/mapgen); fi
        tb_build "$game" make -s "build-$game"
        if [ "$game" = mapgen ]; then tb_b15 "$b15_before" >>"$RESULTS/$game/build.cases"; fi
        tb_account "$game"
    done
fi

if [ "$PART" = native ]; then
    tl_summary || rc=1
    exit $rc
fi

for b in $CPC_GAMES; do
    tl_shard || continue
    tb_build "$b" make -s build target_game="games/${b%@*}" PLATFORM="${b#*@}"
    tb_account "$b"
done

for game in $RELEASE_GAMES; do
    tl_shard || continue
    if tb_stage_release "$game"; then
        tb_build "$game@release" make -s build target_game="$RESULTS/$game@release/game"
    else
        echo "CASE B-01@$game@release FAIL staging failed (copy of games/$game, or no DEBUG_AREA line to remove): see the ERROR line above" >"$RESULTS/$game@release/build.cases"
        rc=1
    fi
    tb_account "$game@release"
done

for game in $NOWEAPON_GAMES; do
    tl_shard || continue
    if tb_stage_noweapon "$game"; then
        tb_build "$game@noweapon" make -s build target_game="$RESULTS/$game@noweapon/game"
        # the case proves nothing if the staged hero still has a weapon
        if grep -q 'BUILD_FEATURE_HERO_HAS_WEAPON' build/generated/features.h 2>/dev/null; then
            tl_err "$game@noweapon: features.h still defines BUILD_FEATURE_HERO_HAS_WEAPON"
            rc=1
        fi
    else
        echo "CASE B-01@$game@noweapon FAIL staging failed (copy of games/$game, or no hero BULLET line to remove): see the ERROR line above" >"$RESULTS/$game@noweapon/build.cases"
        rc=1
    fi
    tb_account "$game@noweapon"
done

if tl_shard; then
    rm -rf "$RESULTS/template"
    mkdir -p "$RESULTS/template"
    # offline: make new-game clones RAGE1 from local stand-ins (tb_stage_git)
    if ( tb_stage_git "$RESULTS/template" &&
         make -s new-game target="$RESULTS/template/game" RAGE1REPO="$(realpath "$RESULTS/template")/upstream.git" ) \
           >"$RESULTS/template/new-game.log" 2>&1; then
        tb_build template make -s build target_game="$RESULTS/template/game"
    else
        echo "CASE B-01@template FAIL make new-game failed, see $RESULTS/template/new-game.log" >"$RESULTS/template/build.cases"
    fi
    tb_account template
fi

if tl_shard; then
    echo "===== stage maxds"
    if PERL_HASH_SEED=0 LANG=C tb_stage_maxds; then
        tb_build maxds env PERL_HASH_SEED=0 make -s build target_game="$RESULTS/maxds/game"
    else
        echo "CASE B-01@maxds FAIL staging failed, see $RESULTS/maxds/measure.log" >"$RESULTS/maxds/build.cases"
    fi
    tb_account maxds
fi

if tl_shard; then
    rm -rf "$RESULTS/invalid"
    mkdir -p "$RESULTS/invalid"
    : >"$RESULTS/invalid/build.cases"
    tb_invalid B-03@engine minimal 's/^([[:space:]]*PLATFORM[[:space:]]+zx48)$/\1\n\tSPRITE_ENGINE\tFOO/' build \
        "SPRITE_ENGINE: .*must be 'SP1' or 'JSP'"
    tb_invalid B-03@sub48 sub_bufs_128 's/^([[:space:]]*PLATFORM[[:space:]]+zx)128$/\148/' build \
        'SINGLE_USE_BLOB: .*LOAD_ADDRESS lower than 0xC000 can only be used in 128K mode games'
    tb_invalid B-03@notarget minimal '/^[[:space:]]*(PLATFORM|ZX_TARGET)[[:space:]]/d' build \
        'does not declare a PLATFORM \(or legacy ZX_TARGET\) directive'
    tb_invalid B-03-zxtarget@notarget minimal '/^[[:space:]]*(PLATFORM|ZX_TARGET)[[:space:]]/d' data \
        'Game Config: neither PLATFORM nor ZX_TARGET defined, set PLATFORM to zx48, zx128, cpc464 or cpc6128 \(or ZX_TARGET to 48 or 128\)'
    tb_account invalid
fi

if tl_shard; then
    tb_external
    tb_account external
fi

for game in $REPRO_GAMES; do
    tl_shard || continue
    tb_repro "$game"
    tb_account "$game@repro"
done

if [ "$FULL" = 1 ]; then
    while read -r game zx expect regex; do
        tl_shard || continue
        tb_forced "$game" "$zx" "$expect" "$regex"
        if [ -e "$RESULTS/$game@build$zx/build.cases" ]; then tb_account "$game@build$zx"; fi
    done < <(grep -vE '^[[:space:]]*(#|$)' tests/build/forced.txt)
else
    echo "===== B-21 (forced build48/build128) not run: FULL=1 only (make test-full)"
fi

tl_summary || rc=1
exit $rc

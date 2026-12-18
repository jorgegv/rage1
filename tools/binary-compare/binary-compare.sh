#!/bin/bash
#
# tools/binary-compare/binary-compare.sh (#334)
#
# Build ZX test games from a reference commit and from this tree, and compare
# every binary they produce byte for byte; where they differ, find why.
#
# Usage: tools/binary-compare/binary-compare.sh <ref> <workdir> [game...]
#   <ref>      reference commit, e.g. main
#   <workdir>  new or empty directory outside the tree (about 30 MB per game)
#   game...    games to compare (default: every ZX test game in games/ that
#              both trees have; a game whose first PLATFORM line in its
#              game_data/game_config/*.gdata names a cpc* platform is a CPC
#              game and skipped, the rule of the Makefile's test-game lists;
#              a CPC game named here is compared)
# Environment:
#   RUN        command prefix for every build, e.g. a slot wrapper
#              (RUN=~/bin/host-run.sh); builds run one at a time
#   BC_REF_CACHE  optional reference-build cache directory, outside the tree
#              (#384): <dir>/<toolchain>/<full ref sha>/<game>/ holds what a
#              successful reference build of that game left in
#              out/ref/<game>/; <toolchain> is a short hash of the resolved
#              path of the zcc on PATH and of its version banner line (a
#              z88dk change, or a switched z88dk symlink, starts a new cache;
#              the JSP gitlink is part of the ref commit).  When the entry is
#              there, it is copied to out/ref/<game>/ and the game is not
#              built at <ref>; otherwise the game is built as usual and, if
#              the build succeeded, stored (copied to a temporary directory
#              beside the entry, then renamed: a concurrent run sees a whole
#              entry or none; when two runs store the same entry, the first
#              stays).  A failed build is not stored.
#              Hits are reported on stderr; stdout and cmp-<game>.txt are the
#              same as without the cache.
#
# Both trees are copies in <workdir>: <ref> by 'git archive', this tree with
# its tracked and untracked files (uncommitted changes included); each gets
# external/jsp at the commit its own gitlink records.  Each game is built with
# 'make build-<game>' (LANG=C), and every file the build writes is kept in
# <workdir>/out/{ref,tree}/<game>/.
#
# Output: <workdir>/cmp-<game>.txt per game (see compare.sh: binaries, map
# section sizes, object section bytes, relocations, symbols, linked library
# modules), and one line per game on stdout:
#   <game>: IDENTICAL            every .bin (any case), .tap, .dsk, .cpc and
#                                .cdt the same (#410), and the CPC disc
#                                files GAME, MAIN and GAME.B<n> (#428)
#   <game>: DIFFERS <files>      the binaries that differ
#   <game>: BUILD FAILED ...     see out/{ref,tree}/<game>/build.log
# Exit status: 0 if all games are identical, 1 if any differs or fails.

set -u
HERE=$( cd "$( dirname "$0" )" && pwd )
TREE=$( cd "$HERE/../.." && pwd )
[ $# -ge 2 ] || { sed -n '5,/^[^#]/s/^# \{0,1\}//p' "$0" >&2; exit 2; }
REF=$1; WD=$2; shift 2
REF_SHA=$( git -C "$TREE" rev-parse --verify -q "$REF^{commit}" ) || { echo "no commit $REF" >&2; exit 2; }
mkdir -p "$WD" && WD=$( cd "$WD" && pwd ) || exit 2
case "$WD/" in "$TREE"/*) echo "workdir must be outside the tree" >&2; exit 2;; esac
[ -z "$( ls -A "$WD" )" ] || { echo "workdir $WD is not empty" >&2; exit 2; }
C=
if [ -n "${BC_REF_CACHE:-}" ]; then
    Z=$( command -v zcc ) || { echo "BC_REF_CACHE: no zcc on PATH" >&2; exit 2; }
    K=$( { readlink -f "$Z"; "$Z" 2>&1 | head -n 1; } | sha1sum | cut -c1-12 )
    mkdir -p "$BC_REF_CACHE/$K/$REF_SHA" && C=$( cd "$BC_REF_CACHE/$K/$REF_SHA" && pwd ) || exit 2
fi

# jsp_copy <dest> <jsp-commit>: external/jsp sources at that commit
jsp_copy() {
    mkdir -p "$1/external/jsp"
    [ -n "$2" ] && git -C "$TREE/external/jsp" archive "$2" | tar -C "$1/external/jsp" -xf -
}

echo "copying $REF ($REF_SHA) and this tree to $WD..."
mkdir -p "$WD/ref" "$WD/tree"
git -C "$TREE" archive "$REF_SHA" | tar -C "$WD/ref" -xf - || exit 1
jsp_copy "$WD/ref" "$( git -C "$TREE" ls-tree "$REF_SHA" external/jsp | awk '{print $3}' )" || exit 1
( cd "$TREE" && git ls-files -co --exclude-standard -z | grep -zv '^external/jsp$' | tar --null -T - -cf - ) | tar -C "$WD/tree" -xf - || exit 1
jsp_copy "$WD/tree" "$( git -C "$TREE" ls-files -s external/jsp | awk '{print $2}' )" || exit 1

# zx_games <tree>: the games in <tree>/games that do not declare a CPC
# PLATFORM (#389; CPC_DECLARED_GAMES in the Makefile, #375)
zx_games() {
    ( cd "$1/games" && for g in *; do
        p=$( grep -hE '^\s*PLATFORM\s+\w+\s*$' "$g"/game_data/game_config/*.gdata 2>/dev/null | head -1 | awk '{print tolower($2)}' )
        [ "${p#cpc}" != "$p" ] || echo "$g"
    done )
}
if [ $# -eq 0 ]; then
    set -- $( comm -12 <( zx_games "$WD/ref" ) <( zx_games "$WD/tree" ) )
fi

rc=0
for g in "$@"; do
    for t in ref tree; do
        if [ $t = ref ] && [ -n "$C" ] && [ -d "$C/$g" ]; then
            mkdir -p "$WD/out/ref" && cp -a "$C/$g" "$WD/out/ref/$g" || exit 1
            echo "$g: reference build from cache $C/$g" >&2
            continue
        fi
        ${RUN:-} env LANG=C "$HERE/build-collect.sh" "$WD/$t" "$g" "$WD/out/$t/$g" >/dev/null
        if [ $t = ref ] && [ -n "$C" ] && [ "$( cat "$WD/out/ref/$g/rc" )" = rc=0 ]; then
            n=$( mktemp -d "$C/.$g.XXXXXX" ) || exit 1
            { cp -a "$WD/out/ref/$g/." "$n/" && mv -T "$n" "$C/$g" 2>/dev/null; } || rm -rf "$n"
        fi
    done
    if [ "$( cat "$WD/out/ref/$g/rc" )" != rc=0 ] || [ "$( cat "$WD/out/tree/$g/rc" )" != rc=0 ]; then
        echo "$g: BUILD FAILED (ref $( cat "$WD/out/ref/$g/rc" ), tree $( cat "$WD/out/tree/$g/rc" ))"; rc=1; continue
    fi
    "$HERE/compare.sh" "$WD/out/ref/$g" "$WD/out/tree/$g" > "$WD/cmp-$g.txt" 2>&1
    d=$( grep -E '^(DIFF|ONLY-)' "$WD/cmp-$g.txt" | awk '{print $2}' | tr '\n' ' ' )
    if [ -z "$d" ]; then echo "$g: IDENTICAL"; else echo "$g: DIFFERS $d"; rc=1; fi
done
exit $rc

#!/usr/bin/env bash
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# Stages one tier U program variant for one target into a buildable game
# directory (doc/testing/TEST-PLAN.md 3.2, steps 1-3):
#
#   1. copies tests/units/common/, then the program's game_data/ and
#      game_src/, then variants/<variant>/game_data/ and game_src/ (files are
#      added or replaced whole); inserts the game_config.extra and hero.extra
#      fragments (common, program, variant, in that order) before
#      END_GAME_CONFIG / END_HERO; writes game_src/test_variant.h with
#      "#define TEST_VARIANT_<variant>"
#   2. rewrites (or inserts) the ZX_TARGET and SPRITE_ENGINE lines of
#      game_config/Game.gdata for the target; for a CPC target (the CPC
#      tier U programs, TEST-PLAN.md §6a) replaces the ZX_TARGET line with
#      PLATFORM cpc464 and sets SPRITE_ENGINE JSP and CPC_MODE
#   3. copies tests/lib/rt/*.c and *.h into the top level of game_src/
#
# usage: tests/lib/stage.sh <program> <variant> <target> <outdir>
#
#   <program>  directory name under tests/units/ (e.g. collision), or
#              under tests/cpcunits/ for a CPC target
#   <target>   48:sp1, 48:jsp, 128:sp1 or 128:jsp; CPC: cpc464:mono
#              (CPC_MODE 1_MONO) or cpc464:m1 (CPC_MODE 1)
#   <outdir>   the staged game directory; removed and created anew
#
# Fragments and the variant directory are optional. A fragment that sets
# ZX_TARGET or SPRITE_ENGINE, a final Game.gdata with more than one
# LOADING_SCREEN line, or a staged game without exactly one END_HERO is an
# error (the Makefiles read those three from the first matching line, datagen
# from the last).

set -euo pipefail

die() { echo "stage.sh: $*" >&2; exit 1; }

[ $# -eq 4 ] || die "usage: stage.sh <program> <variant> <target> <outdir>"
prog=$1 variant=$2 target=$3 out=$4

root=$(cd "$(dirname "$0")/../.." && pwd)
units="$root/tests/units"
case "$target" in
    48:sp1|48:jsp|128:sp1|128:jsp) pdir="$units/$prog" ;;
    cpc464:mono|cpc464:m1) pdir="$root/tests/cpcunits/$prog" ;;
    *) die "target must be 48:sp1, 48:jsp, 128:sp1, 128:jsp, cpc464:mono or cpc464:m1, not '$target'" ;;
esac
vdir="$pdir/variants/$variant"

[ "$prog" != common ] && [ -d "$pdir" ] || die "no test program '$prog' under ${pdir%/*}/"
[[ "$variant" =~ ^[A-Za-z0-9_]+$ ]] || die "bad variant name '$variant'"
zx_target=${target%%:*}
engine=${target#*:}
engine=${engine^^}

rm -rf "$out"
mkdir -p "$out/game_data" "$out/game_src"

# step 1: common, program, variant
for d in "$units/common" "$pdir" "$vdir"; do
    for sub in game_data game_src; do
        if [ -d "$d/$sub" ]; then cp -r "$d/$sub/." "$out/$sub/"; fi
    done
done

config="$out/game_data/game_config/Game.gdata"
[ -f "$config" ] || die "staged game has no game_data/game_config/Game.gdata"
mapfile -t heroes < <(grep -rlE '^[[:space:]]*END_HERO[[:space:]]*$' "$out/game_data" || true)
[ ${#heroes[@]} -eq 1 ] || die "staged game must have exactly one file with END_HERO, found ${#heroes[@]}"

# insert_fragment <fragment> <file> <END_KEYWORD>
insert_fragment() {
    local frag="$1" file="$2" end="$3"
    if grep -qE '^[[:space:]]*(ZX_TARGET|SPRITE_ENGINE|PLATFORM|CPC_MODE)([[:space:]]|$)' "$frag"; then
        die "$frag: fragments must not set ZX_TARGET, SPRITE_ENGINE, PLATFORM or CPC_MODE (stage.sh sets them)"
    fi
    grep -qE "^[[:space:]]*${end}[[:space:]]*\$" "$file" || die "$file: no $end line for $frag"
    # the fragment's lines go right before the (single) END line
    awk -v frag="$frag" -v end="$end" '
        $0 ~ "^[[:space:]]*" end "[[:space:]]*$" {
            while ((getline l < frag) > 0) print l
            close(frag)
        }
        { print }' "$file" > "$file.tmp"
    mv "$file.tmp" "$file"
}

for d in "$units/common" "$pdir" "$vdir"; do
    if [ -f "$d/game_config.extra" ]; then insert_fragment "$d/game_config.extra" "$config" END_GAME_CONFIG; fi
    if [ -f "$d/hero.extra" ]; then insert_fragment "$d/hero.extra" "${heroes[0]}" END_HERO; fi
done

echo "#define TEST_VARIANT_$variant" > "$out/game_src/test_variant.h"

# step 2: target; the first ZX_TARGET / SPRITE_ENGINE line is rewritten (the
# one the Makefiles read), or one is inserted after BEGIN_GAME_CONFIG
set_directive() {
    local key="$1" value="$2"
    if grep -qE "^[[:space:]]*$key([[:space:]]|\$)" "$config"; then
        [ "$(grep -cE "^[[:space:]]*$key([[:space:]]|\$)" "$config")" -eq 1 ] ||
            die "$config: more than one $key line"
        sed -i -E "s/^([[:space:]]*)$key([[:space:]].*)?\$/\\1$key\\t$value/" "$config"
    else
        sed -i -E "s/^([[:space:]]*BEGIN_GAME_CONFIG[[:space:]]*)\$/\\1\\n\\t$key\\t$value/" "$config"
    fi
}
case "$target" in
    cpc464:*)
        # the CPC game: its platform instead of the ZX target
        sed -i -E '/^[[:space:]]*ZX_TARGET([[:space:]]|$)/d' "$config"
        set_directive PLATFORM cpc464
        set_directive SPRITE_ENGINE JSP
        if [ "$target" = cpc464:mono ]; then set_directive CPC_MODE 1_MONO; else set_directive CPC_MODE 1; fi
        ;;
    *)
        set_directive ZX_TARGET "$zx_target"
        set_directive SPRITE_ENGINE "$engine"
        ;;
esac
[ "$(grep -cE '^[[:space:]]*LOADING_SCREEN([[:space:]]|$)' "$config")" -le 1 ] ||
    die "$config: more than one LOADING_SCREEN line"

# step 3: rt library at the top level of game_src (the only sources compiled
# into the main binary)
cp "$root"/tests/lib/rt/*.c "$root"/tests/lib/rt/*.h "$out/game_src/"

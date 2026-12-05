#!/bin/bash
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# Compiles tests/lib/offsets.c against the build currently in build/ (run it
# right after "make build", before the next build) with the same rule and
# flags as the game's own C files, and copies the listing to OUTDIR as
# offsets.c.lis. jdspp.pl --offsets reads the constants from that listing
# (TEST-PLAN.md 3.6).
#
# usage: tests/lib/offsets.sh <48|128> <outdir>

set -euo pipefail

die() { echo "offsets.sh: $*" >&2; exit 1; }

[ $# -eq 2 ] || die "usage: offsets.sh <48|128> <outdir>"
target=$1
case "$target" in 48|128) ;; *) die "target must be 48 or 128, not '$target'" ;; esac
[ -d "$2" ] || die "output directory '$2' does not exist"
outdir=$(realpath "$2")

cd "$(dirname "$0")/../.."
[ -f build/generated/features.h ] || die "no build found in build/ (run make build first)"

# build/offsets/ is outside every source wildcard of the Makefiles, so the
# file can never be compiled into a game
rm -rf build/offsets
mkdir -p build/offsets
cp tests/lib/offsets.c build/offsets/
LANG=C make -s -f "Makefile-$target" build/offsets/offsets.o > build/offsets/make.log 2>&1 ||
    { cat build/offsets/make.log >&2; die "compilation of offsets.c failed"; }
cp build/offsets/offsets.c.lis "$outdir/offsets.c.lis"
rm -rf build/offsets

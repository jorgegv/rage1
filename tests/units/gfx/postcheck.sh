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

# tests/units/gfx/postcheck.sh <variant> <target> <run dir> (TEST-PLAN.md 3.3)
#
# U-gfx-01 (variant full): the guest's game-event trace (EV lines of
# magic.out) must equal ref/U-gfx-01.ev, the expected sequence written by
# hand from the game data (TEST-PLAN.md 6.17): every target is compared
# with the same file. Writes <run dir>/U-gfx-01.ev. Other variants: nothing.

set -euo pipefail

v=$1 dir=$3
[ "$v" = full ] || exit 0

here=$(dirname "$0")
. "$here/../../lib/testlib.sh"

tl_ev_lines "$dir/magic.out" >"$dir/U-gfx-01.ev"
if cmp -s "$here/ref/U-gfx-01.ev" "$dir/U-gfx-01.ev"; then
    echo "CASE U-gfx-01 PASS"
else
    echo "CASE U-gfx-01 FAIL trace: $(paste -sd, "$dir/U-gfx-01.ev") want: $(paste -sd, "$here/ref/U-gfx-01.ev")"
fi

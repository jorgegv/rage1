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

# POSTCHECK of I-default-trace and I-default_jsp-trace (TEST-PLAN.md 3.8, 7):
#
#   postcheck.sh <run dir>      (the test ID is the run directory's name)
#
# The run's game-event trace (trace.ev, the EV lines of tests/lib/tier-i.jds)
# must equal trace.ref, the pair's one reference, line by line ("#" comment
# lines of trace.ref skipped). Prints the CASE line; the first difference is
# its detail.

set -euo pipefail

run=$1
id=$(basename "$run")
ref="$(dirname "$0")/trace.ref"

if [ ! -f "$run/trace.ev" ]; then
    echo "CASE $id FAIL no trace.ev in $run"
    exit 0
fi
diff=$(diff <(grep -v '^#' "$ref") "$run/trace.ev" | grep -m1 -E '^[<>]' || true)
if [ -z "$diff" ]; then
    echo "CASE $id PASS $(grep -c '' "$run/trace.ev") events"
else
    echo "CASE $id FAIL first difference ('<' reference, '>' run): $diff"
fi

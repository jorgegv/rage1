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
# Three cases (D-101, #214; #199): trace.jds ends with the line "TRACE
# verdict fin F step S probe N R isr I" (fin 1: the walk is done, 2: the
# D-101 freeze probe fired; N calls of the #199 probe, R of them in an
# already handled frame):
#   <id>-probe  the #199 probe measured at least 20 calls, at most 1 in 20
#               of them in an already handled frame (FAIL: a D-54 regression)
#   <id>-isr    the ISR keeps running (the D-101 freeze probe)
#   <id>        the run's game-event trace (trace.ev, the EV lines of
#               tests/lib/tier-i.jds) equals trace.ref, the pair's one
#               reference, line by line ("#" comment lines skipped); the
#               first difference is the detail.
# Whether a correct build freezes depends on its code layout (D-101 is a lost
# interrupt), so the freeze is not XFAIL-listed in test.conf: when the freeze
# probe fired, <id>-isr and <id> (a truncated trace is not compared) report
# the in-guest verdict XFAIL #214 (TEST-PLAN.md 3.3). A build the #199 probe
# judges miscompiled cannot show D-101: there <id>-isr is SKIP #199 (and so
# would be a blocked <id>); <id> is still judged.

set -euo pipefail

run=$1
id=$(basename "$run")
ref="$(dirname "$0")/trace.ref"

v=$(sed -nE 's/^.*\] TRACE verdict (fin [0-9]+ step [0-9]+ probe [0-9]+ [0-9]+ isr [0-9]+).*$/\1/p' "$run/run.log" 2>/dev/null | tail -1 || true)
if [ -z "$v" ]; then
    echo "CASE $id-probe FAIL no TRACE verdict line in run.log"
    echo "CASE $id-isr FAIL no TRACE verdict line in run.log"
    echo "CASE $id FAIL no TRACE verdict line in run.log"
    exit 0
fi
read -r _ fin _ step _ n rep _ isr <<<"$v"

if [ "$n" -ge 20 ]; then
    if [ $((rep * 20)) -gt "$n" ]; then
        echo "CASE $id-probe FAIL D-54 (#199) regression: $rep of $n guarded calls in an already handled frame"
    else
        echo "CASE $id-probe PASS $rep of $n guarded calls in an already handled frame"
    fi
else
    echo "CASE $id-probe FAIL only $n guarded calls measured"
fi

m199=0
if [ "$n" -ge 20 ] && [ $((rep * 20)) -gt "$n" ]; then m199=1; fi

if [ "$fin" = 2 ]; then
    if [ "$m199" = 1 ]; then
        echo "CASE $id-isr SKIP #199 probe: per-frame guard miscompiled ($rep of $n repeats), yet no interrupt since frame $isr (step $step)"
        echo "CASE $id SKIP #199 probe: per-frame guard miscompiled, blocked at step $step (see $id-isr)"
    else
        echo "CASE $id-isr XFAIL #214 D-101: the game froze at step $step, no interrupt since frame $isr"
        echo "CASE $id XFAIL #214 blocked by the D-101 freeze at step $step (trace not compared)"
    fi
    exit 0
fi
if [ "$m199" = 1 ]; then
    echo "CASE $id-isr SKIP #199 probe: per-frame guard miscompiled ($rep of $n repeats), the ISR-dependent timing of D-101 is not exercised"
else
    echo "CASE $id-isr PASS"
fi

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

#!/bin/bash
# build-collect.sh <tree> <game> <outdir> (#334, used by binary-compare.sh):
# 'make build-<game>' in <tree>, then copy every file the build wrote to
# <outdir>/tree/ (same relative paths); build log in <outdir>/build.log,
# "rc=<exit status>" in <outdir>/rc.
set -u
T=$1; G=$2; O=$3
rm -rf "$O"; mkdir -p "$O"
cd "$T" || exit 1
make -s clean >/dev/null 2>&1
M=$( mktemp -p "$O" .marker.XXXX ); sleep 1
make -s "build-$G" > "$O/build.log" 2>&1; rc=$?
echo "rc=$rc" > "$O/rc"
find . -type f -newer "$M" -print0 | while IFS= read -r -d '' f; do
    mkdir -p "$O/tree/$( dirname "$f" )"; cp -p "$f" "$O/tree/$f"
done
rm -f "$M"
echo "$G in $T: rc=$rc"

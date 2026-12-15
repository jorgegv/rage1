#!/bin/bash

# B3-3: accept an explicit --mmap <file> argument so the script can
# validate per-platform mmap.inc variants (e.g. mmap-cpc-flat.inc,
# mmap-cpc-banked.inc). The legacy positional form
# `check_mmap_sections.sh <map_file> <mmap_inc_file>` is still
# accepted as a silent permanent alias. The default mmap is the
# canonical ZX 128 file `mmap.inc` so existing call sites that omit
# --mmap keep working byte-identically.

set -euo pipefail

usage() {
    cat <<EOF >&2
usage: $0 [--mmap <mmap_inc_file>] <map_file>
       $0 <map_file> <mmap_inc_file>   # legacy positional form
EOF
    exit 1
}

MMAP_INC="mmap.inc"
MAP_FILE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --mmap)
            shift
            [ $# -gt 0 ] || usage
            MMAP_INC="$1"
            shift
            ;;
        --mmap=*)
            MMAP_INC="${1#--mmap=}"
            shift
            ;;
        -h|--help)
            usage
            ;;
        --)
            shift
            break
            ;;
        -*)
            echo "** unknown option: $1" >&2
            usage
            ;;
        *)
            break
            ;;
    esac
done

# Remaining positional args
if [ $# -eq 1 ]; then
    MAP_FILE="$1"
elif [ $# -eq 2 ]; then
    # legacy: <map_file> <mmap_inc_file>
    MAP_FILE="$1"
    MMAP_INC="$2"
else
    usage
fi

if [ ! -f "$MAP_FILE" ]; then
    echo "** map file not found: $MAP_FILE" >&2
    exit 1
fi
if [ ! -f "$MMAP_INC" ]; then
    echo "** mmap include file not found: $MMAP_INC" >&2
    exit 1
fi

# z80asm finds the files mmap.inc includes ("../../clib_code.inc", etc.) in
# the include path zcc gives it for the zx target (-clib=sdcc_iy):
# <z88dk>/libsrc/_DEVELOPMENT/target/zx.  zcc takes <z88dk> from ZCCCFG
# (<z88dk>/lib/config) if it is set; else it is the source tree zcc runs
# from (<bin>/..) or the installed one (<bin>/../share/z88dk after
# make install), whichever has the include directory
if [ -n "${ZCCCFG:-}" ]; then
	CANDIDATES=( "$ZCCCFG/../.." )
else
	ZCC_BIN_DIR="$( dirname "$( command -v zcc || echo . )" )"
	CANDIDATES=( "$ZCC_BIN_DIR/.." "$ZCC_BIN_DIR/../share/z88dk" )
fi
INCLUDE_DIR=
for dir in "${CANDIDATES[@]}"; do
	if [ -d "$dir/libsrc/_DEVELOPMENT/target/zx" ]; then
		INCLUDE_DIR="$dir/libsrc/_DEVELOPMENT/target/zx"
		break
	fi
done
if [ -z "$INCLUDE_DIR" ]; then
	echo "** Cannot find z88dk's libsrc/_DEVELOPMENT/target/zx in: ${CANDIDATES[*]}" >&2
	exit 1
fi

# prints the sections declared in a memory map file and in the files it
# includes
mmap_sections() {
	local file="$1" word arg
	while read -r word arg _; do
		case "${word,,}" in
			section)
				echo "$arg"
				;;
			include)
				arg="${arg//\"/}"
				if [ ! -r "$INCLUDE_DIR/$arg" ]; then
					echo "** Cannot find '$arg' (included from $file) in $INCLUDE_DIR" >&2
					exit 1
				fi
				mmap_sections "$INCLUDE_DIR/$arg"
				;;
		esac
	done < "$file"
}

DECLARED=$( mmap_sections "$MMAP_INC" )

SECTIONS=$( grep '; addr,' "$MAP_FILE" | cut -f2 -d\; | awk 'BEGIN{ FS = "," }; {print $5}' | sort | uniq )

errors=0
for section in $SECTIONS; do
    if ! grep -qixF "$section" <<< "$DECLARED" ; then
        echo "** Section '$section' is not present in $MMAP_INC"
        errors=$(( errors + 1 ))
    fi
done

[ "$errors" -eq 0 ]

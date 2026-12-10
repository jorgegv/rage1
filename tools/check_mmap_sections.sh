#!/bin/bash

set -euo pipefail

if [ $# != 2 ]; then
	echo "usage: $0 <map_file> <mmap_inc_file>"
	exit 1
fi

MAP_FILE="$1"
MMAP_INC="$2"

# z80asm finds the files mmap.inc includes ("../../clib_code.inc", etc.) in
# the include path zcc gives it for the zx target (-clib=sdcc_iy):
# <z88dk>/libsrc/_DEVELOPMENT/target/zx.  zcc takes <z88dk> from ZCCCFG
# (<z88dk>/lib/config) if it is set, else from where it is installed
if [ -n "${ZCCCFG:-}" ]; then
	Z88DK_DIR="$ZCCCFG/../.."
else
	Z88DK_DIR="$( dirname "$( command -v zcc )" )/.."
fi
INCLUDE_DIR="$Z88DK_DIR/libsrc/_DEVELOPMENT/target/zx"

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

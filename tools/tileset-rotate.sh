#!/bin/bash
# Rotates a PNG file and its associated TILEDEF file

if [ $# != 2 ]; then
	echo "usage: $0 <-r|-l> <png_tile_set>"
	exit 1
fi

ROTATE="$1"
TILESET="$2"

BASEDIR="$( dirname "$( realpath "$0" )" )"
TILEDEF_ROTATE="$BASEDIR/tiledef-rotate.pl"

TILESET_WIDTH=$(( $( perl -MGD::Image -e "print GD::Image->newFromPng('$TILESET')->width;" ) / 8 ))
TILESET_HEIGHT=$(( $( perl -MGD::Image -e "print GD::Image->newFromPng('$TILESET')->height;" ) / 8 ))

# writes the tileset transformed by a GD method (copyRotate90 turns clockwise,
# copyRotate270 counter-clockwise); GD does not copy the
# transparent colour, and it writes the alpha of the pixels only if told to
# (not both: with alpha, it does not write the transparent colour)
transform_png() {
	perl -MGD::Image -e "\$in = GD::Image->newFromPng('$TILESET',1); \$out = \$in->$1; \$out->transparent( \$in->transparent ); \$out->saveAlpha( \$in->transparent < 0 ? 1 : 0 ); print \$out->png;"
}

TILEDEF_BASE="$( basename "$TILESET" .png)"
TILEDEF="${TILEDEF_BASE}.tiledef"

if [ "$ROTATE" == "-r" ]; then
	ROTATED="$( basename "$TILESET" .png )_rr.png"
	transform_png copyRotate90 > "$ROTATED"
	if [ -f "$TILEDEF" ]; then
		$TILEDEF_ROTATE -r -W "$TILESET_WIDTH" -H "$TILESET_HEIGHT" "$TILEDEF" > "${TILEDEF_BASE}_rr.tiledef"
	fi
elif [ "$ROTATE" == "-l" ]; then
	ROTATED="$( basename "$TILESET" .png )_rl.png"
	transform_png copyRotate270 > "$ROTATED"
	if [ -f "$TILEDEF" ]; then
		$TILEDEF_ROTATE -l -W "$TILESET_WIDTH" -H "$TILESET_HEIGHT" "$TILEDEF" > "${TILEDEF_BASE}_rl.tiledef"
	fi
else
	echo "  -r or -l is mandatory"
	exit 1
fi

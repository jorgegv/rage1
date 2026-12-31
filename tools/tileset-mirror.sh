#!/bin/bash
# Mirrors a PNG file and its associated TILEDEF file

if [ $# != 2 ]; then
	echo "usage: $0 <-h|-v> <png_tile_set>"
	exit 1
fi

MIRROR="$1"
TILESET="$2"

BASEDIR="$( dirname "$( realpath "$0" )" )"
TILEDEF_MIRROR="$BASEDIR/tiledef-mirror.pl"

TILESET_WIDTH=$(( $( perl -MGD::Image -e "print GD::Image->newFromPng('$TILESET')->width;" ) / 8 ))
TILESET_HEIGHT=$(( $( perl -MGD::Image -e "print GD::Image->newFromPng('$TILESET')->height;" ) / 8 ))

# writes the tileset transformed by a GD method; GD does not copy the
# transparent colour, and it writes the alpha of the pixels only if told to
# (not both: with alpha, it does not write the transparent colour)
transform_png() {
	perl -MGD::Image -e "\$in = GD::Image->newFromPng('$TILESET',1); \$out = \$in->$1; \$out->transparent( \$in->transparent ); \$out->saveAlpha( \$in->transparent < 0 ? 1 : 0 ); print \$out->png;"
}

TILEDEF_BASE="$( basename "$TILESET" .png)"
TILEDEF="${TILEDEF_BASE}.tiledef"

if [ "$MIRROR" == "-h" ]; then
	MIRRORED="$( basename "$TILESET" .png )_mh.png"
	transform_png copyFlipHorizontal > "$MIRRORED"
	if [ -f "$TILEDEF" ]; then
		$TILEDEF_MIRROR -h -W "$TILESET_WIDTH" -H "$TILESET_HEIGHT" "$TILEDEF" > "${TILEDEF_BASE}_mh.tiledef"
	fi
elif [ "$MIRROR" == "-v" ]; then
	MIRRORED="$( basename "$TILESET" .png )_mv.png"
	transform_png copyFlipVertical > "$MIRRORED"
	if [ -f "$TILEDEF" ]; then
		$TILEDEF_MIRROR -v -W "$TILESET_WIDTH" -H "$TILESET_HEIGHT" "$TILEDEF" > "${TILEDEF_BASE}_mv.tiledef"
	fi
else
	echo "  -h or -v is mandatory"
	exit 1
fi

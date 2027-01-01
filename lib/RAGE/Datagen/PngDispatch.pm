package RAGE::Datagen::PngDispatch;

################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################
##
## RAGE::Datagen::PngDispatch — per-platform PNG asset dispatcher for datagen
## (Task 6, Stage 2 extraction).  Moved verbatim from tools/datagen.pl; the only
## edits are the mechanical scaffold bindings needed to run from this package:
##   * the shared PNG-pipeline subs (provided by RAGE::PNGFileUtils, which
##     declares no package of its own and so installs into main::) are called
##     fully-qualified as `main::<sub>`;
##   * the RAGE::Datagen::Context object ($ctx) is the first positional arg, as in
##     the other datagen modules; the routes do not read it.
## These bind to the same subs/state as the in-line version, so emitted bytes
## are byte-identical.
##
################################################################################

use strict;
use warnings;
use utf8;

use Exporter 'import';
our @EXPORT_OK = qw( dispatch_png_asset_handling );

# A3-1: per-platform dispatch seam for PNG-driven BTile / sprite asset
# handling.  Both ZX and CPC route the parse-time PNG work through the shared
# RAGE::PNGFileUtils 1bpp pipeline; the platform-specific per-cell repacking
# (ZX 8-byte cells vs CPC mode-1 16-byte cells) is done later by the
# RAGE::AssetBackend at generation time.
#
# Usage:
#   my $png  = dispatch_png_asset_handling($ctx, $platform, 'load_png_file', $path);
#   my $data = dispatch_png_asset_handling($ctx, $platform, 'png_to_pixels_and_attrs',
#                                          $png, $x, $y, $w, $h);
#
# Dispatch keys:
#   /^zx/, /^cpc/ — route to existing RAGE::PNGFileUtils:: subs, the CPC in
#             every CPC_MODE.
#   default — die: "Unknown platform '<name>'".
sub dispatch_png_asset_handling {
    my ( undef, $platform, $fn, @args ) = @_;

    defined( $platform ) or
        die "dispatch_png_asset_handling: platform is undefined\n";
    defined( $fn ) or
        die "dispatch_png_asset_handling: function name is undefined\n";

    # CPC_MODE 1_MONO (#343): JSP draws the ZX 1 bpp cells, so the PNG
    # assets take the ZX route.  CPC_MODE 1 (#352) takes it too: the ZX
    # pixels and attributes are packed in the pens of their colours later,
    # by the mode 1 asset backend.  CPC_MODE 2 (#430) draws the ZX 1 bpp
    # cells as they are.  CPC_MODE 0 (#431) and 0_IMASK (#432) draw CPC art
    # only, so the ZX art read here is not drawn.
    if ( $platform =~ /^(zx|cpc)/ ) {
        # thin pass-through to the PNG-utility subs
        # provided by RAGE::PNGFileUtils.  Note the module declares
        # no `package` of its own, so its subs are installed into
        # main::; we therefore resolve by symbolic name in main::.
        # All current call sites use one of:
        #   load_png_file, png_rotate, png_hmirror, png_vmirror,
        #   map_png_colors_to_zx_colors, png_to_pixels_and_attrs,
        #   pick_pixel_data_by_color_from_png
        my $code = main->can( $fn ) or
            die "dispatch_png_asset_handling: no PNG-asset sub '$fn' " .
                "(expected from RAGE::PNGFileUtils)\n";
        return $code->( @args );
    }

    die "Unknown platform '$platform' in dispatch_png_asset_handling\n";
}

1;

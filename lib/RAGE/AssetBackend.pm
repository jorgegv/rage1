package RAGE::AssetBackend;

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
## RAGE::AssetBackend — registry/factory for datagen's per-platform asset
## generation backends (Task 5).  Each backend owns the platform-specific
## translation of sprite/tile graphics into the target's byte layout.  ZX is
## the first backend (byte-identical to the pre-refactor output); CPC mode 1 is
## the second.  Future CPC modes (0, 2) drop in as additional backends.
##
##   my $be = RAGE::AssetBackend->create( platform => 'cpc' );  # or 'zx'
##   my ( $data, $offsets ) = $be->sprite_frame_data( $sprite );
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::AssetBackend::ZX;
use RAGE::AssetBackend::CPCMode1;

# create( platform => 'zx' | 'cpc', cpc_mode => <CPC_MODE>, colours => <obj> )
# -> backend object.  CPC_MODE 1_MONO (#343) draws the ZX 1 bpp cells on
# mode 1, and CPC_MODE 2 (#430) draws them as they are (mode 2's byte is the
# ZX one), so both get the ZX backend; any other CPC mode gets the mode 1
# backend, which packs the pens of the game's colours when given them
# (RAGE::Datagen::CpcColours, CPC_MODE 1, #352), and graph-only sprites in
# CPC_MODE 1_IMASK (#399); CPC_MODE 0 (#431) gets it in mode 0, which
# packs the pens of the game's CPC art in 4 bpp cells, and 0_IMASK (#432)
# too, with graph-only sprites.
sub create {
    my ( $class, %opt ) = @_;
    my $platform = $opt{'platform'} || 'zx';
    if ( $platform eq 'cpc' and ( $opt{'cpc_mode'} // '' ) !~ /^(1_MONO|2)$/ ) {
        return RAGE::AssetBackend::CPCMode1->new( %opt, ( ( $opt{'cpc_mode'} // '' ) =~ /^0(_IMASK)?$/ ) ? ( mode => 0 ) : () );
    }
    return RAGE::AssetBackend::ZX->new( %opt );
}

1;

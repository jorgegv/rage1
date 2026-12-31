package RAGE::AssetBackend::CPCMode1;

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
## RAGE::AssetBackend::CPCMode1 — Amstrad CPC mode-1 asset-generation backend
## (Task 5).  Produces JSP-CPC mode-1 (2bpp, 16 bytes/cell) sprite frame bytes
## from a sprite's ASCII PIXELS/MASK, using the RAGE::CPCGfx packing core
## (with mode => 0, CPC_MODE 0, #431: mode 0, 4bpp, 32 bytes/cell, from the
## CPC PNG art only)
## (copied/adapted from JSP's gfxgen.pl --platform cpc).  Byte format kept
## JSP-compatible: tests/tools/T-cpcgfx-01.t.
##
## NOTE: ZX-side correctness is verified now (byte-identical gate); the CPC
## frame layout / stride is verified end-to-end at R9 (build minimal_cpc on
## GFX_BACKEND=jsp + run in Caprice32).
##
################################################################################

use strict;
use warnings;
use utf8;

use RAGE::CPCGfx;

sub new {
    my ( $class, %opt ) = @_;
    return bless { mode => 1, %opt }, $class;
}

# Mode-1 pixel cell = 16 bytes (2 byte-columns x 8 lines); Mode-0 = 32.
sub bytes_per_cell {
    my $self = shift;
    return ( ( $self->{'mode'} == 1 ) ? 2 : 4 ) * 8;
}

# Compile a BTile's ASCII PIXELS into per-cell CPC mode-1 byte arrays
# (16 bytes/cell, graph-only, column-major pixel-cell), row-major per frame —
# the JSP_CELL_BYTES layout jsp_draw_background_tile expects.  Returns an
# arrayref of per-cell byte arrays; btiles carry no mask.  Without colours
# (new( colours => ... )), 2-colour: pen 0 = bg, pen 1 = fg.  With the game's
# colours (CPC_MODE 1, #352): each cell's set pixels in the pen of its ink and
# clear ones in the pen of its paper; or the pens of its CPC PNG art (#354).
sub btile_cell_bytes {
    my ( $self, $tile ) = @_;
    my $rows   = $tile->{'rows'};
    my $cols   = $tile->{'cols'};
    my $frames = $tile->{'frames'} || 1;
    my $mode   = $self->{'mode'};
    my $colours = $self->{'colours'};
    my $cellbytes = $self->bytes_per_cell();
    $self->_check_mode0_art( $tile, 'BTile' ) if $mode == 0 and $colours;
    _check_cpc_png( $tile, 'BTile' ) if $colours and $tile->{'cpc_png'};
    my @pixel_bytes;
    foreach my $frm ( 0 .. ( $frames - 1 ) ) {
        my @lines = ( $frm * $rows * 8 ) .. ( ( $frm + 1 ) * $rows * 8 - 1 );
        # the ZX art, none with CPC art (#440: it may have none)
        my @pix = ( $colours and $tile->{'cpc_png'} ) ? () : map { _collapse( $_ ) } @{ $tile->{'pixels'} }[ @lines ];
        my ( $pen, $transp );
        if ( $colours and $tile->{'cpc_png'} ) {
            ( $pen, $transp ) = ( $colours->png_pens( $tile, 'BTile', \@lines ), [] );
        } elsif ( $colours ) {
            my @attrs = @{ $tile->{'attr'} || $tile->{'png_attr'} }[ ( $frm * $rows * $cols ) .. ( ( $frm + 1 ) * $rows * $cols - 1 ) ];
            my @cell_pens = map { [ $colours->attr_pens( $_ ) ] } @attrs;
            $pen = [ map {
                my $y = $_;
                my @pc = split( //, $pix[ $y ] );
                [ map { $cell_pens[ int( $y / 8 ) * $cols + int( $_ / 8 ) ][ $pc[ $_ ] eq '#' ? 0 : 1 ] } 0 .. $#pc ]
            } 0 .. $#pix ];
            $transp = [];
        } else {
            ( $pen, $transp ) = RAGE::CPCGfx::grids_from_ascii( \@pix, undef );
        }
        my $bytes = RAGE::CPCGfx::tile_bytes( $pen, $transp, $cols, $rows, $mode );
        foreach my $c ( 0 .. ( $rows * $cols - 1 ) ) {
            push @pixel_bytes, [ @{ $bytes }[ ( $c * $cellbytes ) .. ( ( $c + 1 ) * $cellbytes - 1 ) ] ];
        }
    }
    return \@pixel_bytes;
}

# CPC_MODE 0 (#431) and 0_IMASK (#432) draw CPC PNG art only: the ZX 1 bpp
# art (PIXELS, MASK, ATTR) has 2 colours a cell, and nothing says which of the
# 16 pens.  Checked with the game's colours, as datagen gives them; without
# them, the 2-colour mode 0 packing stays (T-cpcgfx-01 compares it with JSP's
# tool)
sub _check_mode0_art {
    my ( $self, $obj, $what ) = @_;
    $obj->{'cpc_png'} or
        die sprintf( "%s '%s': CPC_MODE %s draws CPC art only, and it has none: give it CPC_PNG_DATA\n",
            $what, $obj->{'name'}, $self->{'cpc_mode'} // '0' );
}

# CPC PNG art (#354) must cover the whole BTile or sprite, all its frames:
# COLS*8 pixels wide, ROWS*8*FRAMES lines
sub _check_cpc_png {
    my ( $obj, $what ) = @_;
    my $png = $obj->{'cpc_png'};
    my ( $w, $h ) = ( $obj->{'cols'} * 8, $obj->{'rows'} * 8 * ( $obj->{'frames'} || 1 ) );
    ( scalar( @$png ) == $h and not grep { scalar( @$_ ) != $w } @$png ) or
        die sprintf( "%s '%s': CPC_PNG_DATA gives %dx%d pixels, it needs %dx%d (COLS*8 x ROWS*8*FRAMES)\n",
            $what, $obj->{'name'}, scalar( @{ $png->[0] || [] } ), scalar( @$png ), $w, $h );
}

# Collapse datagen's 2-char-per-pixel ASCII row ('..'=off, else=on) to a
# 1-char-per-pixel row ('.'/'#') that RAGE::CPCGfx::grids_from_ascii expects.
sub _collapse {
    my $row = shift;
    $row =~ s/(..)/ $1 eq '..' ? '.' : '#' /ge;
    return $row;
}

# Build the flat sprite data-byte array + per-frame start offsets.  Each frame
# is packed independently (column-major, mask2 interleaved, 8 transparent
# pre-rows + 8-line inter-column gap = the RAGE1/JSP sub-cell-Y layout); the
# frame pointer points PAST the pre-rows (at the body), like gfxgen.pl's label.
# CPC_MODE 1_IMASK (#399) and 0_IMASK (#432): graph bytes only, as gfxgen.pl
# --gfx-type sprite_imask packs them: JSP draws pen 0 transparent, the mask
# is not used.
sub sprite_frame_data {
    my ( $self, $sprite ) = @_;
    my $rows   = $sprite->{'rows'};
    my $cols   = $sprite->{'cols'};
    my $frames = $sprite->{'frames'};
    my $mode   = $self->{'mode'};
    my $colours = $self->{'colours'};
    $self->_check_mode0_art( $sprite, 'Sprite' ) if $mode == 0 and $colours;
    _check_cpc_png( $sprite, 'Sprite' ) if $colours and $sprite->{'cpc_png'};

    my $imask = ( ( $self->{'cpc_mode'} // '' ) =~ /^[01]_IMASK$/ );

    my @data;
    my @frame_offsets;
    my $pre_bytes = 8 * ( $imask ? 1 : 2 );   # 8 transparent pre-rows, 2 bytes/line (mask2), 1 (imask)

    foreach my $frm ( 0 .. ( $frames - 1 ) ) {
        # this frame's PIXELS/MASK rows (rows*8 lines), collapsed to 1 char/px
        my @lines = ( $frm * $rows * 8 ) .. ( ( $frm + 1 ) * $rows * 8 - 1 );
        my ( $pen, $transp );
        if ( $colours and $sprite->{'cpc_png'} ) {
            # CPC PNG art (#354): its pens, the mask colour transparent
            $pen = $colours->png_pens( $sprite, 'Sprite', \@lines, $sprite->{'cpc_png_mask'} );
            $transp = [ map { [ map { defined( $_ ) ? 0 : 1 } @$_ ] } @$pen ];
        } else {
            my @pix = map { _collapse( $_ ) } @{ $sprite->{'pixels'} }[ @lines ];
            my @msk = map { _collapse( $_ ) } @{ $sprite->{'mask'} }[ @lines ];
            ( $pen, $transp ) = RAGE::CPCGfx::grids_from_ascii( \@pix, \@msk );
            # CPC_MODE 1 (#352): set pixels in the sprite's pen, clear ones pen 0
            if ( $colours ) {
                # a pixel set in both PIXELS and MASK (#373): ZX draws it in
                # ink, (background AND mask) OR graphic; here the background
                # pen OR the sprite pen would give a third colour
                foreach my $y ( 0 .. $#$pen ) {
                    foreach my $x ( grep { $pen->[ $y ][ $_ ] and $transp->[ $y ][ $_ ] } 0 .. $#{ $pen->[ $y ] } ) {
                        die sprintf( "Sprite '%s': frame %d, row %d, column %d: pixel set in both PIXELS and MASK, which CPC_MODE %s cannot draw (the background pen OR the sprite pen would give a third colour): clear it in one of them\n",
                            $sprite->{'name'}, $frm, $y, $x, $self->{'cpc_mode'} // '1' );
                    }
                }
                my $sp = $colours->sprite_pen( $sprite );
                $pen = [ map { [ map { $_ ? $sp : 0 } @$_ ] } @$pen ];
            }
        }
        # CPC_MODE 1_IMASK and 0_IMASK (#441): JSP draws pen 0 transparent,
        # so an opaque pixel in pen 0 shows the background; once a frame, also
        # when the sprite is in several datasets.  CPC art (CPC_PNG_DATA)
        # only (#448): the MASK outline of ZX art is pen 0 by design, not a
        # slip in the art.  With the game's colours, as datagen gives them
        # (T-cpcgfx-01 packs nameless sprites without them)
        if ( $imask and $colours and $sprite->{'cpc_png'} and not $self->{'pen0_warned'}{ $sprite->{'name'} }{ $frm }++ ) {
            my @p0 = map { my $y = $_; map { [ $y, $_ ] } grep { defined( $pen->[ $y ][ $_ ] ) and not $pen->[ $y ][ $_ ] and not $transp->[ $y ][ $_ ] } 0 .. $#{ $pen->[ $y ] } } 0 .. $#$pen;
            warn sprintf( "Sprite '%s': frame %d: %d opaque pixel%s in pen 0, which CPC_MODE %s draws transparent (the first at row %d, column %d)\n",
                $sprite->{'name'}, $frm, scalar( @p0 ), ( @p0 == 1 ? '' : 's' ), $self->{'cpc_mode'}, @{ $p0[0] } ) if @p0;
        }
        my $bytes = RAGE::CPCGfx::sprite_frame_bytes(
            $pen, $transp, $cols, $rows, $mode,
            mask => !$imask, extra_top => 1, extra_bottom => 1 );
        push @frame_offsets, scalar( @data ) + $pre_bytes;   # point past pre-rows
        push @data, @$bytes;
    }
    return ( \@data, \@frame_offsets );
}

1;

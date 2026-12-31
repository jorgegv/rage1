package RAGE::CpcLoadingScreen;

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
## RAGE::CpcLoadingScreen - a CPC loading screen (#381) from a PNG, for
## datagen (LOADING_SCREEN PNG=... on a CPC platform) and
## tools/png2cpcscr.pl.
##
##   my ( $screen, $inks ) = cpc_loading_screen( $png_file, $mode );
##   write_cpc_loading_screen( $png_file, $scr_file, $inks_file, $mode );
##
## $mode is the CPC screen mode of the loading screen (#442): 0, 1 (when not
## given) or 2, LOADING_SCREEN CPC_MODE=..., whatever the game's own mode.
## The PNG is a screen in that mode: 160x200 pixels and at most 16 colours
## in mode 0, 320x200 and 4 in mode 1, 640x200 and 2 in mode 2, each read
## as the nearest CPC firmware colour (levels 0x00, 0x80, 0xFF), and a
## transparent pixel as black.  Pens are
## given by use: pen 0 is the colour most pixels have (the border too),
## then the others; a tie goes to the lower firmware colour.
##
## $screen: the 16384 bytes of the screen at 0xC000, as the firmware lays it
## out after MODE <mode> (line y at 0xC000 + (y % 8) * 0x800 + (y / 8) * 80;
## the 48 bytes after each 2000 are 0).  $inks: the firmware colours of the
## pens of the mode, 16, 4 or 2 (an unused pen gets pen 0's colour).
##
## The scr file holds $screen; the inks file, the mode and the inks for the
## loading screen stage (engine/loader-cpc/loadscreen.asm), as assembler:
##   defc LS_MODE = <mode>
##   defb <pen 0>, <pen 1>, ...
##
################################################################################

use strict;
use warnings;
use utf8;

# the PNG is read with GD here: RAGE::PNGFileUtils has no package of its
# own, and loading it from this package would take its subs away from
# datagen's (main)
use GD;
use RAGE::Datagen::CpcColours qw( fw_of_rgb png_pixel_rgb );

use Exporter 'import';
our @EXPORT_OK = qw( cpc_loading_screen write_cpc_loading_screen );

# each mode: its width in pixels, and the bit of a byte each bit of a pen
# goes to for the byte's leftmost pixel (the next pixel's one bit lower):
# mode 0, 2 pixels a byte, pen bits 0-3 at bits 7, 3, 5, 1; mode 1, 4
# pixels, pen bits 0-1 at bits 7, 3; mode 2, 8 pixels, pen bit 0 at bit 7
my %mode_geometry = (
    0 => { width => 160, bits => [ 7, 3, 5, 1 ] },
    1 => { width => 320, bits => [ 7, 3 ] },
    2 => { width => 640, bits => [ 7 ] },
);

sub cpc_loading_screen {
    my ( $file, $mode ) = @_;
    $mode //= 1;
    my $geom = $mode_geometry{ $mode } or
        die "** Error: $file: a CPC loading screen is in mode 0, 1 or 2, not $mode\n";
    my $width = $geom->{'width'};
    my @bits = @{ $geom->{'bits'} };
    my $pens = 1 << scalar( @bits );
    my $ppb = 8 / scalar( @bits );
    my $png = GD::Image->newFromPng( $file, 1 ) or
        die "** Error: could not load PNG file $file\n";
    ( $png->width == $width and $png->height == 200 ) or
        die sprintf( "** Error: %s: a CPC loading screen must be %dx200 pixels (mode %d), not %dx%d\n",
            $file, $width, $mode, $png->width, $png->height );

    # the firmware colour of each pixel, and how many pixels have each
    my ( @fw, %count );
    foreach my $y ( 0 .. 199 ) {
        foreach my $x ( 0 .. $width - 1 ) {
            my $c = fw_of_rgb( png_pixel_rgb( $png, $x, $y ) );
            $fw[ $y ][ $x ] = $c;
            $count{ $c }++;
        }
    }
    my @colours = sort { $count{ $b } <=> $count{ $a } or $a <=> $b } keys %count;
    ( scalar( @colours ) <= $pens ) or
        die sprintf( "** Error: %s: a CPC loading screen has at most %d colours (mode %d), this one has %d (firmware colours %s)\n",
            $file, $pens, $mode, scalar( @colours ), join( ', ', sort { $a <=> $b } @colours ) );
    my %pen = map { $colours[ $_ ] => $_ } 0 .. $#colours;

    # $ppb pixels a byte, the leftmost in the bits of @bits
    my @screen = ( 0 ) x 16384;
    foreach my $y ( 0 .. 199 ) {
        my $addr = ( $y % 8 ) * 0x800 + int( $y / 8 ) * 80;
        foreach my $xb ( 0 .. 79 ) {
            my $byte = 0;
            foreach my $p ( 0 .. $ppb - 1 ) {
                my $pen = $pen{ $fw[ $y ][ $xb * $ppb + $p ] };
                foreach my $q ( 0 .. $#bits ) {
                    $byte |= 1 << ( $bits[ $q ] - $p ) if ( $pen >> $q ) & 1;
                }
            }
            $screen[ $addr + $xb ] = $byte;
        }
    }
    return ( \@screen, [ map { $colours[ $_ ] // $colours[0] } 0 .. $pens - 1 ] );
}

sub write_cpc_loading_screen {
    my ( $file, $scr_file, $inks_file, $mode ) = @_;
    $mode //= 1;
    my ( $screen, $inks ) = cpc_loading_screen( $file, $mode );
    open( my $out, '>:raw', $scr_file ) or die "** Error: could not open $scr_file for writing\n";
    print $out pack( 'C*', @$screen );
    close $out;
    open( $out, '>', $inks_file ) or die "** Error: could not open $inks_file for writing\n";
    print $out "\tdefc\tLS_MODE = $mode\n";
    print $out "\tdefb\t" . join( ', ', @$inks ) . "\n";
    close $out;
}

1;

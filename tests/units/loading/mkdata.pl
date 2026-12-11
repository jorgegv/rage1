#!/usr/bin/env perl
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################
# mkdata.pl - writes the input files of the tier U program "loading"
# (doc/testing/TEST-PLAN.md 6.16). Run from anywhere; the output is checked in.
#
#   game_data/loading/loading.scr   the loading screen (variant scr: SCR=)
#   game_data/loading/loading.png   the same screen as a PNG (variant png: PNG=)
#   ref/U-loading-03.1.scr, ref/U-loading-03.2.scr
#                                   references of the two captures of
#                                   U-loading-03.scr: loading.scr itself
#   variants/bindata/game_data/bin/bindata.dat
#                                   256 bytes, byte i = ((i >> 2) * 13 + 7) & 0xFF
#                                   (the formula game_src/loading_tests.c checks)
#
# The screen is drawn so that the PNG converts to exactly loading.scr: every
# cell has PAPER black, no FLASH, an INK that is not black, and pixels that
# are neither all clear nor all set, so each cell of the PNG has black and
# one other colour, and png2scr.pl (lib/RAGE/PNGFileUtils.pm) takes black as
# PAPER and the other colour as INK, BRIGHT for the 0xFF palette (with two
# non-black colours, the more frequent one, or the lower colour value on a
# tie, would be INK, so the SCR would not always convert back exactly).

use strict;
use warnings;

use FindBin;
use GD;

my $dir = $FindBin::Bin;

# screen: pixel byte of screen line y (0..191), column c (0..31); attribute of
# cell row r (0..23), column c
sub pixel_byte { my ( $y, $c ) = @_; return 0x81 | ( ( $y ^ ( $c * 8 ) ^ ( $y >> 3 ) * 6 ) & 0x7E ); }
sub attr_byte { my ( $r, $c ) = @_; return ( 1 + ( $r + $c ) % 7 ) | ( $c >= 16 ? 0x40 : 0 ); }

# SCR layout: thirds of 64 lines, line y at 32 * ( (y & 0xC0) | ((y & 7) << 3) | ((y >> 3) & 7) )
my @scr = (0) x 6912;
foreach my $y ( 0 .. 191 ) {
    my $line = ( $y & 0xC0 ) | ( ( $y & 7 ) << 3 ) | ( ( $y >> 3 ) & 7 );
    $scr[ $line * 32 + $_ ] = pixel_byte( $y, $_ ) for ( 0 .. 31 );
}
foreach my $r ( 0 .. 23 ) {
    $scr[ 6144 + $r * 32 + $_ ] = attr_byte( $r, $_ ) for ( 0 .. 31 );
}

sub write_file {
    my ( $name, $bytes ) = @_;
    my $path = "$dir/$name";
    open( my $fh, '>:raw', $path ) or die "$path: $!\n";
    print $fh pack( 'C*', @$bytes );
    close( $fh ) or die "$path: $!\n";
}

mkdir "$dir/game_data";
mkdir "$dir/game_data/loading";
mkdir "$dir/ref";
write_file( 'game_data/loading/loading.scr', \@scr );
write_file( "ref/U-loading-03.$_.scr", \@scr ) for ( 1, 2 );

# PNG: ZX palette (0xC0 normal, 0xFF bright), INK where the bit is set
my $img = GD::Image->new( 256, 192, 1 );
foreach my $y ( 0 .. 191 ) {
    foreach my $c ( 0 .. 31 ) {
        my $attr = attr_byte( $y >> 3, $c );
        my $v = ( $attr & 0x40 ) ? 0xFF : 0xC0;
        my $ink = $img->colorAllocate( ( $attr & 2 ) ? $v : 0, ( $attr & 4 ) ? $v : 0, ( $attr & 1 ) ? $v : 0 );
        my $paper = $img->colorAllocate( 0, 0, 0 );
        my $b = pixel_byte( $y, $c );
        foreach my $bit ( 0 .. 7 ) {
            $img->setPixel( $c * 8 + $bit, $y, ( $b & ( 0x80 >> $bit ) ) ? $ink : $paper );
        }
    }
}
my $png = "$dir/game_data/loading/loading.png";
open( my $fh, '>:raw', $png ) or die "$png: $!\n";
print $fh $img->png;
close( $fh ) or die "$png: $!\n";

# BINARY_DATA source file
mkdir "$dir/variants";
mkdir "$dir/variants/bindata";
mkdir "$dir/variants/bindata/game_data";
mkdir "$dir/variants/bindata/game_data/bin";
write_file( 'variants/bindata/game_data/bin/bindata.dat', [ map { ( ( $_ >> 2 ) * 13 + 7 ) & 0xFF } ( 0 .. 255 ) ] );

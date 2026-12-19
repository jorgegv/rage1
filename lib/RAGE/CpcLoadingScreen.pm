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
##   my ( $screen, $inks ) = cpc_loading_screen( $png_file );
##   write_cpc_loading_screen( $png_file, $scr_file, $inks_file );
##
## The PNG is a mode 1 screen: 320x200 pixels, at most 4 colours, each read
## as the nearest CPC firmware colour (levels 0x00, 0x80, 0xFF).  Pens are
## given by use: pen 0 is the colour most pixels have (the border too), then
## the others; a tie goes to the lower firmware colour.
##
## $screen: the 16384 bytes of the screen at 0xC000, as the firmware lays it
## out after MODE 1 (line y at 0xC000 + (y % 8) * 0x800 + (y / 8) * 80; the
## 48 bytes after each 2000 are 0).  $inks: the firmware colours of pens
## 0-3 (an unused pen gets pen 0's colour).
##
## The scr file holds $screen; the inks file, the inks as an assembler
## line for the loading screen stage (engine/loader-cpc/loadscreen.asm):
##   defb <pen 0>, <pen 1>, <pen 2>, <pen 3>
##
################################################################################

use strict;
use warnings;
use utf8;

# the PNG is read with GD here: RAGE::PNGFileUtils has no package of its
# own, and loading it from this package would take its subs away from
# datagen's (main)
use GD;
use RAGE::Datagen::CpcColours qw( fw_of_rgb );

use Exporter 'import';
our @EXPORT_OK = qw( cpc_loading_screen write_cpc_loading_screen );

sub cpc_loading_screen {
    my $file = shift;
    my $png = GD::Image->newFromPng( $file, 1 ) or
        die "** Error: could not load PNG file $file\n";
    ( $png->width == 320 and $png->height == 200 ) or
        die sprintf( "** Error: %s: a CPC loading screen must be 320x200 pixels (mode 1), not %dx%d\n",
            $file, $png->width, $png->height );

    # the firmware colour of each pixel, and how many pixels have each
    my ( @fw, %count );
    foreach my $y ( 0 .. 199 ) {
        foreach my $x ( 0 .. 319 ) {
            my $c = fw_of_rgb( sprintf( '%02x%02x%02x', $png->rgb( $png->getPixel( $x, $y ) ) ) );
            $fw[ $y ][ $x ] = $c;
            $count{ $c }++;
        }
    }
    my @colours = sort { $count{ $b } <=> $count{ $a } or $a <=> $b } keys %count;
    ( scalar( @colours ) <= 4 ) or
        die sprintf( "** Error: %s: a CPC loading screen has at most 4 colours (mode 1), this one has %d (firmware colours %s)\n",
            $file, scalar( @colours ), join( ', ', sort { $a <=> $b } @colours ) );
    my %pen = map { $colours[ $_ ] => $_ } 0 .. $#colours;

    # mode 1: 4 pixels a byte, the leftmost in bits 7 (pen bit 0) and 3 (pen
    # bit 1)
    my @screen = ( 0 ) x 16384;
    foreach my $y ( 0 .. 199 ) {
        my $addr = ( $y % 8 ) * 0x800 + int( $y / 8 ) * 80;
        foreach my $xb ( 0 .. 79 ) {
            my $byte = 0;
            foreach my $p ( 0 .. 3 ) {
                my $pen = $pen{ $fw[ $y ][ $xb * 4 + $p ] };
                $byte |= 0x80 >> $p if $pen & 1;
                $byte |= 0x08 >> $p if $pen & 2;
            }
            $screen[ $addr + $xb ] = $byte;
        }
    }
    return ( \@screen, [ map { $colours[ $_ ] // $colours[0] } 0 .. 3 ] );
}

sub write_cpc_loading_screen {
    my ( $file, $scr_file, $inks_file ) = @_;
    my ( $screen, $inks ) = cpc_loading_screen( $file );
    open( my $out, '>:raw', $scr_file ) or die "** Error: could not open $scr_file for writing\n";
    print $out pack( 'C*', @$screen );
    close $out;
    open( $out, '>', $inks_file ) or die "** Error: could not open $inks_file for writing\n";
    print $out "\tdefb\t" . join( ', ', @$inks ) . "\n";
    close $out;
}

1;

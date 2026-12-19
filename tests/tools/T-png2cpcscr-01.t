#!/usr/bin/env perl
# T-png2cpcscr-01: tools/png2cpcscr.pl (lib/RAGE/CpcLoadingScreen.pm, what
# datagen does for LOADING_SCREEN PNG=... on a CPC platform, #381) writes a
# CPC mode 1 screen of 16384 bytes and the inks of its pens.
#
# The expected layout is the CPC screen after MODE 1, computed here from its
# address arithmetic: pixel (x, y) is in the byte at
#     (y % 8) * 0x800 + int(y / 8) * 80 + int(x / 4)
# its pen's bit 0 at bit 7 - x % 4 and its bit 1 at bit 3 - x % 4; the 48
# bytes after each 2000 are 0.
#
#   -render   an image of 4 CPC colours of unequal counts, with pixels at the
#             corners of the character rows and of the bytes: every pixel
#             rendered back from the screen through the inks file equals the
#             image's colour; the gaps are 0; pens by use (pen 0 the colour
#             most pixels have, the border)
#   -ties     colours of equal counts take pens in firmware colour order
#   -fewer    2 colours: pens 2 and 3 get pen 0's colour
#   -nearest  a colour off the CPC levels is read as the nearest CPC colour
#   -colours  5 colours fail, naming them
#   -size     an image not 320x200 fails, saying so

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp );

my $tmp = tempdir( CLEANUP => 1 );
my $n = 0;

# runs the tool on $img; returns ( result, screen bytes, inks )
sub convert {
    my $img = shift;
    $n++;
    open( my $fh, '>:raw', "$tmp/i$n.png" ) or die "i$n.png: $!\n";
    print $fh $img->png;
    close $fh;
    my $r = run_tool( cwd => $tmp, timeout => 60,
        cmd => [ $^X, "$ROOT/tools/png2cpcscr.pl", "i$n.png", "s$n.scr", "k$n.inc" ] );
    return ( $r ) if $r->{status} != 0;
    my @scr = unpack( 'C*', slurp( "$tmp/s$n.scr" ) );
    my ( $inks ) = slurp( "$tmp/k$n.inc" ) =~ /^\tdefb\t(\d+(?:, \d+){3})\n\z/ or die "bad inks file: " . slurp( "$tmp/k$n.inc" );
    return ( $r, \@scr, [ split( /, /, $inks ) ] );
}
sub new_image {
    my $img = GD::Image->new( 320, 200, 1 );
    $img->filledRectangle( 0, 0, 319, 199, $img->colorAllocate( 0, 0, 0 ) );
    return $img;
}
sub pen_at {
    my ( $scr, $x, $y ) = @_;
    my $b = $scr->[ ( $y % 8 ) * 0x800 + int( $y / 8 ) * 80 + int( $x / 4 ) ];
    my $p = $x % 4;
    return ( ( $b >> ( 7 - $p ) ) & 1 ) | ( ( ( $b >> ( 3 - $p ) ) & 1 ) << 1 );
}
# firmware colour of a CPC rgb: 9 G + 3 R + B, each level 0, 1 (0x80), 2 (0xFF)
sub fw { my ( $r, $g, $b ) = map { $_ == 0 ? 0 : $_ == 0xFF ? 2 : 1 } @_; return 9 * $g + 3 * $r + $b }

{
    my $name = 'T-png2cpcscr-01-render';
    my $img = new_image();
    my $cyan   = $img->colorAllocate( 0, 255, 255 );    # fw 20
    my $red    = $img->colorAllocate( 255, 0, 0 );      # fw 6
    my $yellow = $img->colorAllocate( 128, 128, 0 );    # fw 12 (levels 1, 1, 0)
    $img->filledRectangle( 0, 0, 99, 99, $cyan );
    $img->filledRectangle( 200, 100, 239, 139, $red );
    $img->setPixel( $_->[0], $_->[1], $yellow ) for ( [ 0, 199 ], [ 319, 0 ], [ 3, 7 ], [ 4, 8 ], [ 319, 199 ], [ 158, 63 ], [ 161, 64 ] );
    my ( $r, $scr, $inks ) = convert( $img );
    is( $r->{status}, 0, "$name: exits 0" ) or diag( $r->{err} );
    is( scalar( @$scr ), 16384, "$name: 16384 bytes" );
    is_deeply( $inks, [ 0, 20, 6, 12 ], "$name: the inks by use: black, cyan, red, the yellow pixels" );
    my $bad = 0;
    foreach my $y ( 0 .. 199 ) {
        foreach my $x ( 0 .. 319 ) {
            my $want = fw( $img->rgb( $img->getPixel( $x, $y ) ) );
            my $got = $inks->[ pen_at( $scr, $x, $y ) ];
            $bad++ if $got != $want;
            diag( "($x, $y): ink $got, the image $want" ) if $got != $want and $bad < 5;
        }
    }
    is( $bad, 0, "$name: every pixel rendered back is the image's colour" );
    is( scalar( grep { $_ } map { @$scr[ $_ * 0x800 + 2000 .. $_ * 0x800 + 2047 ] } 0 .. 7 ), 0, "$name: the gaps are 0" );
}

{
    my $name = 'T-png2cpcscr-01-ties';
    my $img = new_image();
    $img->filledRectangle( 0, 0, 9, 9, $img->colorAllocate( 0, 0, 255 ) );      # fw 2
    $img->filledRectangle( 20, 0, 29, 9, $img->colorAllocate( 0, 255, 0 ) );    # fw 18
    $img->filledRectangle( 40, 0, 49, 9, $img->colorAllocate( 255, 0, 0 ) );    # fw 6
    my ( $r, $scr, $inks ) = convert( $img );
    is_deeply( $inks, [ 0, 2, 6, 18 ], "$name: equal counts in firmware colour order" );
}

{
    my $name = 'T-png2cpcscr-01-fewer';
    my $img = new_image();
    $img->filledRectangle( 0, 0, 9, 9, $img->colorAllocate( 255, 255, 255 ) );
    my ( $r, $scr, $inks ) = convert( $img );
    is_deeply( $inks, [ 0, 26, 0, 0 ], "$name: pens 2 and 3 get pen 0's colour" );
}

{
    my $name = 'T-png2cpcscr-01-nearest';
    my $img = new_image();
    $img->filledRectangle( 0, 0, 9, 9, $img->colorAllocate( 0xF0, 0x70, 0x10 ) );    # R 2, G 1, B 0: fw 15
    my ( $r, $scr, $inks ) = convert( $img );
    is_deeply( $inks, [ 0, 15, 0, 0 ], "$name: read as the nearest CPC colour" );
}

{
    my $name = 'T-png2cpcscr-01-colours';
    my $img = new_image();
    my $i = 0;
    $img->filledRectangle( 10 * $i++, 0, 10 * $i - 1, 9, $img->colorAllocate( @$_ ) ) for ( [ 0, 0, 255 ], [ 0, 255, 0 ], [ 255, 0, 0 ], [ 255, 255, 255 ] );
    my ( $r ) = convert( $img );
    isnt( $r->{status}, 0, "$name: 5 colours fail" );
    like( $r->{err}, qr{a CPC loading screen has at most 4 colours \(mode 1\), this one has 5 \(firmware colours 0, 2, 6, 18, 26\)}, "$name: the message names them" ) or diag( $r->{err} );
}

{
    my $name = 'T-png2cpcscr-01-size';
    my $img = GD::Image->new( 256, 192, 1 );
    my ( $r ) = convert( $img );
    isnt( $r->{status}, 0, "$name: 256x192 fails" );
    like( $r->{err}, qr{a CPC loading screen must be 320x200 pixels \(mode 1\), not 256x192}, "$name: the message says why" ) or diag( $r->{err} );
}

done_testing();

#!/usr/bin/env perl
# T-png2cpcscr-01: tools/png2cpcscr.pl (lib/RAGE/CpcLoadingScreen.pm, what
# datagen does for LOADING_SCREEN PNG=... on a CPC platform, #381) writes a
# CPC mode 1 screen of 16384 bytes and the inks of its pens; with a mode
# argument (LOADING_SCREEN CPC_MODE=..., #442), a mode 0 or mode 2 screen.
#
# The expected layout is the CPC screen after MODE 1, computed here from its
# address arithmetic: pixel (x, y) is in the byte at
#     (y % 8) * 0x800 + int(y / 8) * 80 + int(x / 4)
# its pen's bit 0 at bit 7 - x % 4 and its bit 1 at bit 3 - x % 4; the 48
# bytes after each 2000 are 0.  Mode 0: int(x / 2), pen bits 0-3 at bits
# 7, 3, 5 and 1, less x % 2; mode 2: int(x / 8), pen bit 0 at bit 7 - x % 8.
# The inks file starts with "defc LS_MODE = <mode>".
#
#   -render   an image of 4 CPC colours of unequal counts, with pixels at the
#             corners of the character rows and of the bytes: every pixel
#             rendered back from the screen through the inks file equals the
#             image's colour; the gaps are 0; pens by use (pen 0 the colour
#             most pixels have, the border)
#   -ties     colours of equal counts take pens in firmware colour order
#   -fewer    2 colours: pens 2 and 3 get pen 0's colour
#   -nearest  a colour off the CPC levels is read as the nearest CPC colour
#   -transparent transparent pixels (#548) are read as black, whatever colour
#             they have under the transparency: RGBA, palette, and RGB with a
#             transparent colour
#   -colours  5 colours fail, naming them
#   -size     an image not 320x200 fails, saying so
#   -mode0    mode 0: a 160x200 image of 16 colours renders back pixel for
#             pixel through 16 inks; 17 colours, or 320x200, fail
#   -mode2    mode 2: a 640x200 image of 2 colours renders back pixel for
#             pixel through 2 inks; 3 colours, or 320x200, fail
#   -badmode  mode 3 fails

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

# runs the tool on $img, in $mode when given (no mode argument when not);
# returns ( result, screen bytes, inks )
sub convert {
    my ( $img, $mode ) = @_;
    $n++;
    open( my $fh, '>:raw', "$tmp/i$n.png" ) or die "i$n.png: $!\n";
    print $fh $img->png;
    close $fh;
    my $r = run_tool( cwd => $tmp, timeout => 60,
        cmd => [ $^X, "$ROOT/tools/png2cpcscr.pl", "i$n.png", "s$n.scr", "k$n.inc", ( defined( $mode ) ? $mode : () ) ] );
    return ( $r ) if $r->{status} != 0;
    my @scr = unpack( 'C*', slurp( "$tmp/s$n.scr" ) );
    my $pens = { 0 => 16, 1 => 4, 2 => 2 }->{ $mode // 1 };
    my $m = $mode // 1;
    my ( $inks ) = slurp( "$tmp/k$n.inc" ) =~ /^\tdefc\tLS_MODE = $m\n\tdefb\t(\d+(?:, \d+){@{[ $pens - 1 ]}})\n\z/ or die "bad inks file: " . slurp( "$tmp/k$n.inc" );
    return ( $r, \@scr, [ split( /, /, $inks ) ] );
}
sub new_image {
    my $w = shift // 320;
    my $img = GD::Image->new( $w, 200, 1 );
    $img->filledRectangle( 0, 0, $w - 1, 199, $img->colorAllocate( 0, 0, 0 ) );
    return $img;
}
sub pen_at {
    my ( $scr, $x, $y, $mode ) = @_;
    $mode //= 1;
    my $row = ( $y % 8 ) * 0x800 + int( $y / 8 ) * 80;
    if ( $mode == 0 ) {
        my ( $b, $p ) = ( $scr->[ $row + int( $x / 2 ) ], $x % 2 );
        return ( ( $b >> ( 7 - $p ) ) & 1 ) | ( ( ( $b >> ( 3 - $p ) ) & 1 ) << 1 )
            | ( ( ( $b >> ( 5 - $p ) ) & 1 ) << 2 ) | ( ( ( $b >> ( 1 - $p ) ) & 1 ) << 3 );
    }
    if ( $mode == 2 ) {
        return ( $scr->[ $row + int( $x / 8 ) ] >> ( 7 - $x % 8 ) ) & 1;
    }
    my $b = $scr->[ $row + int( $x / 4 ) ];
    my $p = $x % 4;
    return ( ( $b >> ( 7 - $p ) ) & 1 ) | ( ( ( $b >> ( 3 - $p ) ) & 1 ) << 1 );
}
# every pixel of $img rendered back from the screen through the inks is the
# image's colour, and the gaps are 0
sub renders_back {
    my ( $name, $img, $scr, $inks, $mode ) = @_;
    my $bad = 0;
    foreach my $y ( 0 .. 199 ) {
        foreach my $x ( 0 .. $img->width - 1 ) {
            my $want = fw( $img->rgb( $img->getPixel( $x, $y ) ) );
            my $got = $inks->[ pen_at( $scr, $x, $y, $mode ) ];
            $bad++ if $got != $want;
            diag( "($x, $y): ink $got, the image $want" ) if $got != $want and $bad < 5;
        }
    }
    is( $bad, 0, "$name: every pixel rendered back is the image's colour" );
    is( scalar( grep { $_ } map { @$scr[ $_ * 0x800 + 2000 .. $_ * 0x800 + 2047 ] } 0 .. 7 ), 0, "$name: the gaps are 0" );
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
    renders_back( $name, $img, $scr, $inks );
    my ( $r1, $scr1, $inks1 ) = convert( $img, 1 );
    ok( $r1->{status} == 0 && "@$scr1" eq "@$scr" && "@$inks1" eq "@$inks", "$name: mode 1 given: the same screen and inks" );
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
    my $name = 'T-png2cpcscr-01-transparent';
    # $black->( $img ): the colour of the background, the most used one
    my $draw = sub {
        my ( $truecolor, $black ) = @_;
        my $img = GD::Image->new( 320, 200, $truecolor );
        $img->alphaBlending( 0 );
        $img->filledRectangle( 0, 0, 319, 199, $black->( $img ) );
        $img->filledRectangle( 0, 0, 9, 9, $img->colorAllocate( 0, 0, 0 ) );
        $img->filledRectangle( 20, 0, 29, 9, $img->colorAllocate( 0, 255, 255 ) );
        return $img;
    };
    my ( undef, $scr, $inks ) = convert( $draw->( 1, sub { $_[0]->colorAllocate( 0, 0, 0 ) } ) );
    is_deeply( $inks, [ 0, 20, 0, 0 ], "$name: solid black: black, cyan" );
    my $transparent = sub { my $c = $_[0]->colorAllocate( 255, 128, 0 ); $_[0]->transparent( $c ); return $c };
    my %image = (
        'RGBA' => $draw->( 1, sub { $_[0]->saveAlpha( 1 ); $_[0]->colorAllocateAlpha( 255, 128, 0, 127 ) } ),
        'palette' => $draw->( 0, $transparent ),
        'RGB with a transparent colour' => $draw->( 1, $transparent ) );
    foreach my $kind ( sort keys %image ) {
        my ( $r, $scr1, $inks1 ) = convert( $image{ $kind } );
        is( $r->{status}, 0, "$name: $kind: exits 0" ) or diag( $r->{err} );
        is_deeply( $inks1, $inks, "$name: $kind: the inks of the solid black image" );
        ok( "@{ $scr1 || [] }" eq "@$scr", "$name: $kind: its screen" );
    }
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

{
    my $name = 'T-png2cpcscr-01-mode0';
    # 16 CPC colours: black the most, then 15 bars of decreasing width, and
    # single pixels at the byte and character row corners
    my $img = new_image( 160 );
    my @rgb = map { my $f = $_; [ map { ( 0, 0x80, 0xFF )[ $_ ] } ( int( $f / 3 ) % 3, int( $f / 9 ), $f % 3 ) ] } ( 1, 2, 3, 4, 5, 6, 8, 10, 13, 16, 18, 20, 24, 25, 26 );
    my @c = map { $img->colorAllocate( @$_ ) } @rgb;
    $img->filledRectangle( 0, 10 * $_, 99 - 5 * $_, 10 * $_ + 8, $c[ $_ ] ) for 0 .. 14;
    $img->setPixel( $_->[0], $_->[1], $c[14] ) for ( [ 0, 199 ], [ 159, 0 ], [ 1, 7 ], [ 2, 8 ], [ 159, 199 ], [ 158, 199 ], [ 81, 160 ] );
    my ( $r, $scr, $inks ) = convert( $img, 0 );
    is( $r->{status}, 0, "$name: exits 0" ) or diag( $r->{err} );
    is( scalar( @$scr ), 16384, "$name: 16384 bytes" );
    is( scalar( @$inks ), 16, "$name: 16 inks" );
    is( $inks->[0], 0, "$name: pen 0 black, the colour most pixels have" );
    renders_back( $name, $img, $scr, $inks, 0 );

    $img->setPixel( 150, 150, $img->colorAllocate( 0xFF, 0x00, 0x80 ) );    # fw 7 is not in @rgb: 17 colours
    ( $r ) = convert( $img, 0 );
    isnt( $r->{status}, 0, "$name: 17 colours fail" );
    like( $r->{err}, qr{a CPC loading screen has at most 16 colours \(mode 0\), this one has 17 }, "$name: 17 colours: the message says why" ) or diag( $r->{err} );
    ( $r ) = convert( new_image( 320 ), 0 );
    isnt( $r->{status}, 0, "$name: 320x200 fails" );
    like( $r->{err}, qr{a CPC loading screen must be 160x200 pixels \(mode 0\), not 320x200}, "$name: 320x200: the message says why" ) or diag( $r->{err} );
}

{
    my $name = 'T-png2cpcscr-01-mode2';
    my $img = new_image( 640 );
    my $white = $img->colorAllocate( 255, 255, 255 );
    $img->filledRectangle( 0, 0, 99, 99, $white );
    $img->setPixel( $_->[0], $_->[1], $white ) for ( [ 639, 0 ], [ 0, 199 ], [ 639, 199 ], [ 7, 7 ], [ 8, 8 ], [ 321, 101 ] );
    $img->setPixel( 200 + 2 * $_, 150, $white ) for 0 .. 40;
    my ( $r, $scr, $inks ) = convert( $img, 2 );
    is( $r->{status}, 0, "$name: exits 0" ) or diag( $r->{err} );
    is( scalar( @$scr ), 16384, "$name: 16384 bytes" );
    is_deeply( $inks, [ 0, 26 ], "$name: 2 inks by use: black, white" );
    renders_back( $name, $img, $scr, $inks, 2 );

    $img->setPixel( 300, 150, $img->colorAllocate( 255, 0, 0 ) );
    ( $r ) = convert( $img, 2 );
    isnt( $r->{status}, 0, "$name: 3 colours fail" );
    like( $r->{err}, qr{a CPC loading screen has at most 2 colours \(mode 2\), this one has 3 \(firmware colours 0, 6, 26\)}, "$name: 3 colours: the message names them" ) or diag( $r->{err} );
    ( $r ) = convert( new_image( 320 ), 2 );
    isnt( $r->{status}, 0, "$name: 320x200 fails" );
    like( $r->{err}, qr{a CPC loading screen must be 640x200 pixels \(mode 2\), not 320x200}, "$name: 320x200: the message says why" ) or diag( $r->{err} );
}

{
    my $name = 'T-png2cpcscr-01-badmode';
    my ( $r ) = convert( new_image(), 3 );
    isnt( $r->{status}, 0, "$name: mode 3 fails" );
    like( $r->{err}, qr{a CPC loading screen is in mode 0, 1 or 2, not 3}, "$name: the message says why" ) or diag( $r->{err} );
}

done_testing();

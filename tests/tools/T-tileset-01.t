#!/usr/bin/env perl
# T-tileset-01: tools/tileset-mirror.sh and tools/tileset-rotate.sh on a PNG
# (doc/testing/TEST-PLAN.md §5.4)
#
# Each script runs with its two options on the same 16x8 picture, saved in
# each way a PNG can be transparent (#548) and in solid RGB.  Each pixel of
# the output must be the one of the picture that the mirror or the rotation
# puts there: its colour and its alpha, or transparent.  For a rotation, either
# quarter turn is accepted: which way -r and -l turn is not checked here.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool );

my $tmp = tempdir( CLEANUP => 1 );
my ( $W, $H ) = ( 16, 8 );

# the picture: transparent (red under it) at the left, then a red pixel, a
# partly transparent orange one, and black with a cyan row
sub colour_at {
    my ( $x, $y ) = @_;
    return $x < 5 ? 'T' : $x == 5 ? 'R' : $x == 6 ? 'P' : $y == 2 ? 'C' : 'K';
}
my %rgb = ( T => [ 255, 0, 0 ], R => [ 255, 0, 0 ], P => [ 255, 128, 0 ], C => [ 0, 255, 255 ], K => [ 0, 0, 0 ] );

# $alpha: the alpha of T and P is saved; $transparent: T is the image's
# transparent colour
sub picture {
    my ( $truecolor, $alpha, $transparent ) = @_;
    my $img = GD::Image->new( $W, $H, $truecolor );
    $img->alphaBlending( 0 );
    my %alpha = $alpha ? ( T => 127, P => 64 ) : ();
    my %index = map { $_ => $img->colorAllocateAlpha( @{ $rgb{ $_ } }, $alpha{ $_ } // 0 ) } sort keys %rgb;
    foreach my $y ( 0 .. $H - 1 ) { $img->setPixel( $_, $y, $index{ colour_at( $_, $y ) } ) for 0 .. $W - 1 }
    $img->saveAlpha( 1 ) if $alpha;
    $img->transparent( $index{'T'} ) if $transparent;
    return $img;
}
my %image = (
    'rgb'             => picture( 1, 0, 0 ),
    'rgba'            => picture( 1, 1, 0 ),
    'rgb-transparent' => picture( 1, 0, 1 ),
    'pal-alpha'       => picture( 0, 1, 0 ),
    'pal-transparent' => picture( 0, 0, 1 ),
);

# rows of 'transparent' or 'rrggbb/alpha'
sub pixels {
    my ( $file ) = @_;
    my $img = GD::Image->newFromPng( $file, 1 ) or return [];
    return [ map { my $y = $_; [ map {
        my $i = $img->getPixel( $_, $y );
        ( $i == $img->transparent or $img->alpha( $i ) == 127 ) ? 'transparent' : sprintf( '%02x%02x%02x/%d', $img->rgb( $i ), $img->alpha( $i ) );
    } 0 .. $img->width - 1 ] } 0 .. $img->height - 1 ];
}

# the pixel of the picture $p that goes to ( x, y ) of the output
my $right = sub { my ( $p, $x, $y ) = @_; $p->[ $H - 1 - $x ][ $y ] };
my $left  = sub { my ( $p, $x, $y ) = @_; $p->[ $x ][ $W - 1 - $y ] };
# script, option, suffix and size of the output, and where its pixels come from
my @ops = (
    [ 'mirror', '-h', 'mh', $W, $H, sub { my ( $p, $x, $y ) = @_; $p->[ $y ][ $W - 1 - $x ] } ],
    [ 'mirror', '-v', 'mv', $W, $H, sub { my ( $p, $x, $y ) = @_; $p->[ $H - 1 - $y ][ $x ] } ],
    [ 'rotate', '-r', 'rr', $H, $W, $right, $left ],
    [ 'rotate', '-l', 'rl', $H, $W, $right, $left ],
);

foreach my $kind ( sort keys %image ) {
    open( my $fh, '>:raw', "$tmp/$kind.png" ) or die "$kind.png: $!\n";
    print $fh $image{ $kind }->png;
    close( $fh );
    my $in = pixels( "$tmp/$kind.png" );
    is( $in->[0][0], $kind eq 'rgb' ? 'ff0000/0' : 'transparent', "$kind: the first pixel of the picture" );
    foreach my $op ( @ops ) {
        my ( $script, $option, $suffix, $w, $h, @from ) = @$op;
        my $r = run_tool( cwd => $tmp, timeout => 30, cmd => [ "$ROOT/tools/tileset-$script.sh", $option, "$kind.png" ] );
        is( "$r->{status} $r->{err}", '0 ', "$kind: tileset-$script.sh $option exits 0" );
        my @want = map { my $from = $_; [ map { my $y = $_; [ map { $from->( $in, $_, $y ) } 0 .. $w - 1 ] } 0 .. $h - 1 ] } @from;
        my $got = pixels( "$tmp/${kind}_$suffix.png" );
        my ( $same ) = grep { eq_array( $got, $_ ) } @want;
        is_deeply( $got, $same // $want[0], "$kind: tileset-$script.sh $option: each pixel, colour and transparency" );
    }
}

done_testing();

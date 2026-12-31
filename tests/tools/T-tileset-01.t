#!/usr/bin/env perl
# T-tileset-01: tools/tileset-mirror.sh and tools/tileset-rotate.sh on a PNG
# and its .tiledef
# (doc/testing/TEST-PLAN.md §5.4)
#
# Each script runs with its two options on the same 16x8 picture, saved in
# each way a PNG can be transparent (#548) and in solid RGB.  Each pixel of
# the output must be the one of the picture that the mirror or the rotation
# puts there: its colour and its alpha, or transparent.
#
# Then on a tileset of 5x3 cells with a .tiledef (#549): the pixels of each
# tile, where the .tiledef written by the script says, are those of the tile,
# mirrored or turned the way the option says.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp );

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

# rows of pixels, mirrored or turned: -r clockwise, -l counter-clockwise
my %turned = (
    'h' => sub { my ( $p ) = @_; [ map { [ reverse @$_ ] } @$p ] },
    'v' => sub { my ( $p ) = @_; [ reverse @$p ] },
    'r' => sub { my ( $p ) = @_; [ map { my $x = $_; [ map { $_->[ $x ] } reverse @$p ] } 0 .. $#{ $p->[0] } ] },
    'l' => sub { my ( $p ) = @_; [ map { my $x = $_; [ map { $_->[ $x ] } @$p ] } reverse 0 .. $#{ $p->[0] } ] },
);
# script, option, suffix of the output files, suffix of the names in the .tiledef
my @ops = ( [ 'mirror', 'h', 'mh', '_h_mirror' ], [ 'mirror', 'v', 'mv', '_v_mirror' ], [ 'rotate', 'r', 'rr', '_r_rot' ], [ 'rotate', 'l', 'rl', '_l_rot' ] );

sub write_png {
    my ( $name, $img ) = @_;
    open( my $fh, '>:raw', "$tmp/$name.png" ) or die "$name.png: $!\n";
    print $fh $img->png;
    close( $fh );
}
sub run_script {
    my ( $name, $script, $option ) = @_;
    my $r = run_tool( cwd => $tmp, timeout => 30, cmd => [ "$ROOT/tools/tileset-$script.sh", "-$option", "$name.png" ] );
    is( "$r->{status} $r->{err}", '0 ', "$name: tileset-$script.sh -$option exits 0" );
}

foreach my $kind ( sort keys %image ) {
    write_png( $kind, $image{ $kind } );
    my $in = pixels( "$tmp/$kind.png" );
    is( $in->[0][0], $kind eq 'rgb' ? 'ff0000/0' : 'transparent', "$kind: the first pixel of the picture" );
    foreach my $op ( @ops ) {
        my ( $script, $option, $suffix ) = @$op;
        run_script( $kind, $script, $option );
        is_deeply( pixels( "$tmp/${kind}_$suffix.png" ), $turned{ $option }->( $in ), "$kind: tileset-$script.sh -$option: each pixel, colour and transparency" );
    }
}

######## the .tiledef: each tile named in it is that tile of the picture, turned (#549)

# a tileset of 5x3 cells where every pixel has another colour; name => row, col, width, height
my %tile = ( 'corner' => [ 0, 0, 1, 1 ], 'wide' => [ 0, 2, 3, 1 ], 'tall' => [ 1, 0, 1, 2 ], 'big' => [ 1, 1, 3, 2 ] );
my $set = GD::Image->new( 40, 24, 1 );
foreach my $y ( 0 .. 23 ) { $set->setPixel( $_, $y, $set->colorAllocate( 5 * $_, 10 * $y, 128 ) ) for 0 .. 39 }
write_png( 'set', $set );
open( my $fh, '>', "$tmp/set.tiledef" ) or die "set.tiledef: $!\n";
print $fh "$_ @{ $tile{ $_ } } obstacle\n" for sort keys %tile;
close( $fh );

# the pixels of a tile, row, col, width and height in cells
sub tile_pixels {
    my ( $p, $r, $c, $w, $h ) = @_;
    return [ map { [ @{ $p->[ $_ ] // [] }[ 8 * $c .. 8 * ( $c + $w ) - 1 ] ] } 8 * $r .. 8 * ( $r + $h ) - 1 ];
}
my $in = pixels( "$tmp/set.png" );
foreach my $op ( @ops ) {
    my ( $script, $option, $suffix, $name_suffix ) = @$op;
    run_script( 'set', $script, $option );
    my $out = pixels( "$tmp/set_$suffix.png" );
    my %def = map { my ( $name, @f ) = split; ( $name => \@f ) } split( /\n/, slurp( "$tmp/set_$suffix.tiledef" ) );
    is( join( ' ', sort keys %def ), join( ' ', map { "$_$name_suffix" } sort keys %tile ), "set: tileset-$script.sh -$option: the names of the .tiledef" );
    foreach my $name ( sort keys %tile ) {
        is_deeply( tile_pixels( $out, @{ $def{ "$name$name_suffix" } }[ 0 .. 3 ] ), $turned{ $option }->( tile_pixels( $in, @{ $tile{ $name } } ) ),
            "set: tileset-$script.sh -$option: the pixels of $name where the .tiledef says" );
    }
}

done_testing();

#!/usr/bin/env perl
# T-png2scr-01: tools/png2scr.pl writes a 6912-byte SCREEN$ (doc/testing/TEST-PLAN.md
# §5.4; doc/DATAGEN.md LOADING_SCREEN).
#
# The expected layout is the Spectrum screen memory map, computed here from
# its address arithmetic and not from png2scr's line table: the byte of pixel
# line y (0-191), byte column xb (0-31) is at offset
#     (y & 0xC0) << 5 | (y & 0x07) << 8 | (y & 0x38) << 2 | xb
# (third, pixel line in the character row, character row in the third); the
# attribute of cell (row, col) is at 6144 + 32 * row + col: INK bits 0-2,
# PAPER bits 3-5, BRIGHT bit 6, FLASH bit 7 (colour index: blue 1, red 2,
# green 4; levels C0, FF when BRIGHT).
#
# Inputs, drawn with GD in exact ZX colours:
#  - a sparse image whose whole SCR is written out by hand: a few white
#    pixels at the corners of the thirds and character rows, and one bright
#    red cell;
#  - a dense image of 768 different cells: black PAPER with a coloured INK
#    (some BRIGHT), two non-black colours of unequal counts, all black, one
#    colour, and 8 cells with two non-black colours of equal counts (ties).
#    Its SCR is checked by rendering every pixel back (bit set = INK, clear =
#    PAPER) and comparing with the image read with GD; a cell with black is
#    expected with PAPER black (black is preferred as PAPER, PNGFileUtils).
#    It runs with PERL_HASH_SEED 0 and 1 (PERL_PERTURB_KEYS=2, so the
#    result does not depend on the environment): outside the tie cells the
#    outputs must be equal; tie cells render right: XFAIL D-40 (#181) (the
#    bitmap and the attribute break the tie separately; 8 of the 16 tie-cell
#    renders are wrong on Perl 5.44, a correct png2scr gives 0 for any seed).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

my $tmp = tempdir( CLEANUP => 1 );

sub png2scr {
    my ( $env, @args ) = @_;
    return run_tool( cwd => $tmp, env => $env, timeout => 30, cmd => [ $^X, "$ROOT/tools/png2scr.pl", @args ] );
}
sub scr_offset { my ( $y, $xb ) = @_; return ( $y & 0xC0 ) << 5 | ( $y & 0x07 ) << 8 | ( $y & 0x38 ) << 2 | $xb }
sub rgb_of { my ( $idx, $bright ) = @_; my $l = $bright ? 'FF' : 'C0'; return join( '', map { $idx & $_ ? $l : '00' } 2, 4, 1 ) }    # R, G, B
sub new_image {
    my ( $w, $h ) = @_;
    my $img = GD::Image->new( $w, $h, 1 );
    $img->filledRectangle( 0, 0, $w - 1, $h - 1, $img->colorAllocate( 0, 0, 0 ) );
    return $img;
}
sub colour { my ( $img, $rgb ) = @_; return $img->colorResolve( map { hex } $rgb =~ /(..)(..)(..)/ ) }

######## sparse image: the whole SCR by hand

{
    my $img = new_image( 256, 192 );
    my $white = colour( $img, 'C0C0C0' );
    my @dots = ( [ 0, 0 ], [ 7, 1 ], [ 8, 8 ], [ 255, 63 ], [ 0, 64 ], [ 100, 130 ], [ 0, 191 ] );
    $img->setPixel( @$_, $white ) for @dots;
    $img->filledRectangle( 248, 184, 255, 191, colour( $img, 'FF0000' ) );	# cell 23,31
    write_file( "$tmp/sparse.png", $img->png );

    my $want = "\0" x 6912;
    # offsets of the dots by hand: third x 2048 + pixel line in the row x 256 + character row x 32 + byte column
    my %byte = (
        0                               => 0x80,    # x 0, y 0
        256                             => 0x01,    # x 7, y 1: line 1
        32 + 1                          => 0x80,    # x 8, y 8: row 1, byte 1
        7 * 256 + 7 * 32 + 31           => 0x01,    # x 255, y 63: last byte of the first third
        2048                            => 0x80,    # x 0, y 64: second third
        4096 + 2 * 256 + 12             => 0x08,    # x 100, y 130 (128 + 2): third 2, line 2, byte 12, pixel 4
        4096 + 7 * 256 + 7 * 32         => 0x80,    # x 0, y 191
    );
    substr( $want, $_, 1 ) = chr( $byte{ $_ } ) for keys %byte;
    substr( $want, 4096 + $_ * 256 + 7 * 32 + 31, 1 ) = chr( 0xFF ) for 0 .. 7;    # the red cell's 8 lines
    # attributes: white INK on black for the cells with a dot, bright red INK for cell 23,31
    substr( $want, 6144 + 32 * int( $_->[1] / 8 ) + int( $_->[0] / 8 ), 1 ) = chr( 7 ) for @dots;
    substr( $want, 6144 + 32 * 23 + 31, 1 ) = chr( 2 + 64 );

    my $res = png2scr( {}, 'sparse.png' );
    is( $res->{'status'}, 0, 'sparse: exit 0' ) or diag( $res->{'err'} );
    ok( -f "$tmp/sparse.png.scr", 'no output argument: writes <png>.scr' );
    my $got = -f "$tmp/sparse.png.scr" ? slurp( "$tmp/sparse.png.scr" ) : '';
    is( length( $got ), 6912, 'sparse: 6912 bytes' );
    my @diff = grep { substr( $got, $_, 1 ) ne substr( $want, $_, 1 ) } 0 .. 6911;
    is( scalar( @diff ), 0, 'sparse: every byte as computed by hand' )
        or diag( join( ' ', map { sprintf( '%d:%02X/%02X', $_, ord( substr( $got, $_, 1 ) // "\0" ), ord( substr( $want, $_, 1 ) ) ) } @diff[ 0 .. ( $#diff < 9 ? $#diff : 9 ) ] ) );
}

######## dense image

my %tie = map { $_ => 1 } ( '0,5', '3,30', '8,0', '11,17', '15,31', '16,8', '20,12', '23,23' );
my $img = new_image( 256, 192 );
foreach my $r ( 0 .. 23 ) {
    foreach my $c ( 0 .. 31 ) {
        my $n = 32 * $r + $c;
        my ( $x0, $y0 ) = ( 8 * $c, 8 * $r );
        my $bright = $n % 5 == 0 ? 1 : 0;
        my $ink = 1 + $n % 7;
        my ( $on, $off ) = ( rgb_of( $ink, $bright ), '000000' );
        if ( $tie{"$r,$c"} ) {
            ( $on, $off ) = ( rgb_of( $ink, 0 ), rgb_of( 1 + ( $n + 3 ) % 7, 0 ) );
        } elsif ( $n % 11 == 3 ) {
            $off = rgb_of( 1 + ( $n + 2 ) % 7, $bright );    # PAPER not black, same brightness
        }
        my @bits;
        foreach my $l ( 0 .. 7 ) {
            my $y = $y0 + $l;
            my $v = ( ( $y * 29 ) ^ ( $c * 53 ) ^ ( ( $y >> 3 ) * 7 ) ^ ( $y >> 6 ) * 0x5A ) & 0xFF;
            $v = 0x00 if $n == 37;                           # all black
            $v = 0xFF if $n == 38;                           # one colour
            $v = $l < 4 ? 0xFF : 0x00 if $tie{"$r,$c"};       # 32 / 32
            push @bits, $v;
        }
        # unequal counts in the two-colour cells: flip one bit if 32 / 32
        if ( !$tie{"$r,$c"} and $off ne '000000' ) {
            my $ones = 0;
            $ones += unpack( '%32b*', chr( $_ ) ) for @bits;
            $bits[0] ^= 0x01 if $ones == 32;
        }
        foreach my $l ( 0 .. 7 ) {
            foreach my $b ( 0 .. 7 ) {
                $img->setPixel( $x0 + $b, $y0 + $l, colour( $img, ( $bits[ $l ] >> ( 7 - $b ) ) & 1 ? $on : $off ) );
            }
        }
    }
}
write_file( "$tmp/dense.png", $img->png );

# the image as read back with GD
my $read = GD::Image->newFromPng( "$tmp/dense.png", 1 ) or die 'GD: dense.png';
my @px = map { my $y = $_; [ map { sprintf( '%02X%02X%02X', $read->rgb( $read->getPixel( $_, $y ) ) ) } 0 .. 255 ] } 0 .. 191;

# render( $scr ): cells (r,c) whose rendering differs from the image, and cells with black but PAPER not black
sub render_problems {
    my $scr = shift;
    my ( %wrong, %paper );
    foreach my $y ( 0 .. 191 ) {
        foreach my $x ( 0 .. 255 ) {
            my $cell = ( $y >> 3 ) . ',' . ( $x >> 3 );
            my $attr = ord( substr( $scr, 6144 + 32 * ( $y >> 3 ) + ( $x >> 3 ), 1 ) );
            my $bit = ( ord( substr( $scr, scr_offset( $y, $x >> 3 ), 1 ) ) >> ( 7 - ( $x & 7 ) ) ) & 1;
            my $shown = rgb_of( $bit ? $attr & 7 : ( $attr >> 3 ) & 7, $attr & 64 );
            $wrong{ $cell }++ if $shown ne $px[ $y ][ $x ] or $attr & 128;
            $paper{ $cell }++ if $px[ $y ][ $x ] eq '000000' and ( $attr >> 3 ) & 7;
        }
    }
    return ( [ sort keys %wrong ], [ sort keys %paper ] );
}

my ( %out, $tie_wrong );
foreach my $seed ( 0 .. 1 ) {
    unlink( "$tmp/dense.scr" );
    my $res = png2scr( { PERL_HASH_SEED => $seed, PERL_PERTURB_KEYS => 2 }, 'dense.png', 'dense.scr' );
    is( $res->{'status'}, 0, "dense, seed $seed: exit 0" ) or diag( $res->{'err'} );
    my $scr = -f "$tmp/dense.scr" ? slurp( "$tmp/dense.scr" ) : '';
    is( length( $scr ), 6912, "dense, seed $seed: 6912 bytes" );
    $scr .= "\0" x ( 6912 - length( $scr ) ) if length( $scr ) < 6912;
    my ( $wrong, $paper ) = render_problems( $scr );
    is( join( ' ', grep { !$tie{ $_ } } @$wrong ), '', "dense, seed $seed: every cell but the ties renders as the image" );
    is( join( ' ', @$paper ), '', "dense, seed $seed: cells with black have PAPER black" );
    $tie_wrong += grep { $tie{ $_ } } @$wrong;
    # the output with the tie cells blanked
    foreach my $cell ( keys %tie ) {
        my ( $r, $c ) = split( /,/, $cell );
        substr( $scr, scr_offset( 8 * $r + $_, $c ), 1 ) = "\0" for 0 .. 7;
        substr( $scr, 6144 + 32 * $r + $c, 1 ) = "\0";
    }
    $out{ $scr }++;
}
is( scalar( keys %out ), 1, 'dense: outside the tie cells, the same output for hash seeds 0 and 1' );
TODO: {
    local $TODO = 'D-40 (#181): equal-count colours: bitmap and attribute may disagree (PNGFileUtils.pm:161 sort)';
    is( $tie_wrong, 0, 'dense: the 8 tie cells render right for hash seeds 0 and 1' );
}

######## errors

{
    write_file( "$tmp/small.png", new_image( 256, 184 )->png );
    my $res = png2scr( {}, 'small.png', 'small.scr' );
    isnt( $res->{'status'}, 0, '256x184 image: non-zero exit' );
    like( $res->{'err'}, qr/must be exactly 256x192 pixels/, '256x184 image: message' );
    $res = png2scr( {}, 'nothere.png', 'nothere.scr' );
    isnt( $res->{'status'}, 0, 'missing PNG: non-zero exit' );
    like( $res->{'err'}, qr/nothere\.png/, 'missing PNG: names it' );
}

done_testing();

#!/usr/bin/env perl
# T-datagen-09: CUSTOM_CHARSET RANGE (doc/testing/TEST-PLAN.md §5.1)
#
# The font file is 768 bytes (chars 32..127, 8 bytes each, doc/DATAGEN.md);
# byte j of char c is ( c * 13 + j * 7 ) & 0xFF: 13 is odd, so no two of the
# 96 glyphs share a first byte and a glyph read from the wrong offset is
# caught (with ( c * 8 + j ) & 0xFF, chars c and c + 32 had the same glyph
# and a seek to MIN * 8, without the - 32, passed for 32-40, 48-57, 65-90;
# #286).  For each RANGE
# MM-NN (and none: 32-127) datagen must emit CUSTOM_CHARSET_MIN_CHAR MM and
# CUSTOM_CHARSET_MAX_CHAR NN (-defines), a custom_charset[] initialiser with
# exactly ( NN - MM + 1 ) * 8 values, the declared array size (-size), and
# those values must be the glyphs of chars MM..NN (-glyphs).
#
# Was XFAIL D-25 for a RANGE not starting at 32 (fixed by #240): datagen
# passed the file offset as read()'s buffer offset, so it emitted
# ( MM - 32 ) * 8 zero bytes followed by the glyphs of chars 32..NN-MM+32.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines write_file slurp );
use Test::More;

sub glyphs { my ( $min, $max ) = @_; return [ map { my $c = $_; map { ( $c * 13 + $_ * 7 ) & 0xFF } 0 .. 7 } $min .. $max ] }
my $font = pack( 'C*', @{ glyphs( 32, 127 ) } );

# [ RANGE option or undef, min, max ]
my @cases = (
    [ undef,     32, 127 ],
    [ '32-40',   32, 40 ],
    [ '48-57',   48, 57 ],
    [ '65-90',   65, 90 ],
    [ '127-127', 127, 127 ],
);

for my $case ( @cases ) {
    my ( $range, $min, $max ) = @$case;
    my $id = 'RANGE ' . ( $range // 'none' );
    my $t = make_game();
    write_file( $t, 'font.ch8', $font );
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'CUSTOM_CHARSET FILE=game_data/font.ch8' . ( defined $range ? " RANGE=$range" : '' ) );
    my $res = run_datagen( $t );
    is( $res->{status}, 0, "$id: datagen exits 0" ) or do { diag( $res->{err} ); next };

    my $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^#define CUSTOM_CHARSET_MIN_CHAR $min$/m, "T-datagen-09-defines: $id: CUSTOM_CHARSET_MIN_CHAR $min" );
    like( $h, qr/^#define CUSTOM_CHARSET_MAX_CHAR $max$/m, "T-datagen-09-defines: $id: CUSTOM_CHARSET_MAX_CHAR $max" );

    my $c = slurp( "$res->{gen}/game_data.c" );
    my ( $body ) = $c =~ /^uint8_t custom_charset\[ \( CUSTOM_CHARSET_MAX_CHAR - CUSTOM_CHARSET_MIN_CHAR \+ 1 \) \* 8 \] = \{\n(.*?)^\};/ms;
    ok( defined $body, "$id: custom_charset[] declared with size ( MAX - MIN + 1 ) * 8" );
    my @bytes = map { hex } ( $body // '' ) =~ /0x([0-9a-f]{2})/g;
    is( scalar @bytes, ( $max - $min + 1 ) * 8, "T-datagen-09-size: $id: initialiser count equals the declared size" );
    is_deeply( \@bytes, glyphs( $min, $max ), "T-datagen-09-glyphs: $id: glyphs of chars $min..$max" );
}

done_testing();

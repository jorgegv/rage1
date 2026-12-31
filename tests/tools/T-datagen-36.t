#!/usr/bin/env perl
# T-datagen-36: the packing of the cells of the cell maps (doc/design/CELL-MAPS.md,
# doc/design/BTILE-DATA-DEDUPE.md), from the subs of RAGE::Datagen::CellMaps: Jigsaw, the
# Greedy and the Chain
#   -cells    in cells of 8, 16 and 32 bytes, with less and with more than 255
#             of them, each algorithm gives back the same cells from its bytes
#             and its table, and a cell that is another one upside down or
#             mirrored (not in 32 bytes) is stored once
#   -wins     each algorithm is the smallest in a made case, and is the one
#             selected
#   -code     the Chain is not selected if it wins less than its code takes
#   -segments a segment has 32 cells at most, and there are shorter ones where
#             each screen has a few cells
#   -seed     the same bytes with another hash seed, and when it runs again

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use DatagenTest qw( cell_map_cells );
use Test::More;
{ package main; require RAGE::BTileUtils; require RAGE::FileUtils; }
require RAGE::Datagen::CellMaps;

my $dir = tempdir( CLEANUP => 1 );

my $random;	# the same numbers in any perl
sub random { $random = ( $random * 1103515245 + 12345 ) & 0x7fffffff; return ( $random >> 8 ) % $_[ 0 ] }

# different cells, of $size bytes, by kind:
#   steps     each one is one before with some bytes changed: for the Chain
#   strings   pieces of a string of bytes, 3 bytes apart: for the Greedy
#   few       of 4 values, seven of them
sub made_cells {
    my ( $kind, $size, $n ) = @_;
    $random = 3 * 7919;
    my ( %seen, @cells );
    my @values = ( ( map { random( 256 ) } 1 .. 2 ), 0, 255 );
    my $string = $kind eq 'few' ? '' : join( '', map { chr( random( 256 ) ) } 1 .. 3 * $n + $size );
    while ( @cells < $n ) {
        my $cell;
        if ( $kind eq 'few' ) {
            $cell = join( '', map { chr( $values[ random( 4 ) ] ) } 1 .. $size );
        } elsif ( $kind eq 'strings' ) {
            $cell = substr( $string, 3 * ( ( @cells * 7 ) % $n ), $size );
        } else {
            $cell = @cells ? $cells[ random( scalar( @cells ) ) ] : substr( $string, 0, $size );
            substr( $cell, random( $size ), 1 ) = chr( random( 256 ) ) foreach 1 .. 2;
        }
        push @cells, $cell if not $seen{ $cell }++;
    }
    return @cells;
}
sub upside_down { return join( '', map { scalar( reverse( $_ ) ) } unpack( '(a8)*', $_[ 0 ] ) ) }
sub mirrored {
    my $cell = shift;
    return join( '', map { pack( 'b8', unpack( 'B8', $_ ) ) } split( //, $cell ) ) if length( $cell ) == 8;
    return join( '', map { pack( 'B8', join( '', ( split( //, unpack( 'B8', $_ ) ) )[ 3, 2, 1, 0, 7, 6, 5, 4 ] ) ) } split( //, substr( $cell, 8 ) . substr( $cell, 0, 8 ) ) );
}

# packs the cells of some screens: the algorithm, the bytes, the table and the
# numbers, and what $ctx->{packing} has
sub pack_screens {
    my $ctx = {};
    my @result = RAGE::Datagen::CellMaps::pack_cells( $ctx, $dir, [ @_ ] );
    return ( @result, $ctx->{packing}{'the cell maps'} );
}

# -cells
foreach my $size ( 8, 16, 32 ) {
    foreach my $n ( 1, 40, 300 ) {
        my @cells = made_cells( 'steps', $size, $n );
        my @turned = ( upside_down( $cells[ 0 ] ), $size < 32 ? ( mirrored( $cells[ -1 ] ), upside_down( mirrored( $cells[ -1 ] ) ) ) : () );
        my %all = map { $_ => 1 } @cells, @turned;
        # screens of 30 cells, that share some
        my @screens = map { [ undef, @cells[ grep { $_ < $n } 25 * $_ .. 25 * $_ + 29 ], $_ ? () : @turned ] } 0 .. int( ( $n - 1 ) / 25 );
        foreach my $algorithm ( qw( Jigsaw Greedy Chain ) ) {
            local $ENV{'RAGE1_TEST_PACKING'} = $algorithm;
            my $name = "-cells: $n of $size bytes, $algorithm";
            my ( $selected, $bytes, $table, $number ) = pack_screens( @screens );
            is( $selected, $algorithm, "$name: selected" );
            my ( $got ) = eval { cell_map_cells( $bytes, $table, $size, $algorithm eq 'Chain' ) };
            is( $@, '', "$name: the bytes and the table are right" );
            is( scalar( keys %$number ), scalar( keys %all ), "$name: a number for each different cell" );
            is( scalar( grep { ( $got->[ $number->{ $_ } ] // '' ) ne $_ } keys %all ), 0, "$name: each number gives its cell" );
            ok( length( $bytes ) <= $n * $size, "$name: the cells upside down or mirrored are stored once" ) if $algorithm ne 'Chain';
            is( scalar( grep { $_ & ( $algorithm eq 'Chain' ? 0x11 : 0x1f ) } unpack( 'C*', $table ) ) - ( $algorithm eq 'Chain' ? 1 : 0 ), $n,
                "$name: the cells upside down or mirrored are not stored" ) if $size < 32;
        }
    }
}

# -wins
foreach my $c ( [ Jigsaw => 'few', 7 ], [ Greedy => 'strings', 100 ], [ Chain => 'steps', 100 ] ) {
    my ( $algorithm, $kind, $n ) = @$c;
    my ( $selected, undef, undef, undef, $packing ) = pack_screens( [ made_cells( $kind, 16, $n ) ] );
    my $size = $packing->[ 0 ];
    is( $selected, $algorithm, "-wins: $algorithm is selected (" . join( ', ', map { "$_ $size->{ $_ }" } sort keys %$size ) . ')' );
    cmp_ok( $size->{ $algorithm }, '<', $size->{ $_ }, "-wins: $algorithm takes less than $_" )
        foreach grep { $_ ne $algorithm and not ( $algorithm eq 'Jigsaw' and $_ eq 'Chain' ) } sort keys %$size;
}

# -code: in the case of Jigsaw the Chain is some bytes smaller
{
    my ( $selected, undef, undef, undef, $packing ) = pack_screens( [ made_cells( 'few', 16, 7 ) ] );
    cmp_ok( $packing->[ 0 ]{'Chain'}, '<', $packing->[ 0 ]{'Jigsaw'}, '-code: the Chain takes less' );
    is( $selected, 'Jigsaw', '-code: and is not selected' );
    like( $packing->[ 2 ], qr/^ \(the Chain needs \d+ bytes more of program\)$/, '-code: the note' );
}

# -segments
{
    local $ENV{'RAGE1_TEST_PACKING'} = 'Chain';
    my @cells = made_cells( 'steps', 16, 200 );
    my %segments;
    foreach my $n ( 200, 5 ) {	# cells of a screen
        my ( undef, $bytes, $table ) = pack_screens( map { [ @cells[ map { ( $_ * 37 ) % 200 } $n * $_ .. $n * $_ + $n - 1 ] ] } 0 .. 200 / $n - 1 );
        ( undef, $segments{ $n } ) = cell_map_cells( $bytes, $table, 16, 1 );
        my ( $most, $count ) = ( 0, 0 );
        foreach my $b ( unpack( 'C*', $table ) ) {
            $count = 0 if $b & 0x10;
            $count++;
            $most = $count if $count > $most;
        }
        cmp_ok( $most, '<=', 32, "-segments: 32 cells at most ($n cells in a screen)" );
    }
    cmp_ok( $segments{ 5 }, '>', $segments{ 200 }, "-segments: more segments with 5 cells in a screen ($segments{ 5 }) than with 200 ($segments{ 200 })" );
}

# -seed
{
    my $script = 'package main; require RAGE::BTileUtils; require RAGE::FileUtils; require RAGE::Datagen::CellMaps; require Digest::MD5;'
        . ' my @c = map { my $s = $_; pack( "C*", map { ( $s * 37 + ( $_ * $_ * ( $s % 7 + 3 ) ) ) & 0xff } 0 .. 15 ) } 1 .. 200;'
        . ' foreach ( qw( Jigsaw Greedy Chain ) ) { $ENV{RAGE1_TEST_PACKING} = $_;'
        . ' my ( $name, $bytes, $table, $n ) = RAGE::Datagen::CellMaps::pack_cells( {}, $ARGV[0], [ [ @c[ 0 .. 120 ] ], [ @c[ 80 .. 199 ] ] ] );'
        . ' print Digest::MD5::md5_hex( $bytes, $table, map { $_, $n->{ $_ } } sort keys %$n ), " " }';
    my @got = map { local $ENV{'PERL_HASH_SEED'} = $_; open( my $p, '-|', $^X, "-I$FindBin::Bin/../../lib", '-e', $script, $dir ) or die; scalar( <$p> ) } 1, 1, 2, 3;
    like( $got[ 0 ], qr/^(?:[0-9a-f]{32} ){3}$/, '-seed: the three algorithms' );
    is( $got[ $_ ], $got[ 0 ], "-seed: the same bytes, run $_" ) foreach 1 .. 3;
}

done_testing();

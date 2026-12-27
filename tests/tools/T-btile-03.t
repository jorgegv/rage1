#!/usr/bin/env perl
# T-btile-03: datagen's btile arena (generate_btiles in
# lib/RAGE/Datagen/Btiles.pm) dedupes cells of the asset backend's cell size
# (#351): 8 bytes on ZX and CPC mode 1 mono, 16 bytes in CPC mode 1.
#
# generate_btiles runs on a set of btiles with repeated cells (in one btile,
# across btiles and across frames, and cells that share only an 8-byte half),
# with the backend datagen would pick (main::asset_backend is stubbed here):
#   -zx      the ZX backend: arena and offsets are btile_deduplicate_arena_best
#            of the 8-byte cells, as before #351
#   -mode1   the mode 1 backend: the same with 16-byte cells; the arena is
#            smaller than the cells
# and in both, every cell pointer of every frame points at that cell's bytes.
# CPC_MODE 1 cannot be set in a game yet (it comes with #352), so this runs
# generate_btiles directly instead of datagen.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib", "$FindBin::Bin/../../lib";
use DatagenTest qw( btile_pointers );
use Test::More;

require RAGE::BTileUtils;
use RAGE::AssetBackend::ZX;
use RAGE::AssetBackend::CPCMode1;
use RAGE::Datagen::Btiles qw( generate_btiles );

my $BE;
no warnings 'once';
*main::asset_backend = sub { return $BE };
use warnings 'once';

# 8x8 pixel patterns, datagen ASCII ('##' set, '..' clear), one row string each
my %pat = (
    a => [ map { $_ % 2 ? '##' x 8 : '..' x 8 } 0 .. 7 ],                    # stripes
    b => [ map { ( '##' x 4 ) . ( '..' x 4 ) } 0 .. 7 ],                     # left half set
    c => [ map { ( '..' x 4 ) . ( '##' x 4 ) } 0 .. 7 ],                     # right half set
    d => [ map { '##' x 8 } 0 .. 7 ],                                        # all set
    e => [ map { join( '', map { ( $_ + 1 ) % 3 ? '..' : '##' } 0 .. 7 ) } 0 .. 7 ],
);

# a btile from a frame list of rows of pattern names
sub btile {
    my ( $name, @frames ) = @_;
    my ( $rows, $cols ) = ( scalar( @{ $frames[0] } ), length( $frames[0][0] ) );
    my @pixels;
    foreach my $f ( @frames ) {
        foreach my $r ( @$f ) {
            foreach my $line ( 0 .. 7 ) {
                push @pixels, join( '', map { $pat{$_}[$line] } split( //, $r ) );
            }
        }
    }
    return { name => $name, rows => $rows, cols => $cols, frames => scalar( @frames ), pixels => \@pixels, sequences => [] };
}

my @btiles = (
    btile( 'same',   [ 'aa', 'aa' ] ),               # one cell, four times
    btile( 'mixed',  [ 'abc', 'cba' ] ),
    btile( 'tall',   [ 'd', 'a', 'e' ] ),
    btile( 'frames', [ 'be' ], [ 'eb' ], [ 'dd' ] ),
);

# runs generate_btiles with backend $be; returns ( \@arena, { "name/frame" => [ offsets ] } )
sub run_generate {
    $BE = shift;
    my $ctx = {
        all_btiles                 => [ map { { %$_ } } @btiles ],
        btile_name_to_index        => { map { $btiles[$_]{name} => $_ } 0 .. $#btiles },
        dataset_dependency         => { home => {
            btiles => [ 0 .. $#btiles ],
            btile_global_to_dataset_index => { map { $_ => $_ } 0 .. $#btiles },
        } },
        conditional_build_features => { ANIMATED_BTILES => 1 },	# all the frames in the table
        h_game_data_lines          => [],
        c_dataset_lines            => {},
    };
    generate_btiles( $ctx, 'home' );
    my $c = join( '', @{ $ctx->{c_dataset_lines}{home} } );
    $c =~ /uint8_t all_dataset_btile_data\[ (\d+) \] = \{\n(.*?)\};/s or die "no arena in:\n$c";
    my ( $size, $body ) = ( $1, $2 );
    my @arena = map { hex } $body =~ /0x([0-9a-f]{2}),/g;
    $size == @arena or die "arena: declared $size bytes, has " . scalar( @arena ) . "\n";
    my %ptr;
    my $pointers = btile_pointers( $c );
    foreach my $name ( keys %$pointers ) {
        foreach my $f ( 0 .. $#{ $pointers->{$name} } ) {
            $ptr{"$name/$f"} = [ map { ( $_ // '' ) =~ /^&all_dataset_btile_data\[ (\d+) \]$/ } @{ $pointers->{$name}[$f] } ];
        }
    }
    return ( \@arena, \%ptr );
}

foreach my $case ( [ 'zx', RAGE::AssetBackend::ZX->new(), 8 ], [ 'mode1', RAGE::AssetBackend::CPCMode1->new( mode => 1 ), 16 ] ) {
    my ( $name, $be, $cs ) = @$case;
    my ( $arena, $ptr ) = run_generate( $be );

    # the cells, as the backend packs them, in datagen's order
    my ( @cells, @offsets, @raw );
    foreach my $t ( @btiles ) {
        my $tc = $be->btile_cell_bytes( $t );
        push @cells, map { [ $t->{name}, $_, $tc->[$_] ] } 0 .. $#$tc;
    }
    foreach my $c ( @cells ) {
        push @offsets, scalar( @raw );
        push @raw, @{ $c->[2] };
    }
    is( scalar( grep { @{ $_->[2] } != $cs } @cells ), 0, "T-btile-03-$name: every cell is $cs bytes" );

    my ( $want_off, $want_arena ) = btile_deduplicate_arena_best( [ @offsets ], [ @raw ], $cs );
    is_deeply( $arena, $want_arena, "T-btile-03-$name: the arena is btile_deduplicate_arena_best's, cell size $cs" );
    cmp_ok( scalar( @$arena ), '<', scalar( @raw ), "T-btile-03-$name: the arena is smaller than the cells" );

    my @bad;
    my $i = 0;
    foreach my $t ( @btiles ) {
        my $per_frame = $t->{rows} * $t->{cols};
        foreach my $f ( 0 .. $t->{frames} - 1 ) {
            my $p = $ptr->{"$t->{name}/$f"} or do { push @bad, "$t->{name}/$f: no pointers"; next };
            push @bad, "$t->{name}/$f: " . scalar( @$p ) . " pointers" if @$p != $per_frame;
            foreach my $k ( 0 .. $per_frame - 1 ) {
                my ( $o, $want ) = ( $p->[$k], $cells[ $i + $k ][2] );
                push @bad, "$t->{name}/$f cell $k"
                    if !defined( $o ) or $o + $cs > @$arena or join( ',', @$arena[ $o .. $o + $cs - 1 ] ) ne join( ',', @$want );
                push @bad, "$t->{name}/$f cell $k: offset not best's"
                    if defined( $o ) and $o != $want_off->[ $i + $k ];
            }
            $i += $per_frame;
        }
    }
    is_deeply( \@bad, [], "T-btile-03-$name: every frame's cell pointer points at its $cs cell bytes" );
}

done_testing();

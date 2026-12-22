#!/usr/bin/env perl
# T-datagen-17: 128K screen without a numeric DATASET (doc/testing/TEST-PLAN.md §5.1, D-127, #278)
#
# On 128K the engine reads every screen from the banked dataset at 0x5B00
# (screen_dataset_map, map_enter_screen), so a screen in the 'home' dataset
# (no DATASET, or DATASET home) was mapped to dataset 0 and showed another
# screen's data. datagen must stop with a message naming the screen, its file
# and line.
#
#   -controls  a 128K screen with a numeric DATASET, a 48K screen without
#              DATASET or with DATASET home, and a 128K screen without
#              DATASET whose PATCH_SCREEN sets a numeric one, are accepted
#   -home      the 48K screens in 'home' are mapped to dataset 0 in
#              screen_dataset_map[] without a Perl "isn't numeric" warning (#472)
#   -48k       a 48K screen with a DATASET other than a number or 'home'
#              (HOME) fails with the screen, its file and line; it was
#              mapped to dataset 0 with only a Perl warning (#475)

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen edit_file write_file slurp );
use Test::More;

my $GC  = 'game_config/Game.gdata';
my $MAP = 'map/Main.gdata';

# $dataset: the screen's DATASET line ('' for none); $patch: a PATCH_SCREEN DATASET
sub run_screen {
    my ( $zx128, $dataset, $patch ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" ) if $zx128;
    edit_file( $t, $MAP, qr/^\tDATASET\t\t0\n/m, $dataset eq '' ? '' : "\tDATASET\t\t$dataset\n" );
    write_file( $t, 'patches/map/Main.gdata', "PATCH_SCREEN NAME=Main\n\tDATASET $patch\nEND_SCREEN\n" )
        if defined $patch;
    return run_datagen( $t );
}

for my $case ( [ 1, '0' ], [ 0, '' ], [ 0, 'home' ], [ 1, '', '0' ] ) {
    my ( $zx128, $dataset, $patch ) = @$case;
    my $what = sprintf( '%sK screen %s%s', $zx128 ? 128 : 48,
        $dataset eq '' ? 'without DATASET' : "with DATASET $dataset",
        defined $patch ? ", PATCH_SCREEN DATASET $patch" : '' );
    my $res = run_screen( @$case );
    is( $res->{status}, 0, "T-datagen-17-controls: $what accepted" ) or diag( $res->{err} );
    next if $zx128;
    unlike( $res->{err}, qr/isn't numeric/, "T-datagen-17-home: $what: no \"isn't numeric\" warning" );
    like( slurp( "$res->{gen}/game_data.c" ), qr/^\t\{ \.dataset_num = 0, \.dataset_local_screen_num = 0 \},\t\/\/ Screen 'Main'$/m,
        "T-datagen-17-home: $what: mapped to dataset 0" );
}

for my $dataset ( '', 'home' ) {
    my $what = '128K screen ' . ( $dataset eq '' ? 'without DATASET' : "with DATASET $dataset" );
    my $res = run_screen( 1, $dataset );
    isnt( $res->{status}, 0, "T-datagen-17: $what: datagen fails" );
    like( $res->{err}, qr/^SCREEN: \S*\Q$MAP\E, line 1: screen 'Main' has no numeric DATASET \('home'\)/m,
        "T-datagen-17: $what: the message names the screen, file and line" ) or diag( $res->{err} );
}

for my $dataset ( 'HOME', 'foo' ) {
    my $res = run_screen( 0, $dataset );
    isnt( $res->{status}, 0, "T-datagen-17-48k: 48K screen with DATASET $dataset: datagen fails" );
    like( $res->{err}, qr/^SCREEN: \S*\Q$MAP\E, line 1: screen 'Main' has DATASET '\Q$dataset\E': DATASET must be a number or 'home'/m,
        "T-datagen-17-48k: 48K screen with DATASET $dataset: the message names the screen, file and line" ) or diag( $res->{err} );
}

done_testing();

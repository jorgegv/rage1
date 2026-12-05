#!/usr/bin/env perl
# T-datagen-10: -c state dump (doc/testing/TEST-PLAN.md §5.1)
#
# "make data" runs datagen with -c, which writes build/generated/internal_state.dmp
# (a Data::Dumper dump of $all_state, read back with eval by other tools).
# The game is the base fixture as a 128K game with two screens in two
# datasets, an item, a hotzone and SOUND settings, so the dump holds many hashes.
#
#   -loads    the dump evals back to a hash with the parsed screens, items
#             and sounds
#   (no aspect) the dump is the same for PERL_HASH_SEED 0..5: XFAIL D-02
#             (Data::Dumper writes hash keys in hash order; sorted keys would
#             make it stable)

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp );
use Test::More;

sub game {
    my $t = make_game();
    edit_file( $t, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'SOUND ENEMY_KILLED=1 HERO_DIED=2 GAME_OVER=3',
        'INVENTORY_AREA TOP=23 LEFT=21 BOTTOM=23 RIGHT=30' );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'ITEM NAME=Key BTILE=Block ROW=8 COL=8', 'HOTZONE NAME=Z ROW=8 COL=8 WIDTH=1 HEIGHT=1 ACTIVE=1' );
    write_file( $t, 'map/Second.gdata', join( '', "BEGIN_SCREEN\n", map( { "\t$_\n" }
        'NAME Second', 'DATASET 1', 'HERO STARTUP_XPOS=16 STARTUP_YPOS=16', 'DECORATION NAME=D BTILE=Block ROW=2 COL=2' ), "END_SCREEN\n" ) );
    return $t;
}

my %dumps;
for my $seed ( 0 .. 5 ) {
    my $res = run_datagen( game(), dump => 1, seed => $seed );
    is( $res->{status}, 0, "PERL_HASH_SEED=$seed: datagen -c exits 0" ) or do { diag( $res->{err} ); next };
    my $f = "$res->{gen}/internal_state.dmp";
    ok( -s $f, "PERL_HASH_SEED=$seed: internal_state.dmp written" ) or next;
    my $text = slurp( $f );
    $dumps{ $text }++;
    next if $seed;

    my $all_state;
    eval $text;
    is( $@, '', 'T-datagen-10-loads: the dump evals' );
    is_deeply( [ map { $_->{'name'} } @{ $all_state->{'screens'} // [] } ], [ qw( Main Second ) ], 'T-datagen-10-loads: screens' );
    is_deeply( [ map { $_->{'name'} } @{ $all_state->{'all_items'} // [] } ], [ 'Key' ], 'T-datagen-10-loads: items' );
    is_deeply( $all_state->{'game_config'}{'sounds'}, { enemy_killed => 1, hero_died => 2, game_over => 3 }, 'T-datagen-10-loads: sounds' );
}

TODO: {
    local $TODO = 'D-02: the -c state dump depends on Perl hash order';
    is( scalar( keys %dumps ), 1, 'T-datagen-10: the dump is the same for PERL_HASH_SEED 0..5' );
}

done_testing();

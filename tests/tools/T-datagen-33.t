#!/usr/bin/env perl
# T-datagen-33: ENEMY_FRAME_ON_MOVE (#524), the new frame of an enemy waits for its
# next move (doc/testing/TEST-PLAN.md §5.1)
#
#   -on       1 adds the feature ENEMY_FRAME_ON_MOVE and changes nothing else
#   -default  0 gives the output of a game without ENEMY_FRAME_ON_MOVE
#   -bad      any other value fails with file and line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';

sub run_game {
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG', @_ ) if @_;
    return run_datagen( $t );
}

my $ref = run_game();
is( $ref->{status}, 0, 'T-datagen-33: datagen exits 0' ) or diag( $ref->{err} );

my $off = run_game( 'ENEMY_FRAME_ON_MOVE 0' );
is( gen_diff( $ref->{gen}, $off->{gen} ), undef, 'T-datagen-33-default: 0 is the same output as without it' );

my $on = run_game( 'ENEMY_FRAME_ON_MOVE 1' );
is( $on->{status}, 0, 'T-datagen-33-on: datagen exits 0' ) or diag( $on->{err} );
is_deeply( [ sort @{ features( $on ) } ], [ sort @{ features( $ref ) }, 'ENEMY_FRAME_ON_MOVE' ],
    'T-datagen-33-on: one feature more, ENEMY_FRAME_ON_MOVE' );
unlink( "$_->{gen}/features.h" ) for ( $ref, $on );
is( gen_diff( $ref->{gen}, $on->{gen} ), undef, 'T-datagen-33-on: the other files are the same' );

for my $value ( qw( 2 YES ) ) {
    my $r = run_game( "ENEMY_FRAME_ON_MOVE $value" );
    isnt( $r->{status}, 0, "T-datagen-33-bad ($value): datagen fails" );
    like( $r->{err}, qr{^ENEMY_FRAME_ON_MOVE: .*\Q$GC\E, line \d+: ENEMY_FRAME_ON_MOVE must be 0 or 1$}m, "T-datagen-33-bad ($value): names the file and line" );
}

done_testing();

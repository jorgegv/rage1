#!/usr/bin/env perl
# T-datagen-14: HOTZONE state slots (doc/testing/TEST-PLAN.md §5.1, D-63)
#
# DATAGEN.md: a HOTZONE's ACTIVE is its initial state; without
# CAN_CHANGE_STATE the state does not change during the game.  The engine
# treats a hotzone without a state slot (ASSET_NO_STATE) as always active
# (engine/src/flow.c), so a hotzone that starts inactive needs a slot with
# its initial value 0 (F_HOTZONE_ACTIVE clear).
#
#   -slot     Off (ACTIVE=0, no CAN_CHANGE_STATE) and Sw (ACTIVE=0
#             CAN_CHANGE_STATE=1) get a state slot whose initial state is 0
#             (D-63, fixed in #204: Off had none and always triggered)
#   -nostate  On (ACTIVE=1, no CAN_CHANGE_STATE) and Bare (no ACTIVE) keep
#             ASSET_NO_STATE, so games without an inactive static hotzone
#             generate the same output as before

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines slurp );
use Test::More;

my @hz = (
    [ Off  => 'ACTIVE=0',                    0 ],
    [ On   => 'ACTIVE=1',                    undef ],
    [ Sw   => 'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ Bare => '',                            undef ],
);

my $t = make_game();
add_lines( $t, 'map/Main.gdata', 'END_SCREEN', map {
    my ( $name, $args ) = @{ $hz[ $_ ] };
    "HOTZONE NAME=$name ROW=10 COL=" . ( 2 + 4 * $_ ) . " WIDTH=2 HEIGHT=2 $args"
} 0 .. $#hz );
my $res = run_datagen( $t );
is( $res->{status}, 0, 'T-datagen-14: datagen exits 0' ) or diag( $res->{err} );

my $c = slurp( "$res->{gen}/game_data.c" );
my ( $tab ) = $c =~ /^struct hotzone_info_s screen_Main_hotzones\[ \d+ \] = \{\n(.*?)^\};/ms;
my @index = map { /\.state_index = (\w+) \},?$/ ? $1 : $_ } split( /\n/, $tab // '' );
my ( $st ) = $c =~ /^struct asset_state_s screen_Main_asset_state\[ \d+ \] = \{\n(.*?)^\};/ms;
my @state = map { /\.asset_initial_state = (\w+) \},/ ? $1 : $_ } split( /\n/, $st // '' );

is( scalar @index, scalar @hz, 'T-datagen-14: one hotzone record per HOTZONE' );
for my $n ( 0 .. $#hz ) {
    my ( $name, $args, $want ) = @{ $hz[ $n ] };
    my $idx = $index[ $n ] // 'none';
    if ( defined $want ) {
        ok( $idx =~ /^\d+$/ && defined $state[ $idx ], "T-datagen-14-slot: $name ($args) has a state slot" )
            or diag( "state_index $idx" );
        is( $idx =~ /^\d+$/ ? $state[ $idx ] : undef, $want, "T-datagen-14-slot: $name ($args) starts inactive" );
    } else {
        is( $idx, 'ASSET_NO_STATE', "T-datagen-14-nostate: $name (" . ( $args || 'no ACTIVE' ) . ') has no state slot' );
    }
}

done_testing();

#!/usr/bin/env perl
# T-datagen-14: HOTZONE state slots (doc/testing/TEST-PLAN.md §5.1, D-63)
#
# DATAGEN.md: a HOTZONE's ACTIVE is its initial state, and CAN_CHANGE_STATE
# says if the state can change during the game; they go together.  The engine
# treats a hotzone without a state slot (ASSET_NO_STATE) as always active
# (engine/src/flow.c).
#
#   -slot     Off and Sw (CAN_CHANGE_STATE=1) get a state slot whose initial
#             state is their ACTIVE
#   -nostate  On (ACTIVE=1 CAN_CHANGE_STATE=0) and Bare (none of them) have
#             ASSET_NO_STATE
#   -bad      one without the other, and ACTIVE=0 CAN_CHANGE_STATE=0 (D-63:
#             it always triggered, then #204 gave it a slot), fail with the
#             file and the line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines slurp );
use Test::More;

my @hz = (
    [ Off  => 'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ On   => 'ACTIVE=1 CAN_CHANGE_STATE=0', undef ],
    [ Sw   => 'ACTIVE=1 CAN_CHANGE_STATE=1', 1 ],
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
        is( $idx =~ /^\d+$/ ? $state[ $idx ] : undef, $want, "T-datagen-14-slot: $name ($args) starts with its ACTIVE" );
    } else {
        is( $idx, 'ASSET_NO_STATE', "T-datagen-14-nostate: $name (" . ( $args || 'no ACTIVE' ) . ') has no state slot' );
    }
}

# [ arguments, message ]
my @bad = (
    [ 'ACTIVE=1',                    'has ACTIVE but not CAN_CHANGE_STATE: write both or none' ],
    [ 'ACTIVE=0',                    'has ACTIVE but not CAN_CHANGE_STATE: write both or none' ],
    [ 'CAN_CHANGE_STATE=1',          'has CAN_CHANGE_STATE but not ACTIVE: write both or none' ],
    [ 'CAN_CHANGE_STATE=0',          'has CAN_CHANGE_STATE but not ACTIVE: write both or none' ],
    [ 'ACTIVE=0 CAN_CHANGE_STATE=0', 'has ACTIVE=0 and CAN_CHANGE_STATE=0: it would never be active, ACTIVE=0 needs CAN_CHANGE_STATE=1' ],
);
for my $b ( @bad ) {
    my ( $args, $msg ) = @$b;
    my $g = make_game();
    add_lines( $g, 'map/Main.gdata', 'END_SCREEN', "HOTZONE NAME=Bad ROW=10 COL=2 WIDTH=2 HEIGHT=2 $args" );
    my $r = run_datagen( $g );
    isnt( $r->{status}, 0, "T-datagen-14-bad: HOTZONE $args fails" );
    like( $r->{err}, qr{^HOTZONE: build/game_data/map/Main\.gdata, line \d+: 'Bad' \Q$msg\E$}m, "T-datagen-14-bad: HOTZONE $args: message" );
}

done_testing();

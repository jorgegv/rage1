#!/usr/bin/env perl
# T-datagen-16: btile state slots (doc/testing/TEST-PLAN.md §5.1, #260)
#
# DATAGEN.md: an OBSTACLE's (DECORATION's, HARMFUL's) ACTIVE is its initial
# state, and CAN_CHANGE_STATE says if the state can change during the game;
# they go together.  The engine draws a btile without a state slot
# (ASSET_NO_STATE) always (engine/src/map.c).
#
#   -slot     ObOff, HaOff, DeOff and ObSw (CAN_CHANGE_STATE=1) get a state
#             slot whose initial state is their ACTIVE
#   -nostate  ObOn (ACTIVE=1 CAN_CHANGE_STATE=0) and ObBare (none of them)
#             have ASSET_NO_STATE
#   -bad      one without the other, and ACTIVE=0 CAN_CHANGE_STATE=0 (it was
#             always drawn, then #260 gave it a slot), fail with the file and
#             the line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines slurp );
use Test::More;

my @bt = (
    [ ObOff  => 'OBSTACLE',   'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ HaOff  => 'HARMFUL',    'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ DeOff  => 'DECORATION', 'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ ObSw   => 'OBSTACLE',   'ACTIVE=1 CAN_CHANGE_STATE=1', 1 ],
    [ ObOn   => 'OBSTACLE',   'ACTIVE=1 CAN_CHANGE_STATE=0', undef ],
    [ ObBare => 'OBSTACLE',   '',                            undef ],
);
my $row = 10;
my $col = sub { 2 + 4 * $_[0] };

my $t = make_game();
add_lines( $t, 'map/Main.gdata', 'END_SCREEN', map {
    my ( $name, $type, $args ) = @{ $bt[ $_ ] };
    "$type NAME=$name BTILE=Block ROW=$row COL=" . $col->( $_ ) . " $args"
} 0 .. $#bt );
my $res = run_datagen( $t );
is( $res->{status}, 0, 'T-datagen-16: datagen exits 0' ) or diag( $res->{err} );

my $c = slurp( "$res->{gen}/game_data.c" );
my ( $tab ) = $c =~ /^struct btile_pos_s screen_Main_btile_pos\[ \d+ \] = \{\n(.*?)^\};/ms;
my %index = map { /\.row = (\d+), \.col = (\d+),.*\.state_index = (\w+) \},?$/ ? ( "$1,$2" => $3 ) : () } split( /\n/, $tab // '' );
my ( $st ) = $c =~ /^struct asset_state_s screen_Main_asset_state\[ \d+ \] = \{\n(.*?)^\};/ms;
my @state = map { /\.asset_initial_state = (\w+) \},/ ? $1 : $_ } split( /\n/, $st // '' );

for my $n ( 0 .. $#bt ) {
    my ( $name, $type, $args, $want ) = @{ $bt[ $n ] };
    my $idx = $index{ "$row," . $col->( $n ) } // 'none';
    my $what = "$name ($type " . ( $args || 'no ACTIVE' ) . ')';
    if ( defined $want ) {
        ok( $idx =~ /^\d+$/ && defined $state[ $idx ], "T-datagen-16-slot: $what has a state slot" )
            or diag( "state_index $idx" );
        is( $idx =~ /^\d+$/ ? $state[ $idx ] : undef, $want, "T-datagen-16-slot: $what starts with its ACTIVE" );
    } else {
        is( $idx, 'ASSET_NO_STATE', "T-datagen-16-nostate: $what has no state slot" );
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
for my $type ( qw( OBSTACLE DECORATION HARMFUL ) ) {
    for my $b ( @bad ) {
        my ( $args, $msg ) = @$b;
        my $g = make_game();
        add_lines( $g, 'map/Main.gdata', 'END_SCREEN', "$type NAME=Bad BTILE=Block ROW=10 COL=2 $args" );
        my $r = run_datagen( $g );
        isnt( $r->{status}, 0, "T-datagen-16-bad: $type $args fails" );
        like( $r->{err}, qr{^$type: build/game_data/map/Main\.gdata, line \d+: 'Bad' \Q$msg\E$}m, "T-datagen-16-bad: $type $args: message" );
    }
}

done_testing();

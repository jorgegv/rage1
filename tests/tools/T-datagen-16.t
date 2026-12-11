#!/usr/bin/env perl
# T-datagen-16: btile state slots (doc/testing/TEST-PLAN.md §5.1, #260)
#
# DATAGEN.md: an OBSTACLE's (DECORATION's, HARMFUL's) ACTIVE is its initial
# state; without CAN_CHANGE_STATE the state does not change during the game.
# The engine draws a btile without a state slot (ASSET_NO_STATE) always
# (engine/src/map.c), so a btile that starts inactive needs a slot with its
# initial value 0 (F_BTILE_ACTIVE clear).
#
#   -slot     ObOff, HaOff, DeOff (ACTIVE=0, no CAN_CHANGE_STATE) and ObSw
#             (ACTIVE=0 CAN_CHANGE_STATE=1) get a state slot whose initial
#             state is 0 (#260: the first three had none and were always
#             drawn)
#   -nostate  ObOn (ACTIVE=1, no CAN_CHANGE_STATE) and ObBare (no ACTIVE)
#             keep ASSET_NO_STATE, so games without an inactive static btile
#             generate the same output as before

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines slurp );
use Test::More;

my @bt = (
    [ ObOff  => 'OBSTACLE',   'ACTIVE=0',                    0 ],
    [ HaOff  => 'HARMFUL',    'ACTIVE=0',                    0 ],
    [ DeOff  => 'DECORATION', 'ACTIVE=0',                    0 ],
    [ ObSw   => 'OBSTACLE',   'ACTIVE=0 CAN_CHANGE_STATE=1', 0 ],
    [ ObOn   => 'OBSTACLE',   'ACTIVE=1',                    undef ],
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
        is( $idx =~ /^\d+$/ ? $state[ $idx ] : undef, $want, "T-datagen-16-slot: $what starts inactive" );
    } else {
        is( $idx, 'ASSET_NO_STATE', "T-datagen-16-nostate: $what has no state slot" );
    }
}

done_testing();

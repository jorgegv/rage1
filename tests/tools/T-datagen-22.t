#!/usr/bin/env perl
# T-datagen-22: CPC_SCREEN_POSITION, where the 32x24 game screen sits on the
# 40x25 CPC screen, 80x25 in CPC_MODE 2 (doc/design/DATAGEN.md; #347, #430)
#
# The base fixture says ZX_TARGET 48; the CPC cases replace it with PLATFORM
# cpc464:
#   -default    a CPC game without CPC_SCREEN_POSITION puts it at row 0,
#               column 0 in features.h
#   -set        TOP and LEFT go to features.h; one alone leaves the other 0
#   -bad        a value out of range (TOP 0..1, LEFT 0..8), not a number or
#               an unknown option fails with file and line
#   -mode2      in CPC_MODE 2 (80x25 cells, #430) LEFT is 0..48: LEFT=48 goes
#               to features.h, LEFT=49 fails with file and line; CPC_MODE
#               given after CPC_SCREEN_POSITION, so the check does not
#               depend on the order
#   -zx         CPC_SCREEN_POSITION on a ZX game changes nothing

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file gen_diff slurp );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
# ( top, left ) from features.h, undef if not there
sub position {
    my $r = shift;
    my $f = slurp( "$r->{gen}/features.h" );
    my ( $top )  = $f =~ /^#define CPC_SCREEN_POSITION_TOP\s+(\d+)$/m;
    my ( $left ) = $f =~ /^#define CPC_SCREEN_POSITION_LEFT\s+(\d+)$/m;
    return ( $top, $left );
}

{
    my $name = 'T-datagen-22-default';
    my $r = run_ok( $name, game( 1 ) );
    is_deeply( [ position( $r ) ], [ 0, 0 ], "$name: row 0, column 0" );
}

for my $c ( [ 'TOP=1 LEFT=4', 1, 4 ], [ 'LEFT=8', 0, 8 ], [ 'TOP=1', 1, 0 ] ) {
    my ( $args, @want ) = @$c;
    my $name = "T-datagen-22-set ($args)";
    my $r = run_ok( $name, game( 1, "CPC_SCREEN_POSITION $args" ) );
    is_deeply( [ position( $r ) ], \@want, "$name: row $want[0], column $want[1]" );
}

for my $c ( [ 'TOP=2', 'TOP must be 0..1' ], [ 'LEFT=9', 'LEFT must be 0..8' ],
            [ 'LEFT=x', "LEFT must be a number from 0 to 255, not 'x'" ], [ 'ROW=1', 'unknown argument ROW' ] ) {
    my ( $args, $msg ) = @$c;
    my $r = run_datagen( game( 1, "CPC_SCREEN_POSITION $args" ) );
    isnt( $r->{status}, 0, "T-datagen-22-bad: $args fails" );
    like( $r->{err}, qr{CPC_SCREEN_POSITION: build/game_data/game_config/Game\.gdata, line \d+: \Q$msg\E},
        "T-datagen-22-bad: $args: message names the file and line" );
}

{
    my $name = 'T-datagen-22-mode2';
    my $r = run_ok( "$name (LEFT=48)", game( 1, 'CPC_SCREEN_POSITION TOP=1 LEFT=48', 'CPC_MODE 2' ) );
    is_deeply( [ position( $r ) ], [ 1, 48 ], "$name: row 1, column 48" );
    $r = run_datagen( game( 1, 'CPC_SCREEN_POSITION LEFT=49', 'CPC_MODE 2' ) );
    isnt( $r->{status}, 0, "$name: LEFT=49 fails" );
    like( $r->{err}, qr{CPC_SCREEN_POSITION: build/game_data/game_config/Game\.gdata, line \d+: LEFT must be 0\.\.48},
        "$name: LEFT=49: message names the file and line" );
}

{
    my $name = 'T-datagen-22-zx';
    my $zx  = run_ok( "$name (no CPC_SCREEN_POSITION)", game( 0 ) );
    my $pos = run_ok( "$name (CPC_SCREEN_POSITION TOP=1 LEFT=4)", game( 0, 'CPC_SCREEN_POSITION TOP=1 LEFT=4' ) );
    my $diff = gen_diff( $zx->{gen}, $pos->{gen} );
    ok( !defined( $diff ), "$name: same output as no CPC_SCREEN_POSITION" ) or diag( $diff );
    is_deeply( [ position( $zx ) ], [ undef, undef ], "$name: features.h has no position" );
}

done_testing();

#!/usr/bin/env perl
# T-datagen-37: what a game needs for colour themes chosen while it runs
# (doc/design/COLOUR-THEMES.md; doc/testing/TEST-PLAN.md §5.1)
#
#   -mono       COLOR MODE=FULL RUNTIME_MONO=1 adds the feature
#               GAMEAREA_COLOR_RUNTIME_MONO and changes nothing else, on every
#               platform; 0 is the same as without it
#   -mono-bad   another value, and 1 with MODE=MONO, are errors
#   -cells      GAME_FUNCTION TYPE=USER_CELLS_LOADED on the platforms with banks:
#               its call macro, its prototype and the feature USER_CELLS_LOADED,
#               and the cell maps are those of the game without it
#   -cells-bad  without SCREEN_STORE CELLMAP, on a platform without banks, in a
#               CODESET, and in a game with no plain obstacle, it is an error

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file slurp features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';
my $FN = 'GAME_FUNCTION TYPE=USER_CELLS_LOADED NAME=my_cells';

# the base fixture on a platform, with more lines in its GAME_CONFIG, and a
# plain obstacle, that goes in the cell map
sub run_game {
    my ( $platform, @lines ) = @_;
    return run_datagen( game( $platform, 'OBSTACLE NAME=Plain BTILE=Block ROW=12 COL=12', @lines ) );
}

sub game {
    my ( $platform, $obstacle, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, 'ZX_TARGET\t48', "PLATFORM\t$platform" . ( $platform =~ /^cpc/ ? "\n\tCPC_MODE\t1_MONO" : '' ) );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', $obstacle );
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines );
    return $t;
}

for my $platform ( qw( zx48 zx128 cpc464 cpc6128 ) ) {
    my $id = "T-datagen-37-mono ($platform)";
    my $ref = run_game( $platform, 'COLOR MODE=FULL' );
    is( $ref->{status}, 0, "$id: datagen exits 0 without it" ) or diag( $ref->{err} );
    my $off = run_game( $platform, 'COLOR MODE=FULL RUNTIME_MONO=0' );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, "$id: 0 is the same output as without it" );
    my $on = run_game( $platform, 'COLOR MODE=FULL RUNTIME_MONO=1' );
    is( $on->{status}, 0, "$id: datagen exits 0" ) or diag( $on->{err} );
    is_deeply( [ sort @{ features( $on ) } ], [ sort @{ features( $ref ) }, 'GAMEAREA_COLOR_RUNTIME_MONO' ],
        "$id: one feature more, GAMEAREA_COLOR_RUNTIME_MONO" );
    unlink( "$_->{gen}/features.h" ) for ( $ref, $on );
    is( gen_diff( $ref->{gen}, $on->{gen} ), undef, "$id: the other files are the same" );
}

for my $value ( '2', 'YES', '' ) {
    my $r = run_game( 'zx48', "COLOR MODE=FULL RUNTIME_MONO=$value" );
    isnt( $r->{status}, 0, "T-datagen-37-mono-bad ($value): datagen fails" );
    like( $r->{err}, qr/^COLOR: .*, line \d+: (?:RUNTIME_MONO must be 0 or 1, not|'RUNTIME_MONO=' is not ARGUMENT=value)/m, "T-datagen-37-mono-bad ($value): the message" );
}
{
    my $r = run_game( 'zx48', 'COLOR MODE=MONO GAMEAREA_ATTR=INK_WHITE RUNTIME_MONO=1' );
    isnt( $r->{status}, 0, 'T-datagen-37-mono-bad (MODE=MONO): datagen fails' );
    like( $r->{err}, qr/^COLOR: .*, line \d+: RUNTIME_MONO=1 is for MODE=FULL: /m, 'T-datagen-37-mono-bad (MODE=MONO): the message' );
}

for my $platform ( qw( zx128 cpc6128 ) ) {
    my $id = "T-datagen-37-cells ($platform)";
    my $ref = run_game( $platform, 'SCREEN_STORE CELLMAP' );
    is( $ref->{status}, 0, "$id: datagen exits 0 without it" ) or diag( $ref->{err} );
    like( slurp( "$ref->{gen}/game_data.h" ), qr/^#define run_game_function_user_cells_loaded\(\)\s*$/m, "$id: without it the call is nothing" );
    my $on = run_game( $platform, 'SCREEN_STORE CELLMAP', $FN );
    is( $on->{status}, 0, "$id: datagen exits 0" ) or diag( $on->{err} );
    is_deeply( [ sort @{ features( $on ) } ], [ sort @{ features( $ref ) }, 'USER_CELLS_LOADED' ], "$id: one feature more, USER_CELLS_LOADED" );
    my $h = slurp( "$on->{gen}/game_data.h" );
    like( $h, qr/^void my_cells\( void \);$/m, "$id: its prototype" );
    like( $h, qr/^#define run_game_function_user_cells_loaded\(\)\s+CALL_CODESET_FUNCTION_MY_CELLS\(\)$/m, "$id: the call" );
    is( gen_diff( "$ref->{gen}/cell_maps", "$on->{gen}/cell_maps" ), undef, "$id: the same cell maps" );
}

for my $bad (
    [ 'BTILE', 'zx128', [ $FN ], qr/^GAME_FUNCTION: .*, line \d+: TYPE=USER_CELLS_LOADED needs SCREEN_STORE CELLMAP$/m ],
    [ 'zx48', 'zx48', [ 'SCREEN_STORE CELLMAP', $FN ], qr/^GAME_FUNCTION: .*, line \d+: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: /m ],
    [ 'cpc464', 'cpc464', [ 'SCREEN_STORE CELLMAP', $FN ], qr/^GAME_FUNCTION: .*, line \d+: TYPE=USER_CELLS_LOADED can only be used on zx128 and cpc6128: /m ],
    [ 'CODESET', 'zx128', [ 'SCREEN_STORE CELLMAP', "$FN CODESET=0" ], qr/^GAME_FUNCTION: .*, line \d+: TYPE=USER_CELLS_LOADED can't be in a CODESET, .*: remove CODESET=0$/m ],
) {
    my ( $name, $platform, $lines, $message ) = @$bad;
    my $r = run_game( $platform, @$lines );
    isnt( $r->{status}, 0, "T-datagen-37-cells-bad ($name): datagen fails" );
    like( $r->{err}, $message, "T-datagen-37-cells-bad ($name): the message" );
}
{
    my $r = run_datagen( game( 'zx128', 'DECORATION NAME=NotPlain BTILE=Block ROW=12 COL=12', 'SCREEN_STORE CELLMAP', $FN ) );
    isnt( $r->{status}, 0, 'T-datagen-37-cells-bad (no cells): datagen fails' );
    like( $r->{err}, qr/^GAME_FUNCTION: TYPE=USER_CELLS_LOADED: no screen has a plain OBSTACLE, /m, 'T-datagen-37-cells-bad (no cells): the message' );
}

done_testing();

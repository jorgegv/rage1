#!/usr/bin/env perl
# T-datagen-06: PATCH_SCREEN (doc/testing/TEST-PLAN.md §5.1)
#
# The game has three screens, Main (index 0), Other (index 1) and Zlast
# (index 2, the last one parsed).  A patch file in patches/map adds a
# decoration, an enemy and a hotzone to Other, the middle one, so a patch
# that went to the first screen or to the last one parsed would be caught.
# The output must equal that of the same game with those lines written at the
# end of Other's own BEGIN_SCREEN block, and the tables of Main and Zlast must
# not change.  Patching a screen that does not exist fails with file and line.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines write_file slurp gen_diff );
use Test::More;

my @extra = (
    'DECORATION NAME=Patched BTILE=Block ROW=10 COL=12',
    'ENEMY NAME=Foe SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1',
    'HOTZONE NAME=Spot ROW=2 COL=2 WIDTH=1 HEIGHT=1 ACTIVE=1',
);

sub three_screens {
    my $t = make_game();
    for my $name ( qw( Other Zlast ) ) {
        write_file( $t, "map/$name.gdata", join( "\n", 'BEGIN_SCREEN', "\tNAME\t\t$name", "\tDATASET\t\t0",
            "\tHERO STARTUP_XPOS=16 STARTUP_YPOS=16", "\tDECORATION NAME=Deco BTILE=Block ROW=6 COL=6", 'END_SCREEN', '' ) );
    }
    return $t;
}
sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exit status 0" ) or diag( $r->{err} );
    return $r;
}
my $plain = run_ok( 'T-datagen-06-plain', three_screens() );

my $t = three_screens();
write_file( $t, 'patches/map/P.gdata', join( '', "PATCH_SCREEN NAME=Other\n", map( { "\t$_\n" } @extra ), "END_SCREEN\n" ) );
my $patched = run_ok( 'T-datagen-06-patched', $t );

$t = three_screens();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', @extra );
my $inline = run_ok( 'T-datagen-06-inline', $t );

my $diff = gen_diff( $inline->{gen}, $patched->{gen} );
ok( !defined( $diff ), 'T-datagen-06-same-as-inline: patched output equals the inline reference' ) or diag( $diff );
ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), 'T-datagen-06-applied: the patch changes the output' );

# the patched elements are in Other's tables, Main's and Zlast's are unchanged
my $c = slurp( "$patched->{gen}/game_data.c" );
like( $c, qr/^\t\/\/ Screen 'Other'\n.*?\.enemy_data = \{ 1, screen_Other_enemies \}/ms, 'T-datagen-06-enemy: Other has 1 enemy' );
like( $c, qr/^\t\/\/ Screen 'Other'\n.*?\.hotzone_data = \{ 1, screen_Other_hotzones \}/ms, 'T-datagen-06-hotzone: Other has 1 hotzone' );
like( $c, qr/^\t\/\/ Screen 'Other'\n.*?\.btile_data = \{ 2, screen_Other_btile_pos \}/ms, 'T-datagen-06-btiles: Other has 2 btiles' );
like( $c, qr/^\t\/\/ Screen 'Main'\n.*?\.btile_data = \{ 1, screen_Main_btile_pos \}.*?\.enemy_data = \{ 0, NULL \}.*?\.hotzone_data = \{ 0, NULL \}/ms,
    'T-datagen-06-main: Main still has 1 btile, no enemies, no hotzones' );
like( $c, qr/^\t\/\/ Screen 'Zlast'\n.*?\.btile_data = \{ 1, screen_Zlast_btile_pos \}.*?\.enemy_data = \{ 0, NULL \}.*?\.hotzone_data = \{ 0, NULL \}/ms,
    'T-datagen-06-last: Zlast still has 1 btile, no enemies, no hotzones' );

# patching a screen that does not exist
$t = three_screens();
write_file( $t, 'patches/map/P.gdata', "// patch\nPATCH_SCREEN NAME=Nope\n\t$extra[0]\nEND_SCREEN\n" );
my $r = run_datagen( $t );
isnt( $r->{status}, 0, 'T-datagen-06-undefined: datagen fails' );
like( $r->{err}, qr{PATCH_SCREEN: build/game_data/patches/map/P\.gdata, line 2: 'Nope' is not the name of an existing screen},
    'T-datagen-06-undefined: message names the screen, file and line' );

done_testing();

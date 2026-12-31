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
    'HOTZONE NAME=Spot ROW=2 COL=2 WIDTH=1 HEIGHT=1',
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

# #503: an animated btile added by a PATCH_SCREEN animates like one written
# in the screen's own block: same output as the inline reference, with its
# animated_btile_s record and the ANIMATED_BTILES feature (before #503 the
# patch path never set it up, and datagen wrote it as a static btile)
my $animline = 'DECORATION NAME=Anim BTILE=Block ROW=12 COL=12 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still';
sub anim_game {
    my $t = three_screens();
    add_lines( $t, 'btiles/Block.gdata', 'END_BTILE', 'SEQUENCE NAME=Still FRAMES=0' );
    return $t;
}
$t = anim_game();
write_file( $t, 'patches/map/P.gdata', "PATCH_SCREEN NAME=Other\n\t$animline\nEND_SCREEN\n" );
my $apatched = run_ok( 'T-datagen-06-anim-patched', $t );
$t = anim_game();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', $animline );
my $ainline = run_ok( 'T-datagen-06-anim-inline', $t );
$diff = gen_diff( $ainline->{gen}, $apatched->{gen} );
ok( !defined( $diff ), 'T-datagen-06-anim: patched animated btile output equals the inline reference' ) or diag( $diff );
$c = slurp( "$apatched->{gen}/game_data.c" );
like( $c, qr/^struct animated_btile_s screen_Other_animated_btiles\[ 1 \] = \{\n\t\{ \.btile_id = \d+, \.btile_pos_id = 1, /m,
    'T-datagen-06-anim: the patched btile (number 1 of Other) has an animated_btile_s record' );
like( slurp( "$apatched->{gen}/features.h" ), qr/^#define BUILD_FEATURE_ANIMATED_BTILES$/m, 'T-datagen-06-anim: ANIMATED_BTILES is enabled' );

# #503: a patched animated btile without all of SEQUENCE, ANIMATION_DELAY and
# SEQUENCE_DELAY fails as in the screen's own block
$t = anim_game();
write_file( $t, 'patches/map/P.gdata', "PATCH_SCREEN NAME=Other\n\tDECORATION NAME=Anim BTILE=Block ROW=12 COL=12 ANIMATION_DELAY=2\nEND_SCREEN\n" );
$r = run_datagen( $t );
isnt( $r->{status}, 0, 'T-datagen-06-anim-incomplete: datagen fails' );
like( $r->{err}, qr/Animated BTILES must define SEQUENCE, ANIMATION_DELAY and SEQUENCE_DELAY/, 'T-datagen-06-anim-incomplete: message' );

# #503 + #501: the 8-bit btile_pos_id limit covers patched btiles; Other has
# Deco (btile 0), the patch adds 255 more and the animated one is number 256;
# with 254 more it is number 255 and builds
for my $case ( [ 255, 1 ], [ 254, 0 ] ) {
    my ( $n, $fails ) = @$case;
    $t = anim_game();
    write_file( $t, 'patches/map/P.gdata', join( '', "PATCH_SCREEN NAME=Other\n",
        map( { sprintf( "\tDECORATION NAME=F%d BTILE=Block ROW=%d COL=%d\n", $_, 8 + int( $_ / 30 ), 1 + $_ % 30 ) } 0 .. $n - 1 ),
        "\tDECORATION NAME=Anim BTILE=Block ROW=20 COL=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still\n",
        "\tDECORATION NAME=Last BTILE=Block ROW=20 COL=2\n", "END_SCREEN\n" ) );
    $r = run_datagen( $t );
    my $num = $n + 1;
    if ( $fails ) {
        isnt( $r->{status}, 0, "T-datagen-06-anim-index: patched animated btile number $num fails" );
        like( $r->{err}, qr/^DECORATION: .*, line 257: Screen 'Other': animated btile 'Anim' is btile number 256 of the screen, but an animated btile must be one of the first 256 \(0\.\.255\)/m,
            "T-datagen-06-anim-index: btile number $num: message" );
    } else {
        is( $r->{status}, 0, "T-datagen-06-anim-index: patched animated btile number $num builds" ) or diag( $r->{err} );
        like( slurp( "$r->{gen}/game_data.c" ), qr/\.btile_pos_id = 255,/, "T-datagen-06-anim-index: btile number $num: index 255 written" );
    }
}

# #507: a HARMFUL btile added only by a PATCH_SCREEN, in a game with no other
# HARMFUL btile, enables HARMFUL_BTILES and HERO_CHECK_TILES_BELOW like one
# written in the screen's own block: same output as the inline reference
# (before #507 the patch path never enabled them, so it never harmed)
my $harmline = 'HARMFUL NAME=Spike BTILE=Block ROW=12 COL=12';
my $hplain = slurp( "$plain->{gen}/features.h" );
unlike( $hplain, qr/^#define BUILD_FEATURE_(HARMFUL_BTILES|HERO_CHECK_TILES_BELOW)$/m,
    'T-datagen-06-harmful: control: the game without the patch enables neither feature' );
$t = three_screens();
write_file( $t, 'patches/map/P.gdata', "PATCH_SCREEN NAME=Other\n\t$harmline\nEND_SCREEN\n" );
my $hpatched = run_ok( 'T-datagen-06-harmful-patched', $t );
$t = three_screens();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', $harmline );
my $hinline = run_ok( 'T-datagen-06-harmful-inline', $t );
$diff = gen_diff( $hinline->{gen}, $hpatched->{gen} );
ok( !defined( $diff ), 'T-datagen-06-harmful: patched HARMFUL btile output equals the inline reference' ) or diag( $diff );
my $hfeat = slurp( "$hpatched->{gen}/features.h" );
like( $hfeat, qr/^#define BUILD_FEATURE_HARMFUL_BTILES$/m, 'T-datagen-06-harmful: HARMFUL_BTILES is enabled' );
like( $hfeat, qr/^#define BUILD_FEATURE_HERO_CHECK_TILES_BELOW$/m, 'T-datagen-06-harmful: HERO_CHECK_TILES_BELOW is enabled' );

# #508: a PATCH_SCREEN's DEFINE and SCREEN_DATA lines are a grid of their
# own, compiled like a screen's and appended after the screen's btiles (before
# #508 they were stored and never compiled, so their btiles were dropped).
# sd_rows( [ row, col, digraph ]... ): the GAME_AREA's 21 SCREEN_DATA lines,
# 30 cells each, with those digraphs placed (row and col from 0)
sub sd_rows {
    my @rows = map { [ ( '  ' ) x 30 ] } 0 .. 20;
    $rows[ $_->[0] ][ $_->[1] ] = $_->[2] for @_;
    return map { 'SCREEN_DATA "' . join( '', @$_ ) . '"' } @rows;
}
sub patch_with {
    my ( $t, @lines ) = @_;
    write_file( $t, 'patches/map/P.gdata', join( '', "PATCH_SCREEN NAME=Other\n", map( { "\t$_\n" } @lines ), "END_SCREEN\n" ) );
}
my $wall = 'DEFINE NAME=Wall DIGRAPH=WW TYPE=OBSTACLE BTILE=Block';
$t = three_screens();
patch_with( $t, $wall, sd_rows( [ 9, 11, 'WW' ] ) );
my $spatched = run_ok( 'T-datagen-06-screendata-patched', $t );
$t = three_screens();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', $wall, sd_rows( [ 9, 11, 'WW' ] ) );
my $sinline = run_ok( 'T-datagen-06-screendata-inline', $t );
$diff = gen_diff( $sinline->{gen}, $spatched->{gen} );
ok( !defined( $diff ), 'T-datagen-06-screendata: patched SCREEN_DATA output equals the inline reference' ) or diag( $diff );
like( slurp( "$spatched->{gen}/game_data.c" ), qr/^\t\/\/ Screen 'Other'\n.*?\.btile_data = \{ 2, screen_Other_btile_pos \}/ms,
    'T-datagen-06-screendata: Other has 2 btiles' );

# #508: on a screen with its own SCREEN_DATA, the patch's grid is compiled
# alone (the screen's is not compiled again) and may use the screen's
# DEFINEs; same output as one grid with both cells, the patch's in a later row
$t = three_screens();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', $wall, sd_rows( [ 3, 11, 'WW' ] ) );
patch_with( $t, sd_rows( [ 9, 11, 'WW' ] ) );
my $s2patched = run_ok( 'T-datagen-06-screendata-both-patched', $t );
$t = three_screens();
add_lines( $t, 'map/Other.gdata', 'END_SCREEN', $wall, sd_rows( [ 3, 11, 'WW' ], [ 9, 11, 'WW' ] ) );
my $s2inline = run_ok( 'T-datagen-06-screendata-both-inline', $t );
$diff = gen_diff( $s2inline->{gen}, $s2patched->{gen} );
ok( !defined( $diff ), 'T-datagen-06-screendata-both: output equals the one-grid reference' ) or diag( $diff );
like( slurp( "$s2patched->{gen}/game_data.c" ), qr/^\t\/\/ Screen 'Other'\n.*?\.btile_data = \{ 3, screen_Other_btile_pos \}/ms,
    'T-datagen-06-screendata-both: Other has 3 btiles' );

# #508 + #507: a HARMFUL btile from a patch's SCREEN_DATA enables
# HARMFUL_BTILES and HERO_CHECK_TILES_BELOW
$t = three_screens();
patch_with( $t, 'DEFINE NAME=Spikes DIGRAPH=SS TYPE=HARMFUL BTILE=Block', sd_rows( [ 9, 11, 'SS' ] ) );
$r = run_ok( 'T-datagen-06-screendata-harmful', $t );
like( slurp( "$r->{gen}/features.h" ), qr/^#define BUILD_FEATURE_HARMFUL_BTILES$/m, 'T-datagen-06-screendata-harmful: HARMFUL_BTILES is enabled' );

# #508: a patch's SCREEN_DATA is checked as a screen's: 20 lines fail
$t = three_screens();
patch_with( $t, $wall, ( sd_rows( [ 9, 11, 'WW' ] ) )[ 0 .. 19 ] );
$r = run_datagen( $t );
isnt( $r->{status}, 0, 'T-datagen-06-screendata-rows: datagen fails' );
like( $r->{err}, qr/^SCREEN: .*P\.gdata, line 1: Screen 'Other': there must be exactly 21 SCREEN_DATA lines$/m, 'T-datagen-06-screendata-rows: message' );

# a SCREEN_DATA line of 58 characters fails, and the message gives the
# width the check uses (2 * 30 columns), not 2 * the 21 rows
$t = three_screens();
my @short = sd_rows( [ 9, 11, 'WW' ] );
$short[ 4 ] =~ s/  "$/"/;
patch_with( $t, $wall, @short );
$r = run_datagen( $t );
isnt( $r->{status}, 0, 'T-datagen-06-screendata-cols: datagen fails' );
like( $r->{err}, qr/^SCREEN: .*P\.gdata, line 1: Screen 'Other': SCREEN_DATA lines must be exactly 60 characters long$/m, 'T-datagen-06-screendata-cols: message' );

done_testing();

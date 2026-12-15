#!/usr/bin/env perl
# T-datagen-20: PATCH_GAME_CONFIG, PATCH_HERO, PATCH_BTILE, PATCH_SPRITE
# (doc/DATAGEN.md "Generalised PATCH directives"; #330)
#
# Each patch file goes in game_data/patches/<section>/, which "make data"
# (and DatagenTest's run_datagen) passes after the regular files.  Patches
# are applied to the base fixture:
#   -game-config   PATCH_GAME_CONFIG with COLOR MODE=MONO: the output equals
#                  that of the line written in GAME_CONFIG itself, and has
#                  GAMEAREA_COLOR_MONO_ATTR; -game-config-early: a
#                  PATCH_GAME_CONFIG read before the GAME_CONFIG fails with
#                  file and line
#   -hero          PATCH_HERO with HSTEP: the output equals that of the hero
#                  written with it
#   -hero-lives    PATCH_HERO with LIVES (#324: a patched LIVES left an
#                  empty HERO_MAX_LIVES define): NUM_LIVES=5 gives
#                  HERO_NUM_LIVES 5 and no HERO_MAX_LIVES (default 255);
#                  MAX_LIVES=9 gives HERO_MAX_LIVES 9; both equal the hero
#                  written with that LIVES line; a MAX_LIVES out of 1..255 and
#                  a NUM_LIVES above MAX_LIVES fail as they do without a patch
#   -btile, -sprite  PATCH_BTILE / PATCH_SPRITE adding a SEQUENCE: datagen
#                  exits 0 and the sequence is in the output; its frame list
#                  must hold its frame (TODO: the patched SEQUENCE is left
#                  uncompiled, a 0-frame sequence, because END_BTILE and
#                  END_SPRITE skip the compile step in a patch)
#   -*-undefined   patching a name that does not exist (for PATCH_HERO, not
#                  the loaded hero's) fails with file and line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp features gen_diff );
use Test::More;

my $GC   = 'game_config/Game.gdata';
my $HERO = 'heroes/Hero.gdata';
my $TODO_COMPILE = '#337: PATCH_BTILE/PATCH_SPRITE: a patched SEQUENCE is not compiled (END_BTILE/END_SPRITE skip it in a patch)';

sub run_ok {
    my ( $name, $t ) = @_;
    my $r = run_datagen( $t );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}
# a base game with patch file patches/<dir>/P.gdata: a comment line, then $body
sub patched_game {
    my ( $dir, $body ) = @_;
    my $t = make_game();
    write_file( $t, "patches/$dir/P.gdata", "// patch\n$body" );
    return $t;
}
sub same_output {
    my ( $name, $want, $got ) = @_;
    my $diff = gen_diff( $want->{gen}, $got->{gen} );
    ok( !defined( $diff ), "$name: patched output equals the unpatched reference" ) or diag( $diff );
}
sub fails_with {
    my ( $name, $t, $re ) = @_;
    my $r = run_datagen( $t );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, $re, "$name: message" );
}

my $plain = run_ok( 'T-datagen-20-plain', make_game() );

######## PATCH_GAME_CONFIG

{
    my $color = 'COLOR MODE=MONO GAMEAREA_ATTR=INK_GREEN';
    my $patched = run_ok( 'T-datagen-20-game-config', patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$color\nEND_GAME_CONFIG\n" ) );
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG', $color );
    same_output( 'T-datagen-20-game-config', run_ok( 'T-datagen-20-game-config (inline)', $t ), $patched );
    ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), 'T-datagen-20-game-config: the patch changes the output' );
    like( slurp( "$patched->{gen}/game_data.h" ), qr/^#define GAMEAREA_COLOR_MONO_ATTR \(INK_GREEN\)$/m,
        'T-datagen-20-game-config: GAMEAREA_COLOR_MONO_ATTR from the patch' );
    ok( ( grep { $_ eq 'GAMEAREA_COLOR_MONO' } @{ features( $patched ) } ), 'T-datagen-20-game-config: GAMEAREA_COLOR_MONO defined' );

    # the patch read before any GAME_CONFIG
    $t = patched_game( 'game_config', "PATCH_GAME_CONFIG\n\t$color\nEND_GAME_CONFIG\n" );
    my $r = run_datagen( $t, files => [ map { "build/game_data/$_" } 'patches/game_config/P.gdata', $GC, 'btiles/Block.gdata',
        'sprites/Hero.gdata', 'map/Main.gdata', $HERO ] );
    isnt( $r->{status}, 0, 'T-datagen-20-game-config-early: datagen fails' );
    like( $r->{err}, qr{PATCH_GAME_CONFIG: build/game_data/patches/game_config/P\.gdata, line 2: GAME_CONFIG has not been loaded yet},
        'T-datagen-20-game-config-early: message names the file and line' );
}

######## PATCH_HERO

{
    my $patched = run_ok( 'T-datagen-20-hero', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tHSTEP 2\nEND_HERO\n" ) );
    my $t = make_game();
    edit_file( $t, $HERO, qr/^\tHSTEP\t\t1$/m, "\tHSTEP\t\t2" );
    same_output( 'T-datagen-20-hero', run_ok( 'T-datagen-20-hero (inline)', $t ), $patched );
    ok( defined( gen_diff( $plain->{gen}, $patched->{gen} ) ), 'T-datagen-20-hero: the patch changes the output' );
}

# [ LIVES arguments, HERO_NUM_LIVES, HERO_MAX_LIVES (undef: no define) ]
for my $row ( [ 'NUM_LIVES=5 BTILE=Block', 5, undef ], [ 'NUM_LIVES=5 MAX_LIVES=9 BTILE=Block', 5, 9 ] ) {
    my ( $lives, $num, $max ) = @$row;
    my $name = "T-datagen-20-hero-lives ($lives)";
    my $patched = run_ok( $name, patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES $lives\nEND_HERO\n" ) );
    my $t = make_game();
    edit_file( $t, $HERO, qr/^\tLIVES\t.*$/m, "\tLIVES\t\t$lives" );
    same_output( $name, run_ok( "$name (inline)", $t ), $patched );
    my $h = slurp( "$patched->{gen}/game_data.h" );
    like( $h, qr/^#define\tHERO_NUM_LIVES\t+$num$/m, "$name: HERO_NUM_LIVES $num" );
    my @max = $h =~ /^#define\s+HERO_MAX_LIVES\b(.*)$/mg;
    is_deeply( [ map { s/^\s+//r } @max ], [ defined $max ? $max : () ],
        "$name: " . ( defined $max ? "HERO_MAX_LIVES $max" : 'no HERO_MAX_LIVES define (default 255), not an empty one' ) );
}

fails_with( 'T-datagen-20-hero-lives-max', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES NUM_LIVES=3 MAX_LIVES=0 BTILE=Block\nEND_HERO\n" ),
    qr/HERO: LIVES MAX_LIVES must be a number in 1\.\.255, not '0'/ );
fails_with( 'T-datagen-20-hero-lives-num', patched_game( 'heroes', "PATCH_HERO NAME=Hero\n\tLIVES NUM_LIVES=10 MAX_LIVES=9 BTILE=Block\nEND_HERO\n" ),
    qr/HERO: LIVES NUM_LIVES must be a number not above MAX_LIVES \(9\), not '10'/ );
fails_with( 'T-datagen-20-hero-undefined', patched_game( 'heroes', "PATCH_HERO NAME=Nope\n\tHSTEP 2\nEND_HERO\n" ),
    qr{PATCH_HERO: build/game_data/patches/heroes/P\.gdata, line 2: 'Nope' is not the name of the loaded HERO \(loaded: 'Hero'\)} );

######## PATCH_BTILE

{
    my $t = patched_game( 'btiles', "PATCH_BTILE NAME=Block\n\tSEQUENCE NAME=Still FRAMES=0\nEND_BTILE\n" );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN',
        'DECORATION NAME=Anim BTILE=Block ROW=8 COL=8 ANIMATION_DELAY=2 SEQUENCE_DELAY=2 SEQUENCE=Still' );
    my $patched = run_ok( 'T-datagen-20-btile', $t );
    my $c = slurp( "$patched->{gen}/game_data.c" );
    like( $c, qr/\bbtile_Block_sequence_Still_frame_numbers\b/, 'T-datagen-20-btile: the patched sequence is in the output' );
    TODO: {
        local $TODO = $TODO_COMPILE;
        ok( $c =~ /^uint8_t btile_Block_sequence_Still_frame_numbers\[ 1 \] = \{ 0 \};$/m,
            'T-datagen-20-btile: the patched sequence holds its frame' )
            or diag( $c =~ /^(.*btile_Block_sequence_Still_frame_numbers.*)$/m );
    }
}
fails_with( 'T-datagen-20-btile-undefined', patched_game( 'btiles', "PATCH_BTILE NAME=Nope\n\tSEQUENCE NAME=Still FRAMES=0\nEND_BTILE\n" ),
    qr{PATCH_BTILE: build/game_data/patches/btiles/P\.gdata, line 2: 'Nope' is not the name of an existing BTILE} );

######## PATCH_SPRITE

{
    my $patched = run_ok( 'T-datagen-20-sprite', patched_game( 'sprites', "PATCH_SPRITE NAME=Hero\n\tSEQUENCE NAME=Other FRAMES=0\nEND_SPRITE\n" ) );
    my $c = slurp( "$patched->{gen}/game_data.c" );
    like( $c, qr/\bsprite_Hero_sequence_Other\b/, 'T-datagen-20-sprite: the patched sequence is in the output' );
    TODO: {
        local $TODO = $TODO_COMPILE;
        ok( $c =~ /^uint8_t sprite_Hero_sequence_Other\[1\] = \{ 0 \};$/m, 'T-datagen-20-sprite: the patched sequence holds its frame' )
            or diag( $c =~ /^(uint8_t sprite_Hero_sequence_Other.*)$/m );
    }
}
fails_with( 'T-datagen-20-sprite-undefined', patched_game( 'sprites', "PATCH_SPRITE NAME=Nope\n\tSEQUENCE NAME=Other FRAMES=0\nEND_SPRITE\n" ),
    qr{PATCH_SPRITE: build/game_data/patches/sprites/P\.gdata, line 2: 'Nope' is not the name of an existing SPRITE} );

done_testing();

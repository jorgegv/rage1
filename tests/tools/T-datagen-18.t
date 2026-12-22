#!/usr/bin/env perl
# T-datagen-18: JSP sprite limit (doc/testing/TEST-PLAN.md §5.1, D-133, #303, #313)
#
# datagen sizes the JSP sprite pool, GFX_JSP_MAX_SPRITES, as the most enemies
# on one screen + the hero + MAX_BULLETS, and the JSP build makes JSP's
# sprite registry exactly that size (Makefile.common compiles with
# -DJSP_SPRITE_REGISTRY_SIZE=GFX_JSP_MAX_SPRITES, #313). The registry count
# is 8-bit (external/jsp/include/jsp.h accepts 1..255), so datagen must stop
# a JSP game that needs more than 255 sprites, with a message naming the
# count, its parts and the limit.
#
#   -ok        17 sprites (12 enemies + hero + 4 bullets), more than JSP's
#              default registry of 16: datagen exits 0 and
#              GFX_JSP_MAX_SPRITES is 17
#   -255       255 sprites (250 enemies + hero + 4 bullets): datagen exits 0
#              and GFX_JSP_MAX_SPRITES is 255
#   (fail)     256 sprites (251 enemies + hero + 4 bullets, and 254 enemies
#              + hero + 1 bullet): datagen fails with the message (255
#              enemies on one screen need 256 asset states, which datagen
#              rejects first since #504, so a game without a weapon cannot
#              reach 256 sprites)
#   -sp1       a 17-sprite game with SPRITE_ENGINE SP1 is accepted and
#              has no GFX_JSP_MAX_SPRITES

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines slurp );
use Test::More;

my $enemy = 'SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1';

# a game with $engine, $enemies enemies on screen Main and $bullets bullets (0: no weapon)
sub run_game {
    my ( $engine, $enemies, $bullets ) = @_;
    my $t = make_game();
    add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', "SPRITE_ENGINE $engine" );
    add_lines( $t, 'heroes/Hero.gdata', 'END_HERO', "BULLET SPRITE=Hero DX=1 DY=1 DELAY=0 MAX_BULLETS=$bullets RELOAD_DELAY=1" )
        if $bullets;
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', map { "ENEMY NAME=E$_ $enemy" } 1 .. $enemies );
    return run_datagen( $t );
}

for my $case ( [ 'ok', 12, 4, 17 ], [ '255', 250, 4, 255 ] ) {
    my ( $id, $enemies, $bullets, $n ) = @$case;
    my $res = run_game( 'JSP', $enemies, $bullets );
    is( $res->{status}, 0, "T-datagen-18-$id: JSP, $n sprites: datagen exits 0" ) or diag( $res->{err} );
    like( slurp( "$res->{gen}/game_data.h" ), qr/^#define GFX_JSP_MAX_SPRITES\s+$n$/m,
        "T-datagen-18-$id: JSP, $n sprites: GFX_JSP_MAX_SPRITES is $n" );
}

for my $case ( [ 251, 4 ], [ 254, 1 ] ) {
    my ( $enemies, $bullets ) = @$case;
    my $res = run_game( 'JSP', $enemies, $bullets );
    isnt( $res->{status}, 0, "T-datagen-18: JSP, $enemies enemies, hero, $bullets bullets: datagen fails" );
    like( $res->{err}, qr/^SPRITE_ENGINE JSP: the game needs 256 sprites \(GFX_JSP_MAX_SPRITES: $enemies enemies on screen 'Main', 1 hero, $bullets bullets\) but JSP draws at most 255 \(JSP_SPRITE_REGISTRY_SIZE\)$/m,
        "T-datagen-18: JSP, $enemies enemies, hero, $bullets bullets: the message names the count, its parts and the limit" ) or diag( $res->{err} );
}

{
    my $res = run_game( 'SP1', 12, 4 );
    is( $res->{status}, 0, 'T-datagen-18-sp1: SP1, 17 sprites: datagen exits 0' ) or diag( $res->{err} );
    unlike( slurp( "$res->{gen}/game_data.h" ), qr/GFX_JSP_MAX_SPRITES/,
        'T-datagen-18-sp1: SP1, 17 sprites: no GFX_JSP_MAX_SPRITES' );
}

done_testing();

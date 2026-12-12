#!/usr/bin/env perl
# T-datagen-18: JSP sprite limit (doc/testing/TEST-PLAN.md §5.1, D-133, #303)
#
# JSP composites at most JSP_SPRITE_REGISTRY_SIZE (16, external/jsp/include/jsp.h)
# sprites: jsp_register_sprite() drops a sprite past it, which is then never
# drawn. datagen sizes the JSP sprite pool, GFX_JSP_MAX_SPRITES, as the most
# enemies on one screen + the hero + MAX_BULLETS, and must stop a JSP game
# whose pool is larger than 16, with a message naming the count, its parts
# and the limit.
#
#   -ok        16 sprites (11 enemies + hero + 4 bullets): datagen exits 0
#              and GFX_JSP_MAX_SPRITES is 16
#   (fail)     17 sprites (12 enemies + hero + 4 bullets, and 16 enemies +
#              hero without a weapon): datagen fails with the message
#   -sp1       the same 17-sprite game with SPRITE_ENGINE SP1 is accepted
#              (SP1 allocates sprites from the heap and has no such limit)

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

{
    my $res = run_game( 'JSP', 11, 4 );
    is( $res->{status}, 0, 'T-datagen-18-ok: JSP, 16 sprites: datagen exits 0' ) or diag( $res->{err} );
    like( slurp( "$res->{gen}/game_data.h" ), qr/^#define GFX_JSP_MAX_SPRITES\s+16$/m,
        'T-datagen-18-ok: JSP, 16 sprites: GFX_JSP_MAX_SPRITES is 16' );
}

for my $case ( [ 12, 4 ], [ 16, 0 ] ) {
    my ( $enemies, $bullets ) = @$case;
    my $res = run_game( 'JSP', $enemies, $bullets );
    isnt( $res->{status}, 0, "T-datagen-18: JSP, $enemies enemies, hero, $bullets bullets: datagen fails" );
    like( $res->{err}, qr/^SPRITE_ENGINE JSP: the game needs 17 sprites \(GFX_JSP_MAX_SPRITES: $enemies enemies on screen 'Main', 1 hero, $bullets bullets\) but JSP draws at most 16 \(JSP_SPRITE_REGISTRY_SIZE\)$/m,
        "T-datagen-18: JSP, $enemies enemies, hero, $bullets bullets: the message names the count, its parts and the limit" ) or diag( $res->{err} );
}

{
    my $res = run_game( 'SP1', 12, 4 );
    is( $res->{status}, 0, 'T-datagen-18-sp1: SP1, 17 sprites: datagen exits 0' ) or diag( $res->{err} );
}

done_testing();

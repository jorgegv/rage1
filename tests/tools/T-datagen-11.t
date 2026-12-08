#!/usr/bin/env perl
# T-datagen-11: SOUND defines; crumb action placement (doc/testing/TEST-PLAN.md §5.1)
#
#   -sound    every SOUND <KEY>=<value> (the 7 events of doc/DATAGEN.md, over
#             two SOUND lines, numbers and beeper symbols) gives exactly one
#             "#define SOUND_<KEY> <value>" and there are no other SOUND_
#             defines; they come in key order (D-02, fixed in #217: they
#             followed Perl's hash order)
#   -crumb-home  a 128K crumb type with ACTION_FUNCTION and no CODESET keeps its
#             action in the home bank: home prototype, no codeset sources
#   -crumb-codeset  the same with CODESET=0 places the action in codeset 0:
#             it is in codeset 0's function table and CODESETS is enabled —
#             XFAIL D-33 ('0' is false in Perl, so it is treated as home)

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file slurp features gen_files );
use Test::More;

my $GC = 'game_config/Game.gdata';

# SOUND
{
    my %sounds = ( ENEMY_KILLED => 'BEEPFX_HIT_3', BULLET_SHOT => 9, HERO_DIED => 7, ITEM_GRABBED => 'BEEPFX_JUMP_2',
        CONTROLLER_SELECTED => 5, GAME_WON => 6, GAME_OVER => 10 );
    my @keys = sort keys %sounds;
    my $t = make_game();
    add_lines( $t, $GC, 'END_GAME_CONFIG',
        'SOUND ' . join( ' ', map { "$_=$sounds{ $_ }" } @keys[ 0 .. 3 ] ),
        'SOUND ' . join( ' ', map { "$_=$sounds{ $_ }" } @keys[ 4 .. $#keys ] ) );
    my $res = run_datagen( $t );
    is( $res->{status}, 0, 'SOUND: datagen exits 0' ) or diag( $res->{err} );
    my @order = grep { /^#define SOUND_/ } split( /\n/, slurp( "$res->{gen}/game_data.h" ) );
    my @defs = sort @order;
    is_deeply( \@defs, [ map { "#define SOUND_$_ $sounds{ $_ }" } @keys ], 'T-datagen-11-sound: one #define SOUND_<KEY> <value> per key' );
    is_deeply( \@order, \@defs, 'T-datagen-11-sound: the defines are in key order (D-02)' );
}

# crumb type with an action function, in a 128K game
sub crumb_game {
    my $codeset = shift;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'CRUMB_TYPE NAME=Pill BTILE=Block ACTION_FUNCTION=pill_grabbed' . ( defined $codeset ? " CODESET=$codeset" : '' ) );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'CRUMB NAME=C1 TYPE=Pill ROW=8 COL=8' );
    my $res = run_datagen( $t );
    is( $res->{status}, 0, 'crumb CODESET=' . ( $codeset // 'none' ) . ': datagen exits 0' ) or diag( $res->{err} );
    return $res;
}

{
    my $res = crumb_game( undef );
    like( slurp( "$res->{gen}/game_data.h" ), qr/^extern void pill_grabbed\(\s+struct crumb_info_s \*c \);$/m,
        'T-datagen-11-crumb-home: home prototype for the action' );
    is_deeply( [ grep { m{^codesets/} } @{ gen_files( $res->{gen} ) } ], [], 'T-datagen-11-crumb-home: no codeset sources' );
}

{
    my $res = crumb_game( 0 );
    my $f = "$res->{gen}/codesets/codeset_0.src/main.c";
    my $cs = -f $f ? slurp( $f ) : '';
    TODO: {
        local $TODO = "D-33: CRUMB_TYPE CODESET=0 is treated as home";
        like( $cs, qr/^codeset_function_t codeset_functions\[ \d+ \] = \{\n(?:\t&\w+,\n)*\t&pill_grabbed,$/m,
            'T-datagen-11-crumb-codeset: the action is in codeset 0\'s function table' );
        ok( ( grep { $_ eq 'CODESETS' } @{ features( $res ) } ), 'T-datagen-11-crumb-codeset: CODESETS feature enabled' );
    }
}

done_testing();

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
#   -crumb-codeset  the same with CODESET=0 places the action in codeset 0
#             (D-33, fixed in #248: '0' was false in Perl, so it went home):
#             it is in codeset 0's function table, declared there with its
#             crumb_info_s argument, CODESETS is enabled, and the home crumb
#             types table calls a home stub that pages bank 6 (codeset 0) in
#             and passes the crumb type pointer on; the action keeps its
#             game_data.h prototype
#   -crumb-codeset-48  in a 48K game CODESET is ignored: the home table
#             names the action itself, no stub, no CODESETS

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

# crumb type with an action function, in a 128K game (or a 48K one)
sub crumb_game {
    my ( $codeset, $target ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" ) if ( $target // 128 ) == 128;
    add_lines( $t, $GC, 'END_GAME_CONFIG', 'CRUMB_TYPE NAME=Pill BTILE=Block ACTION_FUNCTION=pill_grabbed' . ( defined $codeset ? " CODESET=$codeset" : '' ) );
    add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'CRUMB NAME=C1 TYPE=Pill ROW=8 COL=8' );
    my $res = run_datagen( $t );
    is( $res->{status}, 0, 'crumb CODESET=' . ( $codeset // 'none' ) . ' (' . ( $target // 128 ) . 'K): datagen exits 0' ) or diag( $res->{err} );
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
    like( $cs, qr/^codeset_function_t codeset_functions\[ \d+ \] = \{\n(?:\t.*&\w+,\n)*\t\( codeset_function_t \) &pill_grabbed,$/m,
        'T-datagen-11-crumb-codeset: the action is in codeset 0\'s function table' );
    like( $cs, qr/^extern void pill_grabbed\( struct crumb_info_s \*c \);$/m,
        'T-datagen-11-crumb-codeset: codeset 0 declares the action with its crumb_info_s argument' );
    ok( ( grep { $_ eq 'CODESETS' } @{ features( $res ) } ), 'T-datagen-11-crumb-codeset: CODESETS feature enabled' );
    my $c = slurp( "$res->{gen}/game_data.c" );
    like( $c, qr/^\t\{ \.btile_num = BTILE_ID_BLOCK, \.counter = 0, \.do_action = codeset_crumb_action_pill_grabbed, /m,
        'T-datagen-11-crumb-codeset: the home crumb types table calls the home stub' );
    my $stub = <<'EOF_STUB';
void codeset_crumb_action_pill_grabbed( struct crumb_info_s *c ) {
    uint8_t previous_memory_bank = memory_switch_bank( 6 );
    ( ( void (*)( struct crumb_info_s * ) ) codeset_assets->functions[ 0 ] )( c );
    memory_switch_bank( previous_memory_bank );
}
EOF_STUB
    ok( index( $c, $stub ) >= 0,
        'T-datagen-11-crumb-codeset: the stub pages bank 6 in, calls function 0 of codeset 0 with the crumb type, pages back' );
    like( slurp( "$res->{gen}/game_data.h" ), qr/^extern void pill_grabbed\(\s+struct crumb_info_s \*c \);$/m,
        'T-datagen-11-crumb-codeset: game_data.h keeps the action prototype' );
}

{
    my $res = crumb_game( 0, 48 );
    my $c = slurp( "$res->{gen}/game_data.c" );
    like( $c, qr/\.do_action = pill_grabbed, /, 'T-datagen-11-crumb-codeset-48: the home table names the action' );
    unlike( $c, qr/codeset_crumb_action_/, 'T-datagen-11-crumb-codeset-48: no home stub' );
    ok( !( grep { $_ eq 'CODESETS' } @{ features( $res ) } ), 'T-datagen-11-crumb-codeset-48: CODESETS not enabled' );
}

done_testing();

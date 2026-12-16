#!/usr/bin/env perl
# T-datagen-21: CPC_MODE, the CPC video mode of a game, and datagen -p cpc464
# (doc/DATAGEN.md; #342, #346)
#
# The base fixture says ZX_TARGET 48; the CPC cases replace it with PLATFORM
# cpc464:
#   -mode-default   a CPC game without CPC_MODE defines CPC_MODE_1_MONO
#   -mode-1mono     CPC_MODE 1_MONO gives the same output as no CPC_MODE
#   -mode-bad       a CPC_MODE other than 1_MONO and 1 (T-datagen-24) fails
#                   with file and line
#   -mode-zx        CPC_MODE on a ZX game changes nothing
#   -mono-cells     a CPC 1_MONO game has the ZX game's output but for
#                   features.h: the same 1 bpp BTile and sprite cells (#343)
#   -forced         -p cpc464 builds a PLATFORM zx48 game as if it said
#                   PLATFORM cpc464 (#346)
#   -forced-bad     -p cpc464 fails on a game with ZX_TARGET, not PLATFORM

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game, for CPC 464 if $cpc, with @lines added to its GAME_CONFIG
sub game {
    my ( $cpc, @lines ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tcpc464" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return $t;
}
sub run_ok {
    my ( $name, $t, %opt ) = @_;
    my $r = run_datagen( $t, %opt );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}

my $cpc = run_ok( 'T-datagen-21-mode-default', game( 1 ) );

{
    my $name = 'T-datagen-21-forced';
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tzx48" );
    my $r = run_ok( $name, $t, platform => 'cpc464' );
    my $diff = gen_diff( $cpc->{gen}, $r->{gen} );
    ok( !defined( $diff ), "$name: same output as PLATFORM cpc464" ) or diag( $diff );
}

{
    my $r = run_datagen( game( 0 ), platform => 'cpc464' );
    isnt( $r->{status}, 0, 'T-datagen-21-forced-bad: -p cpc464 on a ZX_TARGET game fails' );
    like( $r->{err}, qr{-p cpc464: the game must declare its platform with PLATFORM},
        'T-datagen-21-forced-bad: message says why' );
}
ok( scalar( grep { $_ eq 'CPC_MODE_1_MONO' } @{ features( $cpc ) } ),
    'T-datagen-21-mode-default: features.h defines CPC_MODE_1_MONO' );

{
    my $name = 'T-datagen-21-mode-1mono';
    my $r = run_ok( $name, game( 1, 'CPC_MODE 1_MONO' ) );
    my $diff = gen_diff( $cpc->{gen}, $r->{gen} );
    ok( !defined( $diff ), "$name: same output as no CPC_MODE" ) or diag( $diff );
}

{
    my $r = run_datagen( game( 1, 'CPC_MODE 2' ) );
    isnt( $r->{status}, 0, 'T-datagen-21-mode-bad: CPC_MODE 2 fails' );
    like( $r->{err}, qr{CPC_MODE: build/game_data/game_config/Game\.gdata, line \d+: CPC_MODE must be 1_MONO or 1},
        'T-datagen-21-mode-bad: message names the file and line' );
}

{
    my $name = 'T-datagen-21-mode-zx';
    my $zx   = run_ok( "$name (no CPC_MODE)", game( 0 ) );
    my $mode = run_ok( "$name (CPC_MODE 1_MONO)", game( 0, 'CPC_MODE 1_MONO' ) );
    my $diff = gen_diff( $zx->{gen}, $mode->{gen} );
    ok( !defined( $diff ), "$name: same output as no CPC_MODE" ) or diag( $diff );

    $name = 'T-datagen-21-mono-cells';
    unlink( "$zx->{gen}/features.h", "$cpc->{gen}/features.h" ) == 2 or die "unlink features.h: $!\n";
    $diff = gen_diff( $zx->{gen}, $cpc->{gen} );
    ok( !defined( $diff ), "$name: same output as the ZX game but for features.h" ) or diag( $diff );
}

done_testing();

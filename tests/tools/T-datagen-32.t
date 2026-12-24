#!/usr/bin/env perl
# T-datagen-32: CPC_FAST_SPRITES (#521), JSP's drawing in one go of the
# sprites that touch nothing (doc/testing/TEST-PLAN.md §5.1)
#
#   -on       1 in CPC_MODE 1_MONO adds the feature CPC_FAST_SPRITES on cpc464
#             and cpc6128, with and without a CPC_PALETTE, and changes nothing
#             else
#   -default  0 gives the output of a game without CPC_FAST_SPRITES, in
#             CPC_MODE 1_MONO and in another one
#   -mode     1 in any other CPC_MODE, or with none, fails with file and line,
#             also with CPC_MODE after it
#   -zx       ZX ignores it
#   -bad      any other value fails with file and line

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file features gen_diff );
use Test::More;

my $GC = 'game_config/Game.gdata';

# the base game for $platform (zx48, cpc464 or cpc6128) with @lines added to
# its GAME_CONFIG, the first one at line 8 on a CPC
sub run_game {
    my ( $platform, @lines ) = @_;
    my $t = make_game();
    my $cpc = $platform =~ /^cpc/;
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\t$platform\n\tGFX_BACKEND\tJSP" ) if $cpc;
    add_lines( $t, $GC, 'END_GAME_CONFIG', @lines ) if @lines;
    return run_datagen( $t, $cpc ? ( platform => $platform ) : () );
}
sub ok_run {
    my ( $name, @args ) = @_;
    my $r = run_game( @args );
    is( $r->{status}, 0, "$name: datagen exits 0" ) or diag( $r->{err} );
    return $r;
}

for my $platform ( qw( cpc464 cpc6128 ) ) {
    for my $config ( [ 'CPC_MODE 1_MONO' ], [ 'CPC_MODE 1_MONO', 'CPC_PALETTE 0,20,26,6' ] ) {
        my $name = "$platform, " . join( ', ', @$config );
        my $ref = ok_run( "T-datagen-32 ($name)", $platform, @$config );
        ok( !( grep { $_ eq 'CPC_FAST_SPRITES' } @{ features( $ref ) } ), "T-datagen-32-default ($name): no feature" );

        my $off = ok_run( "T-datagen-32-default ($name)", $platform, @$config, 'CPC_FAST_SPRITES 0' );
        is( gen_diff( $ref->{gen}, $off->{gen} ), undef, "T-datagen-32-default ($name): 0 is the same output as without it" );

        my $on = ok_run( "T-datagen-32-on ($name)", $platform, @$config, 'CPC_FAST_SPRITES 1' );
        is_deeply( [ sort @{ features( $on ) } ], [ sort @{ features( $ref ) }, 'CPC_FAST_SPRITES' ],
            "T-datagen-32-on ($name): one feature more, CPC_FAST_SPRITES" );
        unlink( "$_->{gen}/features.h" ) for ( $ref, $on );
        is( gen_diff( $ref->{gen}, $on->{gen} ), undef, "T-datagen-32-on ($name): the other files are the same" );
    }
}

{
    my $ref = ok_run( 'T-datagen-32 (CPC_MODE 1)', 'cpc464', 'CPC_MODE 1' );
    my $off = ok_run( 'T-datagen-32-default (CPC_MODE 1)', 'cpc464', 'CPC_MODE 1', 'CPC_FAST_SPRITES 0' );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, 'T-datagen-32-default (CPC_MODE 1): 0 is the same output as without it' );
}

for my $mode ( undef, qw( 1 1_IMASK 2 0 0_IMASK ) ) {
    my $name = 'T-datagen-32-mode (' . ( $mode // 'none' ) . ')';
    my $r = run_game( 'cpc464', 'CPC_FAST_SPRITES 1', defined( $mode ) ? "CPC_MODE $mode" : () );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    my $m = $mode // '1';
    like( $r->{err}, qr{^CPC_FAST_SPRITES: .*\Q$GC\E, line 8: it needs CPC_MODE 1_MONO, and the game is in CPC_MODE $m$}m, "$name: names the file and line" );
}

{
    my $ref = ok_run( 'T-datagen-32 (ZX)', 'zx48' );
    my $on = ok_run( 'T-datagen-32-zx', 'zx48', 'CPC_FAST_SPRITES 1' );
    is( gen_diff( $ref->{gen}, $on->{gen} ), undef, 'T-datagen-32-zx: the same output as without it' );
}

for my $value ( qw( 2 YES 01 ) ) {
    my $r = run_game( 'cpc464', "CPC_FAST_SPRITES $value", 'CPC_MODE 1_MONO' );
    isnt( $r->{status}, 0, "T-datagen-32-bad ($value): datagen fails" );
    like( $r->{err}, qr{^CPC_FAST_SPRITES: .*\Q$GC\E, line 8: CPC_FAST_SPRITES must be 0 or 1$}m, "T-datagen-32-bad ($value): names the file and line" );
}

done_testing();

#!/usr/bin/env perl
# T-datagen-34: CPC_SPRITE_SECOND_PEN, a second pen for the sprites
# (doc/testing/TEST-PLAN.md §5.1)
#
#   -on       1 in CPC_MODE 1_MONO with a CPC_PALETTE adds the feature
#             CPC_SPRITE_SECOND_PEN on cpc464 and cpc6128, and changes nothing
#             else
#   -default  0 gives the output of a game without it, with and without a
#             CPC_PALETTE
#   -mode     1 in any other CPC_MODE, with none or without a CPC_PALETTE fails
#             with file and line, also with CPC_MODE after it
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

my $PALETTE = 'CPC_PALETTE 0,20,26,6';

for my $platform ( qw( cpc464 cpc6128 ) ) {
    my @config = ( 'CPC_MODE 1_MONO', $PALETTE );
    my $ref = ok_run( "T-datagen-34 ($platform)", $platform, @config );
    ok( !( grep { $_ eq 'CPC_SPRITE_SECOND_PEN' } @{ features( $ref ) } ), "T-datagen-34-default ($platform): no feature" );

    my $off = ok_run( "T-datagen-34-default ($platform)", $platform, @config, 'CPC_SPRITE_SECOND_PEN 0' );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, "T-datagen-34-default ($platform): 0 is the same output as without it" );

    my $on = ok_run( "T-datagen-34-on ($platform)", $platform, @config, 'CPC_SPRITE_SECOND_PEN 1' );
    is_deeply( [ sort @{ features( $on ) } ], [ sort @{ features( $ref ) }, 'CPC_SPRITE_SECOND_PEN' ],
        "T-datagen-34-on ($platform): one feature more, CPC_SPRITE_SECOND_PEN" );
    unlink( "$_->{gen}/features.h" ) for ( $ref, $on );
    is( gen_diff( $ref->{gen}, $on->{gen} ), undef, "T-datagen-34-on ($platform): the other files are the same" );
}

{
    my $ref = ok_run( 'T-datagen-34 (no palette)', 'cpc464', 'CPC_MODE 1_MONO' );
    my $off = ok_run( 'T-datagen-34-default (no palette)', 'cpc464', 'CPC_MODE 1_MONO', 'CPC_SPRITE_SECOND_PEN 0' );
    is( gen_diff( $ref->{gen}, $off->{gen} ), undef, 'T-datagen-34-default (no palette): 0 is the same output as without it' );
}

for my $c ( [ 'none' ], [ '1_MONO, no palette', 'CPC_MODE 1_MONO' ], [ '1', 'CPC_MODE 1', $PALETTE ], [ '1_IMASK', 'CPC_MODE 1_IMASK', $PALETTE ],
        [ '2', 'CPC_MODE 2' ], [ '0', 'CPC_MODE 0' ], [ '0_IMASK', 'CPC_MODE 0_IMASK' ] ) {
    my ( $mode, @config ) = @$c;
    my $name = "T-datagen-34-mode ($mode)";
    my $r = run_game( 'cpc464', 'CPC_SPRITE_SECOND_PEN 1', @config );
    isnt( $r->{status}, 0, "$name: datagen fails" );
    like( $r->{err}, qr{^CPC_SPRITE_SECOND_PEN: .*\Q$GC\E, line 8: it needs CPC_MODE 1_MONO and a CPC_PALETTE$}m, "$name: names the file and line" );
}

{
    my $ref = ok_run( 'T-datagen-34 (ZX)', 'zx48' );
    my $on = ok_run( 'T-datagen-34-zx', 'zx48', 'CPC_SPRITE_SECOND_PEN 1' );
    is( gen_diff( $ref->{gen}, $on->{gen} ), undef, 'T-datagen-34-zx: the same output as without it' );
}

for my $value ( qw( 2 YES 01 ) ) {
    my $r = run_game( 'cpc464', "CPC_SPRITE_SECOND_PEN $value", 'CPC_MODE 1_MONO' );
    isnt( $r->{status}, 0, "T-datagen-34-bad ($value): datagen fails" );
    like( $r->{err}, qr{^CPC_SPRITE_SECOND_PEN: .*\Q$GC\E, line 8: CPC_SPRITE_SECOND_PEN must be 0 or 1$}m, "T-datagen-34-bad ($value): names the file and line" );
}

done_testing();

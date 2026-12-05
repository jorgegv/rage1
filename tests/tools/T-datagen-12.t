#!/usr/bin/env perl
# T-datagen-12: compressed SUB on 48K (doc/testing/TEST-PLAN.md §5.1)
#
# A 48K game with a SINGLE_USE_BLOB that has COMPRESS=1 (LOAD_ADDRESS 0xC000,
# which 48K allows, and a different ORG_ADDRESS, as COMPRESS=1 requires) must
# be rejected by datagen with a message naming the SUB and COMPRESS: XFAIL
# D-17 (datagen accepts it; loadertool then writes an empty "ld de," operand
# and the asm loader fails to assemble).  The plan also allows supporting it
# end to end instead; that needs a build and would replace this test.
#
#   -controls the same SUB without COMPRESS on 48K, and with COMPRESS=1 on
#             128K, are accepted

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file );
use Test::More;

my $GC  = 'game_config/Game.gdata';
my $sub = 'SINGLE_USE_BLOB NAME=packed LOAD_ADDRESS=0xC000 ORG_ADDRESS=0xD000';

sub run_sub {
    my ( $zx128, $line ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" ) if $zx128;
    add_lines( $t, $GC, 'END_GAME_CONFIG', $line );
    return run_datagen( $t );
}

my $res = run_sub( 0, "$sub COMPRESS=0" );
is( $res->{status}, 0, 'T-datagen-12-controls: 48K SUB with COMPRESS=0 accepted' ) or diag( $res->{err} );
$res = run_sub( 1, "$sub COMPRESS=1" );
is( $res->{status}, 0, 'T-datagen-12-controls: 128K SUB with COMPRESS=1 accepted' ) or diag( $res->{err} );

$res = run_sub( 0, "$sub COMPRESS=1" );
TODO: {
    local $TODO = 'D-17: a 48K SUB with COMPRESS=1 is accepted by datagen';
    isnt( $res->{status}, 0, 'T-datagen-12: 48K SUB with COMPRESS=1: datagen fails' );
    like( $res->{err}, qr/SINGLE_USE_BLOB.*\bpacked\b.*COMPRESS/, 'T-datagen-12: the message names the SUB and COMPRESS' );
}

done_testing();

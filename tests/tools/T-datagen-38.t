#!/usr/bin/env perl
# T-datagen-38: BIN_TARGET (#532), the files that a build makes
# (doc/design/BIN-TARGETS.md; doc/testing/TEST-PLAN.md §5.1)
#
#   -valid   the targets of each platform are in generated/bin_targets, once each,
#            in lower case, whatever the case and the blanks; nothing else changes
#   -none    a game without BIN_TARGET has no such file
#   -patch   the last one wins, also in PATCH_GAME_CONFIG, and only that one is
#            checked
#   -forced  it is checked for the platform that is built, not the game's
#   -bad     a target that is not of the platform is an error that names it, where
#            it is, the platform and its targets
#   -empty   no targets, or one missing between commas, is an error

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file write_file slurp gen_diff );
use Test::More;

my $GC    = 'game_config/Game.gdata';
my $PATCH = 'patches/game_config/overlay.gdata';

my %TARGETS = ( zx48 => [ qw( tap nex ) ], zx128 => [ qw( tap p3dsk vtdsk nex ) ], cpc464 => [ qw( cdt dsk ) ], cpc6128 => [ qw( dsk cdt ) ] );

# a PLATFORM <platform> game with <lines> in its GAME_CONFIG and, if given, <patch>
# in a PATCH_GAME_CONFIG, through datagen with <args>
sub run_game {
    my ( $platform, $lines, $patch, @args ) = @_;
    my $t = make_game();
    edit_file( $t, $GC, 'ZX_TARGET\s+48', "PLATFORM\t$platform" );
    add_lines( $t, $GC, 'END_GAME_CONFIG', @$lines ) if @$lines;
    write_file( $t, $PATCH, join( "\n", 'PATCH_GAME_CONFIG', $patch, "END_GAME_CONFIG\n" ) ) if defined $patch;
    return run_datagen( $t, ( $platform =~ /^cpc/ ? ( platform => $platform ) : () ), @args );
}

# what the build reads
sub targets {
    my $r = shift;
    return $r->{err} if $r->{status};
    return -e "$r->{gen}/bin_targets" ? slurp( "$r->{gen}/bin_targets" ) =~ s/\n\z//r : undef;
}

foreach my $platform ( sort keys %TARGETS ) {
    my @t = @{ $TARGETS{ $platform } };
    my $ref = run_game( $platform, [] );
    is( $ref->{status}, 0, "T-datagen-38-none: $platform: datagen exits 0" ) or diag( $ref->{err} );
    is( targets( $ref ), undef, "T-datagen-38-none: $platform: no bin_targets" );
    is( targets( run_game( $platform, [ "BIN_TARGET $_" ] ) ), $_, "T-datagen-38-valid: $platform: $_" ) for @t;
    my $all = run_game( $platform, [ "BIN_TARGET\t" . uc( join( ' ,  ', @t, $t[0] ) ) . '  // all' ] );
    is( targets( $all ), "@t", "T-datagen-38-valid: $platform: all of them" );
    unlink( "$all->{gen}/bin_targets" );
    is( gen_diff( $ref->{gen}, $all->{gen} ), undef, "T-datagen-38-valid: $platform: the other files are the same" );
    foreach my $bad ( ( grep { my $b = $_; !grep { $b eq $_ } @t } qw( tap p3dsk vtdsk nex cdt dsk ) ), 'zip', join( ' ', 'dsk', 'tap' ) ) {
        my $r = run_game( $platform, [ "BIN_TARGET $t[0],$bad" ] );
        isnt( $r->{status}, 0, "T-datagen-38-bad: $platform: '$bad' fails" );
        like( $r->{err}, qr/^BIN_TARGET: .*\Q$GC\E, line \d+: '$bad' is not a target of platform $platform, whose targets are: @{[ join( ', ', @t ) ]} /m,
            "T-datagen-38-bad: $platform: '$bad' is named, with its line, the platform and its targets" );
    }
}

is( targets( run_game( 'zx128', [ 'BIN_TARGET tap,vtdsk', 'BIN_TARGET nex' ] ) ), 'nex', 'T-datagen-38-patch: the last one wins' );
is( targets( run_game( 'zx128', [ 'BIN_TARGET tap,vtdsk' ], 'BIN_TARGET nex,tap' ) ), 'nex tap', 'T-datagen-38-patch: the one of PATCH_GAME_CONFIG wins' );
is( targets( run_game( 'cpc6128', [ 'BIN_TARGET tap' ], 'BIN_TARGET dsk' ) ), 'dsk', 'T-datagen-38-patch: the one of another platform is not checked if a patch has another' );
like( targets( run_game( 'zx48', [ 'BIN_TARGET tap' ], 'BIN_TARGET dsk' ) ), qr/^BIN_TARGET: .*\Q$PATCH\E, line 2: 'dsk' is not a target/m,
    'T-datagen-38-patch: the error names the file of the patch' );

is( targets( run_game( 'zx48', [ 'BIN_TARGET vtdsk' ], undef, platform => 'zx128' ) ), 'vtdsk', 'T-datagen-38-forced: vtdsk in a zx48 game built with -p zx128' );
like( targets( run_game( 'zx128', [ 'BIN_TARGET vtdsk' ], undef, platform => 'zx48' ) ), qr/'vtdsk' is not a target of platform zx48,/, 'T-datagen-38-forced: not in a zx128 game built with -p zx48' );
like( targets( run_game( 'zx128', [ 'BIN_TARGET vtdsk' ], undef, target => 48 ) ), qr/'vtdsk' is not a target of platform zx48,/, 'T-datagen-38-forced: nor with -t 48' );
is( targets( run_game( 'zx48', [ 'BIN_TARGET cdt' ], undef, platform => 'cpc464' ) ), 'cdt', 'T-datagen-38-forced: cdt in a zx48 game built with -p cpc464' );
like( targets( run_game( 'zx48', [ 'BIN_TARGET tap' ], undef, platform => 'cpc464' ) ), qr/'tap' is not a target of platform cpc464,/, 'T-datagen-38-forced: tap is not' );

foreach my $line ( 'BIN_TARGET', 'BIN_TARGET ,', 'BIN_TARGET tap,,nex', 'BIN_TARGET tap,' ) {
    my $r = run_game( 'zx48', [ $line ] );
    isnt( $r->{status}, 0, "T-datagen-38-empty: '$line' fails" );
    like( $r->{err}, qr/^BIN_TARGET: .*\Q$GC\E, line \d+: BIN_TARGET needs one or more targets, separated by commas$/m, "T-datagen-38-empty: '$line' names the file and line" );
}

done_testing();

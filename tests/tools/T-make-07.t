#!/usr/bin/env perl
# T-make-07: Makefile.game copies back the outputs of the build
# (doc/design/USAGE-OVERVIEW.md; #390, #532)
#
# A game outside RAGE1 (the two-line Makefile of make new-game) builds with
# RAGE1's 'make build' and then copies its outputs back: the files of its
# BIN_TARGETs, or of the default one of the platform if it has none.  The RAGE1
# here is a fake: Makefile.game, Makefile.common and etc/ linked from the
# repository, and a Makefile whose 'build' writes the files of all the platforms
# (no .cdt with NOCDT=1), each holding its name and the PLATFORM it was given,
# and leaves what datagen does for Makefile.common's bin-files (no zcc):
#   -default   a game of each platform: its tape image, or its disc on the
#              cpc6128, and no other file
#   -nocdt     a cpc464 game when the build made no .cdt: fails (2cdt is a
#              required tool, #443)
#   -override  a zx48 game with a cpc464 overlay, built with PLATFORM=cpc464:
#              the CPC file, made by a build that was given cpc464
#   -outdir    RAGE1_OUT_DIR=out: the file is copied from <game>/out
#   -debug     make build-debug copies it too
#   -targets   BIN_TARGETs: their files only
#   -log       build.log has all that the build prints, the errors too, and a
#              build that fails is an error in the game, with make build and
#              make build-debug (#541)

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my @FILES = qw( game-zx48.tap game-zx48.nex game-zx128.tap game-zx128.nex game-zx128-vtdsk.dsk game-zx128-p3dsk.dsk
    game-cpc464.cdt game-cpc464.dsk game-cpc6128.cdt game-cpc6128.dsk game.cpc );

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make07-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

sub read_file {
    my $f = shift;
    open( my $fh, '<', $f ) or return undef;
    local $/;
    return scalar( <$fh> );
}

# the fake RAGE1
my $rage1 = "$tmp/rage1";
make_path( "$rage1/etc" );
symlink( "$root/Makefile.game", "$rage1/Makefile.game" ) or die "symlink: $!\n";
symlink( "$root/Makefile.common", "$rage1/Makefile.common" ) or die "symlink: $!\n";
write_file( "$rage1/etc/z88dk-version", "v0\n" );
write_file( "$rage1/Makefile", "FILES := @FILES\n" . <<'EOF' =~ s/~/\$/gr );
ifeq (~(MAKECMDGOALS),bin-files)
include Makefile.common
else
.PHONY: build
OUT := ~(or ~(RAGE1_OUT_DIR),.)
GEN := ~(OUT)/build/generated
P := ~(or ~(PLATFORM),~(shell awk '~~1 == "PLATFORM" { print ~~2 }' ~(target_game)/game_data/game_config/Game.gdata))
build:
	echo 'a message'; echo 'an error' >&2; [ -z '~(FAILS)' ]
	mkdir -p '~(GEN)'
	[ '~(OUT)' = . ] || cp -P Makefile Makefile.common '~(OUT)'
	echo '#define BUILD_FEATURE_~(if ~(filter zx%,~(P)),ZX_TARGET_~(P:zx%=%),PLATFORM_CPC~(P:cpc%=%))' > '~(GEN)/features.h'
	rm -f '~(GEN)/bin_targets'
	~(if ~(TARGETS),echo '~(TARGETS)' > '~(GEN)/bin_targets')
	for f in ~(if ~(NOCDT),~(filter-out %.cdt,~(FILES)),~(FILES)); do echo "~~f ~(PLATFORM)" > '~(OUT)'/~~f; done
endif
EOF

# a fresh RAGE1 for each case: no outputs of an earlier build
sub fresh { unlink( glob( "$rage1/game*" ) ); }

# a game declaring <platform>, with a cpc464 overlay if $overlay
my $n = 0;
sub game {
    my ( $platform, $overlay ) = @_;
    my $g = "$tmp/game" . ++$n;
    make_path( "$g/game_data/game_config" );
    write_file( "$g/game_data/game_config/Game.gdata", "BEGIN_GAME_CONFIG\n\tPLATFORM\t$platform\nEND_GAME_CONFIG\n" );
    make_path( "$g/cpc464/game_data" ) if $overlay;
    write_file( "$g/Makefile", "RAGE1DIR ?= rage1\ninclude \$(RAGE1DIR)/Makefile.game\n" );
    return $g;
}

# runs make <args> in game <g> with the fake RAGE1, in a clean make
# environment: (exit status, output)
sub make_in {
    my ( $g, $args ) = @_;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL RAGE1_OUT_DIR PLATFORM NOCDT TARGETS FAILS ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$g' && make RAGE1DIR='$rage1' $args 2>&1`;
    return ( $?, $out );
}

# checks that game <g> has exactly the files of @want among them all, each
# made by a build given <platform>
sub has_files {
    my ( $name, $g, $platform, @want ) = @_;
    my %want = map { $_ => 1 } @want;
    foreach my $f ( @FILES ) {
        if ( $want{ $f } ) {
            is( read_file( "$g/$f" ), "$f $platform\n", "$name: $f copied" );
        } else {
            ok( !-e "$g/$f", "$name: no $f" );
        }
    }
}

my ( $st, $out, $g );

my %DEFAULT = ( zx48 => 'game-zx48.tap', zx128 => 'game-zx128.tap', cpc464 => 'game-cpc464.cdt', cpc6128 => 'game-cpc6128.dsk' );
foreach my $platform ( sort keys %DEFAULT ) {
    fresh();
    $g = game( $platform );
    ( $st, $out ) = make_in( $g, 'build' );
    is( $st, 0, "T-make-07-default: $platform: make build exits 0" ) or diag( $out );
    has_files( "T-make-07-default: $platform", $g, '', $DEFAULT{ $platform } );
}

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build NOCDT=1' );
isnt( $st, 0, 'T-make-07-nocdt: make build fails' ) or diag( $out );

fresh();
$g = game( 'zx48', 1 );
( $st, $out ) = make_in( $g, 'build PLATFORM=cpc464' );
is( $st, 0, 'T-make-07-override: make build PLATFORM=cpc464 exits 0' ) or diag( $out );
has_files( 'T-make-07-override', $g, 'cpc464', 'game-cpc464.cdt' );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build RAGE1_OUT_DIR=out' );
is( $st, 0, 'T-make-07-outdir: make build RAGE1_OUT_DIR=out exits 0' ) or diag( $out );
has_files( 'T-make-07-outdir', $g, '', 'game-cpc464.cdt' );
ok( !-e "$rage1/game-cpc464.cdt", 'T-make-07-outdir: nothing built in RAGE1' );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build-debug' );
is( $st, 0, 'T-make-07-debug: make build-debug exits 0' ) or diag( $out );
has_files( 'T-make-07-debug', $g, '', 'game-cpc464.cdt' );

foreach my $c ( [ 'zx48', 'nex', 'game-zx48.nex' ], [ 'zx128', 'vtdsk tap p3dsk nex', qw( game-zx128.tap game-zx128-vtdsk.dsk game-zx128-p3dsk.dsk game-zx128.nex ) ],
        [ 'cpc464', 'dsk', 'game-cpc464.dsk' ], [ 'cpc6128', 'dsk cdt', qw( game-cpc6128.dsk game-cpc6128.cdt ) ] ) {
    my ( $platform, $targets, @want ) = @$c;
    fresh();
    $g = game( $platform );
    ( $st, $out ) = make_in( $g, "build TARGETS='$targets'" );
    is( $st, 0, "T-make-07-targets: $platform, $targets: make build exits 0" ) or diag( $out );
    has_files( "T-make-07-targets: $platform, $targets", $g, '', @want );
}

foreach my $goal ( qw( build build-debug ) ) {
    foreach my $fails ( '', 1 ) {
        my $name = "T-make-07-log: $goal" . ( $fails && ', which fails' );
        fresh();
        $g = game( 'zx48' );
        ( $st, $out ) = make_in( $g, "$goal FAILS=$fails" );
        is( !!$st, !!$fails, "$name: the exit status" ) or diag( $out );
        my $log = read_file( "$g/build.log" ) // '';
        like( $log, qr/^a message\nan error\n/m, "$name: build.log has the messages and the errors" );
        like( $log, qr/^make.*Error/m, "$name: and that of make" ) if $fails;
        is( -e "$g/game-zx48.tap" ? 1 : 0, $fails ? 0 : 1, "$name: the file is copied only from a good build" );
    }
}

done_testing();

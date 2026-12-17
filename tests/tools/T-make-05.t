#!/usr/bin/env perl
# T-make-05: Makefile.game copies back the outputs of the platform built
# (doc/USAGE-OVERVIEW.md; #390)
#
# A game outside RAGE1 (the two-line Makefile of make new-game) builds with
# RAGE1's 'make build' and then copies its outputs back: game.tap on the ZX;
# game.dsk, game.cpc and game.cdt (only when 2cdt made one) on the CPC.  The
# RAGE1 here is a fake: Makefile.game and tools/detect-platform.sh linked from
# the repository, and a Makefile whose 'build' writes all four files (no
# game.cdt with NOCDT=1), each holding its name and the PLATFORM it was given
# (no zcc):
#   -cpc       a PLATFORM cpc464 game: game.dsk, game.cpc and game.cdt
#              copied, no game.tap
#   -nocdt     the same when the build made no game.cdt: exits 0, no game.cdt
#   -zx        a PLATFORM zx48 game: game.tap copied, no CPC file
#   -override  that game, with a cpc464 overlay, built with PLATFORM=cpc464:
#              the CPC files, made by a build that was given cpc464
#   -outdir    RAGE1_OUT_DIR=out: the CPC files are copied from <game>/out
#   -debug     make build-debug copies the CPC files too

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make05-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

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
make_path( "$rage1/tools", "$rage1/etc" );
symlink( "$root/Makefile.game", "$rage1/Makefile.game" ) or die "symlink: $!\n";
symlink( "$root/tools/detect-platform.sh", "$rage1/tools/detect-platform.sh" ) or die "symlink: $!\n";
write_file( "$rage1/etc/z88dk-version", "v0\n" );
write_file( "$rage1/Makefile", <<'EOF' );
OUT := $(or $(RAGE1_OUT_DIR),.)
build:
	mkdir -p '$(OUT)'
	for f in game.tap game.dsk game.cpc $(if $(NOCDT),,game.cdt); do echo "$$f $(PLATFORM)" > '$(OUT)'/$$f; done
EOF

# a fresh RAGE1 for each case: no outputs of an earlier build
sub fresh { unlink( glob( "$rage1/game.*" ) ); }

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
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL RAGE1_OUT_DIR PLATFORM NOCDT ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$g' && make RAGE1DIR='$rage1' $args 2>&1`;
    return ( $?, $out );
}

# checks that game <g> has exactly the files of @want among the four, each
# made by a build given <platform>
sub has_files {
    my ( $name, $g, $platform, @want ) = @_;
    my %want = map { $_ => 1 } @want;
    foreach my $f ( qw( game.tap game.dsk game.cpc game.cdt ) ) {
        if ( $want{ $f } ) {
            is( read_file( "$g/$f" ), "$f $platform\n", "$name: $f copied" );
        } else {
            ok( !-e "$g/$f", "$name: no $f" );
        }
    }
}

my ( $st, $out, $g );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build' );
is( $st, 0, 'T-make-05-cpc: make build exits 0' ) or diag( $out );
has_files( 'T-make-05-cpc', $g, '', qw( game.dsk game.cpc game.cdt ) );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build NOCDT=1' );
is( $st, 0, 'T-make-05-nocdt: make build exits 0' ) or diag( $out );
has_files( 'T-make-05-nocdt', $g, '', qw( game.dsk game.cpc ) );

fresh();
$g = game( 'zx48', 1 );
( $st, $out ) = make_in( $g, 'build' );
is( $st, 0, 'T-make-05-zx: make build exits 0' ) or diag( $out );
has_files( 'T-make-05-zx', $g, '', qw( game.tap ) );

fresh();
$g = game( 'zx48', 1 );
( $st, $out ) = make_in( $g, 'build PLATFORM=cpc464' );
is( $st, 0, 'T-make-05-override: make build PLATFORM=cpc464 exits 0' ) or diag( $out );
has_files( 'T-make-05-override', $g, 'cpc464', qw( game.dsk game.cpc game.cdt ) );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build RAGE1_OUT_DIR=out' );
is( $st, 0, 'T-make-05-outdir: make build RAGE1_OUT_DIR=out exits 0' ) or diag( $out );
has_files( 'T-make-05-outdir', $g, '', qw( game.dsk game.cpc game.cdt ) );
ok( !-e "$rage1/game.dsk", 'T-make-05-outdir: nothing built in RAGE1' );

fresh();
$g = game( 'cpc464' );
( $st, $out ) = make_in( $g, 'build-debug' );
is( $st, 0, 'T-make-05-debug: make build-debug exits 0' ) or diag( $out );
has_files( 'T-make-05-debug', $g, '', qw( game.dsk game.cpc game.cdt ) );

done_testing();

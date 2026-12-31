#!/usr/bin/env perl
# T-make-04: the JSP sources are checked before a JSP build, and make clean
# removes what the build leaves in external/jsp (doc/testing/TEST-PLAN.md §5.3)
#
# jsp-check (Makefile.common, the first step of 'build' in Makefile-zx48 and
# Makefile-zx128, #308) fails a JSP build when external/jsp is not at the commit
# its gitlink records, or, where git cannot tell, when it has no JSP sources.
# The rules run here on their own, in a temporary git tree laid out like the
# repository (the Makefiles linked from it, build/game_data/game_config/
# Game.gdata, a fake JSP repository with commits A and B cloned into
# external/jsp, the gitlink recording B; no zcc):
#   -match     JSP at B: make jsp-check exits 0, silent
#   -stale     JSP at A: exits non-zero, names both commits and says to run
#              'git submodule update'
#   -sp1       JSP at A, an SP1 game (no SPRITE_ENGINE line): exits 0
#   -build48, -build128  JSP at A: make -f Makefile-zx48|zx128 build stops at
#              jsp-check with the message (before anything is built)
#   -outdir    JSP at A: make jsp-check RAGE1_OUT_DIR=<dir> fails with the
#              message, though the copy in <dir> has no .git (the tree's
#              gitlink is checked); JSP at B: exits 0
#   -nogit     a copy of the tree without .git (a release tarball), JSP at A:
#              exits 0 (git cannot tell; the sources are there)
#   -missing   that copy with an empty external/jsp: exits non-zero and says
#              to run 'git submodule update --init'
#   -uninit    the git tree with an empty external/jsp (never initialised):
#              the same
#   -clean     make clean removes the objects, listings and symbol files the
#              build makes in external/jsp/lib and lib/zx (#311), and leaves
#              the JSP sources

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path remove_tree );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh ) or die "$f: $!\n";
}

# a clean git and make environment: no user or system git config, no
# MAKEFLAGS from a calling make
$ENV{'GIT_CONFIG_NOSYSTEM'} = 1;
$ENV{'GIT_CONFIG_GLOBAL'}   = '/dev/null';
$ENV{'LANG'}                = 'C';
delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL GIT_DIR GIT_WORK_TREE ) };

sub sh {
    my ( $cmd ) = @_;
    my $out = `$cmd 2>&1`;
    die "'$cmd' failed:\n$out" if $?;
    chomp( $out );
    return $out;
}
my $git = 'git -c user.name=T -c user.email=t@example.invalid';

# the fake JSP repository: commits A and B
my $jsp = "$tmp/jsp";
make_path( "$jsp/lib/zx", "$jsp/include" );
write_file( "$jsp/include/jsp.h", "// jsp.h\n" );
write_file( "$jsp/lib/zx/jsp_frame.asm", "; A\n" );
sh( "$git init -q '$jsp' && $git -C '$jsp' add -A && $git -C '$jsp' commit -q -m A" );
my $A = sh( "git -C '$jsp' rev-parse HEAD" );
write_file( "$jsp/lib/zx/jsp_frame.asm", "; B\n" );
sh( "$git -C '$jsp' commit -q -a -m B" );
my $B = sh( "git -C '$jsp' rev-parse HEAD" );

# the tree: what make reads, and what a RAGE1_OUT_DIR call copies
my $tree = "$tmp/tree";
make_path( map { "$tree/$_" } qw( build/game_data/game_config engine games lib tools tests ) );
symlink( "$root/$_", "$tree/$_" ) or die "symlink $_: $!\n" for qw( Makefile Makefile.common Makefile-48 Makefile-128 Makefile-zx48 Makefile-zx128 mmap-zx.inc etc debug_script.cfg );
write_file( "$tree/tests/Makefile", '' );
sh( "git init -q '$tree' && git clone -q '$jsp' '$tree/external/jsp'" );
sh( "git -C '$tree' update-index --add --cacheinfo 160000,$B,external/jsp" );

my $jsp_game = "BEGIN_GAME_CONFIG\n    NAME T\n    ZX_TARGET 48\n    SPRITE_ENGINE JSP\nEND_GAME_CONFIG\n";
my $sp1_game = "BEGIN_GAME_CONFIG\n    NAME T\n    ZX_TARGET 48\nEND_GAME_CONFIG\n";

# the game data of a build directory, and the features.h that datagen writes
# from them: the Makefiles read the backend there
sub game_in {
    my ( $build, $game ) = @_;
    make_path( "$build/game_data/game_config", "$build/generated" );
    write_file( "$build/game_data/game_config/Game.gdata", $game );
    write_file( "$build/generated/features.h",
        '#define BUILD_FEATURE_GFX_BACKEND_' . ( $game =~ /JSP/ ? 'JSP' : 'SP1' ) . "\n" );
}
game_in( "$tree/build", $jsp_game );

sub make_in {
    my ( $dir, @args ) = @_;
    my $out = `cd '$dir' && make -s @args 2>&1`;
    return ( $?, $out );
}
sub jsp_at { sh( "git -C '$tree/external/jsp' checkout -q $_[0]" ) }

my ( $st, $out );
my $stale_msg = qr/\*\* Error: external\/jsp is at commit $A, but this RAGE1 records JSP $B: run 'git submodule update'/;
my $init_msg  = qr/\*\* Error: no JSP sources in external\/jsp .*run 'git submodule update --init'/;

jsp_at( $B );
( $st, $out ) = make_in( $tree, 'jsp-check' );
ok( $st == 0 && $out eq '', 'T-make-04-match: JSP at the recorded commit passes' ) or diag( $out );

jsp_at( $A );
( $st, $out ) = make_in( $tree, 'jsp-check' );
ok( $st != 0 && $out =~ $stale_msg, 'T-make-04-stale: JSP at another commit fails with the message' ) or diag( $out );

game_in( "$tree/build", $sp1_game );
( $st, $out ) = make_in( $tree, 'jsp-check' );
ok( $st == 0 && $out eq '', 'T-make-04-sp1: an SP1 game is not checked' ) or diag( $out );
game_in( "$tree/build", $jsp_game );

for my $zx ( 48, 128 ) {
    ( $st, $out ) = make_in( $tree, "-f Makefile-zx$zx", 'build' );
    ok( $st != 0 && $out =~ $stale_msg && $out !~ /Compiling|Assembling|Build completed/,
        "T-make-04-build$zx: make -f Makefile-zx$zx build stops at jsp-check" ) or diag( $out );
}

# RAGE1_OUT_DIR: the copy is made by this call, the game data are the build's
my $outdir = "$tmp/out";
game_in( "$outdir/build", $jsp_game );
write_file( "$outdir/.rage1-out-dir", '' );
( $st, $out ) = make_in( $tree, 'jsp-check', "RAGE1_OUT_DIR='$outdir'" );
my $copied = -f "$outdir/external/jsp/lib/zx/jsp_frame.asm" && ! -e "$outdir/external/jsp/.git";
ok( $st != 0 && $out =~ $stale_msg && $copied, 'T-make-04-outdir: a RAGE1_OUT_DIR build checks the tree\'s gitlink (stale)' ) or diag( $out );
jsp_at( $B );
( $st, $out ) = make_in( $tree, 'jsp-check', "RAGE1_OUT_DIR='$outdir'" );
ok( $st == 0 && $out eq '', 'T-make-04-outdir: and passes at the recorded commit' ) or diag( $out );
jsp_at( $A );

# a release tarball: no .git anywhere
my $nogit = "$tmp/nogit";
sh( "cp -a '$tree' '$nogit' && rm -rf '$nogit/.git' '$nogit/external/jsp/.git'" );
( $st, $out ) = make_in( $nogit, 'jsp-check' );
ok( $st == 0 && $out eq '', 'T-make-04-nogit: without git the JSP sources are taken as they are' ) or diag( $out );
remove_tree( "$nogit/external/jsp" );
make_path( "$nogit/external/jsp" );
( $st, $out ) = make_in( $nogit, 'jsp-check' );
ok( $st != 0 && $out =~ $init_msg, 'T-make-04-missing: without git and without JSP sources it fails with the message' ) or diag( $out );

# #311: what the build makes in external/jsp
my @built = map { "$tree/external/jsp/$_" } qw(
    lib/jsp_pool.o lib/jsp_pool.c.lis lib/jsp_pool.c.sym
    lib/jsp_mem.o lib/jsp_mem.asm.lis lib/jsp_mem.asm.sym
    lib/zx/jsp_frame.o lib/zx/jsp_frame.asm.lis lib/zx/jsp_frame.asm.sym );
write_file( $_, '' ) for @built;
( $st, $out ) = make_in( $tree, 'clean' );
my @left = grep { -e } @built;
ok( $st == 0 && !@left && -f "$tree/external/jsp/lib/zx/jsp_frame.asm" && -f "$tree/external/jsp/include/jsp.h",
    'T-make-04-clean: make clean removes the JSP objects and keeps the sources' ) or diag( "$out\nleft: @left" );

# last: the git tree with external/jsp never initialised (an empty directory)
# (make clean above removed build/: the game data again)
game_in( "$tree/build", $jsp_game );
remove_tree( "$tree/external/jsp" );
make_path( "$tree/external/jsp" );
( $st, $out ) = make_in( $tree, 'jsp-check' );
ok( $st != 0 && $out =~ $init_msg, 'T-make-04-uninit: an uninitialised external/jsp fails with the message' ) or diag( $out );

done_testing();

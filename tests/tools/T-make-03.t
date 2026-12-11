#!/usr/bin/env perl
# T-make-03: per-build output directories, RAGE1_OUT_DIR (doc/testing/TEST-PLAN.md §5.3, #168)
#
# make <goals> RAGE1_OUT_DIR=<dir> copies what a build reads from the RAGE1
# tree into <dir> and runs the goals there, so that builds with different
# directories run at the same time in one tree.  'config' and 'data'
# (datagen; no zcc) run here from the repository root, for two games at once:
#   -parallel  minimal (48K) into <tmp>/a and sub_bufs_128 (128K) into
#              <tmp>/b, started together: both exit 0
#   -own       after both calls each directory has its own game: config's
#              build/game_data (kept by the second call, which copies the
#              tree again), datagen's features.h (BUILD_FEATURE_ZX_TARGET_48
#              in a, _128 in b) and game_data.c, and the copied tree
#   -tree      nothing in the repository is newer than the start of the
#              test (.git and tests/results excepted)
#   -self      RAGE1_OUT_DIR naming the tree itself is refused
#   -inside    one inside a directory it copies (games/t168) is refused
#   -tests     the test-suite goals (make test-tools ...) are refused
#   -sub       Makefile-48 refuses RAGE1_OUT_DIR (it would build in the tree)
#   -game      Makefile.game passes RAGE1_OUT_DIR on as an absolute path
#              and copies game.tap from it; without it, from RAGE1 (make -n)

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Find;
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Time::HiRes qw( sleep );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

sub read_file {
    my $f = shift;
    open( my $fh, '<', $f ) or return '';
    local $/;
    return scalar( <$fh> );
}

# a clean make environment: no MAKEFLAGS from make test-tools
sub clean_env {
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL RAGE1_OUT_DIR ) };
    $ENV{'LANG'} = 'C';
}

# runs a command line in <dir>: (exit status, output)
sub run_in {
    my ( $dir, $cmd ) = @_;
    local %ENV = %ENV;
    clean_env();
    my $out = `cd '$dir' && $cmd 2>&1`;
    return ( $?, $out );
}

# files under the repository newer than <stamp>, .git and tests/results excepted
sub newer_than {
    my $stamp = shift;
    my $t = ( stat( $stamp ) )[9];
    my @new;
    find( {
        no_chdir   => 1,
        preprocess => sub { grep { $_ ne '.git' } @_ },
        wanted     => sub {
            if ( $File::Find::name eq "$root/tests/results" ) { $File::Find::prune = 1; return; }
            my @st = lstat( $_ );
            push( @new, $File::Find::name ) if @st && $st[9] >= $t && -f _;
        },
    }, $root );
    return @new;
}

# stamp, then a second's wait: a file written by the runs has a later mtime
my $stamp = "$tmp/stamp";
write_file( $stamp, '' );
sleep( 1.1 );

# -parallel: two games at once, config then data, each in its own directory
my %game = ( a => 'minimal', b => 'sub_bufs_128' );
my %pid;
for my $d ( sort keys %game ) {
    my $pid = fork();
    die "fork: $!\n" unless defined( $pid );
    if ( $pid == 0 ) {
        clean_env();
        my $log = "$tmp/$d.log";
        system( "cd '$root' && make -s RAGE1_OUT_DIR='$tmp/$d' config target_game=games/$game{ $d } >'$log' 2>&1"
            . " && make -s RAGE1_OUT_DIR='$tmp/$d' data >>'$log' 2>&1" );
        exit( $? == 0 ? 0 : 1 );
    }
    $pid{ $d } = $pid;
}
my %status;
for my $d ( sort keys %pid ) {
    waitpid( $pid{ $d }, 0 );
    $status{ $d } = $?;
}
for my $d ( sort keys %game ) {
    is( $status{ $d }, 0, "T-make-03-parallel: config and data of $game{ $d } into <tmp>/$d exit 0" )
        or diag( read_file( "$tmp/$d.log" ) );
}

# -own
my %zx = ( a => 48, b => 128 );
for my $d ( sort keys %game ) {
    my $gdata = read_file( "$tmp/$d/build/game_data/game_config/Game.gdata" );
    my $feat  = read_file( "$tmp/$d/build/generated/features.h" );
    ok( $gdata eq read_file( "$root/games/$game{ $d }/game_data/game_config/Game.gdata" ),
        "T-make-03-own: <tmp>/$d/build/game_data has $game{ $d }'s Game.gdata" );
    ok( $feat =~ /^#define BUILD_FEATURE_ZX_TARGET_$zx{ $d }\b/m && $feat !~ /^#define BUILD_FEATURE_ZX_TARGET_(?!$zx{ $d }\b)/m,
        "T-make-03-own: <tmp>/$d/build/generated/features.h is $zx{ $d }K" ) or diag( $feat );
    ok( -s "$tmp/$d/build/generated/game_data.c", "T-make-03-own: <tmp>/$d/build/generated/game_data.c generated" );
    ok( -f "$tmp/$d/Makefile" && -d "$tmp/$d/engine/src" && -d "$tmp/$d/tools",
        "T-make-03-own: <tmp>/$d has the copied tree" );
}

# -tree
my @new = newer_than( $stamp );
ok( !@new, 'T-make-03-tree: the repository is not written to' ) or diag( join( "\n", @new ) );

# -self, -tests, -sub
my ( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$root' show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be the RAGE1 tree/, 'T-make-03-self: the tree itself is refused' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR=games/t168 show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be inside a directory it copies/ && !-e "$root/games/t168",
    'T-make-03-inside: games/<dir> is refused, nothing created' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$tmp/t' test-tools" );
ok( $st != 0 && $out =~ /test-suite goals/ && !-e "$tmp/t", 'T-make-03-tests: make test-tools RAGE1_OUT_DIR=... is refused, nothing copied' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s -n -f Makefile-48 RAGE1_OUT_DIR='$tmp/s' build" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR.*top Makefile/, 'T-make-03-sub: Makefile-48 refuses RAGE1_OUT_DIR' ) or diag( $out );

# -game: a game with the two-line Makefile of make new-game, RAGE1DIR = this tree
make_path( "$tmp/game" );
write_file( "$tmp/game/Makefile", "RAGE1DIR ?= rage1\ninclude \$(RAGE1DIR)/Makefile.game\n" );
( $st, $out ) = run_in( "$tmp/game", "make -n RAGE1DIR='$root' build RAGE1_OUT_DIR=out" );
ok( $st == 0
    && index( $out, "cd '$root' && make build target_game='$tmp/game' RAGE1_OUT_DIR='$tmp/game/out'" ) >= 0
    && index( $out, "cp \"$tmp/game/out/game.tap\" ." ) >= 0,
    'T-make-03-game: Makefile.game builds into the absolute RAGE1_OUT_DIR and copies game.tap from it' ) or diag( $out );
( $st, $out ) = run_in( "$tmp/game", "make -n RAGE1DIR='$root' build" );
ok( $st == 0
    && index( $out, "cd '$root' && make build target_game='$tmp/game'" ) >= 0
    && $out !~ /RAGE1_OUT_DIR/
    && index( $out, "cp \"$root/game.tap\" ." ) >= 0,
    'T-make-03-game: without RAGE1_OUT_DIR, Makefile.game builds in RAGE1 and copies its game.tap' ) or diag( $out );

done_testing();

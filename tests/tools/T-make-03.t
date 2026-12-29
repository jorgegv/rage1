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
#              in a, _128 in b) and game_data.c, the copied tree and the
#              marker .rage1-out-dir (so the second call was taken)
#   -nonempty  make clean into a directory with the user's files and no
#              marker is refused, the files untouched (make clean deletes
#              *.tap, *.log... at its top)
#   -empty     an existing empty directory is taken and marked
#   -self      RAGE1_OUT_DIR naming the tree itself is refused
#   -symlink   a symlink to the tree, and games/t168 through it, are refused
#   -subdir    tests/ (not empty, no marker) and engine/ (copied) are
#              refused; tests/Makefile untouched
#   -inside    one inside a directory it copies (games/t168) is refused
#   -tests     the test-suite goals (make test-tools ...) are refused
#   -testbuilds  make all-test-builds (one game, a name with no build rule:
#              no zcc) writes its logs in <dir>/build, which the copy has
#              (#301): the game's error and the summary are there
#   -sub       Makefile-48 refuses RAGE1_OUT_DIR (it would build in the tree)
#   -game      Makefile.game passes RAGE1_OUT_DIR on as an absolute path
#              and copies its files from it; without it, from RAGE1 (make -n)
#   -gamedir   make mem RAGE1_OUT_DIR=. in a game (the game directory) is
#              refused, the game untouched
#   -tree      last: nothing in the repository is newer than the start of
#              the test (.git and tests/results excepted)
# Every make runs in its own process group with a time limit; one still
# running at its limit is killed with its whole group (tar, make...) and
# fails its test with a TIMEOUT line, instead of hanging the run.

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Find;
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use POSIX qw( setpgid WNOHANG );
use Time::HiRes qw( sleep time stat lstat );    # sub-second mtimes
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );

# time limits (seconds), generous for a slow host: the parallel config and
# data of a game take about a second here, the other calls less
my $LIMIT_PARALLEL = 300;
my $LIMIT          = 120;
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

# starts a shell command line in <dir>, in a clean make environment and in
# its own process group, with stdout and stderr to <log>: its pid
sub start_in {
    my ( $dir, $cmd, $log ) = @_;
    my $pid = fork();
    die "fork: $!\n" unless defined( $pid );
    if ( $pid == 0 ) {
        # the child never returns into the test (no Test::More END block)
        setpgid( 0, 0 );
        clean_env();
        open( STDOUT, '>', $log ) or POSIX::_exit( 127 );
        open( STDERR, '>&', \*STDOUT ) or POSIX::_exit( 127 );
        chdir( $dir ) or do { print "chdir $dir: $!\n"; POSIX::_exit( 127 ) };
        exec( '/bin/sh', '-c', $cmd ) or do { print "exec: $!\n"; POSIX::_exit( 127 ) };
    }
    setpgid( $pid, $pid );    # also here: no race with a kill at the limit
    return $pid;
}

# waits for <pid> (started by start_in) until <deadline> (time()); at the
# deadline kills its whole process group: (exit status, timed out)
sub wait_until {
    my ( $pid, $deadline ) = @_;
    while ( waitpid( $pid, WNOHANG ) == 0 ) {
        if ( time() > $deadline ) {
            kill( 'KILL', -$pid );
            waitpid( $pid, 0 );
            return ( -1, 1 );
        }
        sleep( 0.1 );
    }
    return ( $?, 0 );
}

# runs a command line in <dir> with the time limit: (exit status, output);
# a timeout is a non-zero status and a TIMEOUT line in the output
my $run_n = 0;
sub run_in {
    my ( $dir, $cmd ) = @_;
    my $log = "$tmp/run-" . ++$run_n . '.log';
    my ( $st, $timed_out ) = wait_until( start_in( $dir, $cmd, $log ), time() + $LIMIT );
    my $out = read_file( $log );
    if ( $timed_out ) {
        $out = "TIMEOUT: '$cmd' still running after $LIMIT s, its process group was killed\n$out";
    }
    return ( $st, $out );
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
            push( @new, $File::Find::name ) if @st && $st[9] > $t && -f _;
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
    $pid{ $d } = start_in( $root, "make -s RAGE1_OUT_DIR='$tmp/$d' config target_game=games/$game{ $d }"
        . " && make -s RAGE1_OUT_DIR='$tmp/$d' data", "$tmp/$d.log" );
}
my $deadline = time() + $LIMIT_PARALLEL;
my ( %status, %timed_out );
for my $d ( sort keys %pid ) {
    ( $status{ $d }, $timed_out{ $d } ) = wait_until( $pid{ $d }, $deadline );
}
for my $d ( sort keys %game ) {
    ok( !$timed_out{ $d } && $status{ $d } == 0, "T-make-03-parallel: config and data of $game{ $d } into <tmp>/$d exit 0" )
        or diag( ( $timed_out{ $d } ? "TIMEOUT: still running after $LIMIT_PARALLEL s, its process group was killed\n" : '' )
        . read_file( "$tmp/$d.log" ) );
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
    ok( -f "$tmp/$d/Makefile" && -d "$tmp/$d/engine/src" && -d "$tmp/$d/tools" && -f "$tmp/$d/.rage1-out-dir",
        "T-make-03-own: <tmp>/$d has the copied tree and the marker" );
}

# -nonempty: a directory with the user's files and no marker
make_path( "$tmp/user" );
my %mine = ( 'mygame.tap' => "my tape\n", 'notes.log' => "my notes\n", 'Makefile' => "# my Makefile\n" );
write_file( "$tmp/user/$_", $mine{ $_ } ) for keys %mine;
my ( $st, $out ) = run_in( $root, "make -s clean RAGE1_OUT_DIR='$tmp/user'" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR \S+ is not empty and was not made by RAGE1_OUT_DIR/
    && !grep( { read_file( "$tmp/user/$_" ) ne $mine{ $_ } } keys %mine )
    && !-e "$tmp/user/engine" && !-e "$tmp/user/.rage1-out-dir",
    'T-make-03-nonempty: make clean into a non-empty directory without the marker is refused, its files untouched' ) or diag( $out );

# -empty: an existing empty directory is taken
make_path( "$tmp/empty" );
( $st, $out ) = run_in( $root, "make -s show RAGE1_OUT_DIR='$tmp/empty'" );
ok( $st == 0 && -f "$tmp/empty/.rage1-out-dir" && -f "$tmp/empty/Makefile",
    'T-make-03-empty: an existing empty directory is taken and marked' ) or diag( $out );

# -self, -symlink, -subdir, -inside, -tests, -sub
( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$root' show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be the RAGE1 tree/, 'T-make-03-self: the tree itself is refused' ) or diag( $out );

symlink( $root, "$tmp/link" ) or die "symlink: $!\n";
( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$tmp/link' show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be the RAGE1 tree/, 'T-make-03-symlink: a symlink to the tree is refused' ) or diag( $out );
( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$tmp/link/games/t168' show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be inside a directory it copies/ && !-e "$root/games/t168",
    'T-make-03-symlink: games/<dir> through a symlink to the tree is refused, nothing created' ) or diag( $out );

my $tests_mk = read_file( "$root/tests/Makefile" );
( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR=tests show" );
ok( $st != 0 && $out =~ /is not empty and was not made by RAGE1_OUT_DIR/
    && read_file( "$root/tests/Makefile" ) eq $tests_mk && !-e "$root/tests/tests" && !-e "$root/tests/.rage1-out-dir",
    'T-make-03-subdir: tests/ is refused, tests/Makefile untouched' ) or diag( $out );
( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR=engine show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be inside a directory it copies/ && !-e "$root/engine/.rage1-out-dir",
    'T-make-03-subdir: engine/ (a directory it copies) is refused' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR=games/t168 show" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR must not be inside a directory it copies/ && !-e "$root/games/t168",
    'T-make-03-inside: games/<dir> is refused, nothing created' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s RAGE1_OUT_DIR='$tmp/t' test-tools" );
ok( $st != 0 && $out =~ /test-suite goals/ && !-e "$tmp/t", 'T-make-03-tests: make test-tools RAGE1_OUT_DIR=... is refused, nothing copied' ) or diag( $out );

# -testbuilds: t301 has no build-t301 rule, so its test build fails at once
( $st, $out ) = run_in( $root, "make -s all-test-builds RAGE1_OUT_DIR='$tmp/atb' ALL_TEST_GAMES=t301" );
ok( $st != 0 && $out =~ /Building test game 't301'\.+ Errors - see build\/build-t301\.log/ && $out =~ /\*\*\* Some tests failed \*\*\*/
    && $out !~ /No such file/
    && read_file( "$tmp/atb/build/build-t301.log" ) =~ /No rule to make target 'build-t301'/
    && read_file( "$tmp/atb/build/all-test-builds.log" ) =~ /Errors - see build\/build-t301\.log/,
    'T-make-03-testbuilds: make all-test-builds RAGE1_OUT_DIR=... writes its logs in <dir>/build' ) or diag( $out );

( $st, $out ) = run_in( $root, "make -s -n -f Makefile-48 RAGE1_OUT_DIR='$tmp/s' build" );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR.*top Makefile/, 'T-make-03-sub: Makefile-48 refuses RAGE1_OUT_DIR' ) or diag( $out );

# -game: a game with the two-line Makefile of make new-game, RAGE1DIR = this tree
make_path( "$tmp/game" );
write_file( "$tmp/game/Makefile", "RAGE1DIR ?= rage1\ninclude \$(RAGE1DIR)/Makefile.game\n" );
( $st, $out ) = run_in( "$tmp/game", "make -n RAGE1DIR='$root' build RAGE1_OUT_DIR=out" );
ok( $st == 0
    && index( $out, "cd '$root' && make build target_game='$tmp/game' RAGE1_OUT_DIR='$tmp/game/out'" ) >= 0
    && $out =~ /-C "\Q$tmp\E\/game\/out" RAGE1_OUT_DIR= bin-files/ && index( $out, "cp \"$tmp/game/out/\$f\" ." ) >= 0,
    'T-make-03-game: Makefile.game builds into the absolute RAGE1_OUT_DIR and copies its files from it' ) or diag( $out );
( $st, $out ) = run_in( "$tmp/game", "make -n RAGE1DIR='$root' build" );
ok( $st == 0
    && index( $out, "cd '$root' && make build target_game='$tmp/game'" ) >= 0
    && $out !~ /RAGE1_OUT_DIR='/
    && $out =~ /-C "\Q$root\E" RAGE1_OUT_DIR= bin-files/ && index( $out, "cp \"$root/\$f\" ." ) >= 0,
    'T-make-03-game: without RAGE1_OUT_DIR, Makefile.game builds in RAGE1 and copies its files' ) or diag( $out );

# -gamedir: RAGE1_OUT_DIR=. from the game directory is the game itself: refused
( $st, $out ) = run_in( "$tmp/game", "make RAGE1DIR='$root' mem RAGE1_OUT_DIR=." );
ok( $st != 0 && $out =~ /RAGE1_OUT_DIR \Q$tmp\E\/game is not empty and was not made by RAGE1_OUT_DIR/
    && read_file( "$tmp/game/Makefile" ) eq "RAGE1DIR ?= rage1\ninclude \$(RAGE1DIR)/Makefile.game\n" && !-e "$tmp/game/engine",
    'T-make-03-gamedir: make mem RAGE1_OUT_DIR=. in a game is refused, the game untouched' ) or diag( $out );

# -tree, last: no run above wrote to the repository
my @new = newer_than( $stamp );
ok( !@new, 'T-make-03-tree: the repository is not written to' ) or diag( join( "\n", @new ) );

done_testing();

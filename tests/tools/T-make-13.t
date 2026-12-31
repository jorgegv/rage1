#!/usr/bin/env perl
# T-make-13: 'make' with no goal, 'make help', the order of the .gdata files and
# 'make debug' (#541; doc/testing/TEST-PLAN.md §5.3)
#
# In a temporary RAGE1 (the Makefiles and what they read, linked from the
# repository) and a game with the two-line Makefile of make new-game; the
# compiler and FUSE are stubs that print their command line:
#   -nogoal    make alone, in RAGE1: the same as make help; with any of the
#              Makefiles that include Makefile.common: nothing is compiled.
#              In a game: its directories and its goals
#   -help      make help has the goals that a user looks for, and no
#              reference to a document that does not exist
#   -order     datagen gets the .gdata files of each directory in the order of
#              the codes of their characters, with any locale; and the sources,
#              which give the order of the link, too
#   -debug     make debug gives FUSE the commands of the script, with the
#              addresses of main.map; with a symbol that is not there it stops,
#              and does not start FUSE.  RAGE1's own script is good for a
#              program without the functions of the 128K.  With RAGE1_OUT_DIR
#              too
#   -gamedebug make debug in a game: with its debug_script.cfg, or RAGE1's if it
#              has none; a 'debug' directory in the game does not matter

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make13-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

my @makefiles = map { s{.*/}{}r } glob( "$root/Makefile-*" );
my $rage1 = "$tmp/rage1";
make_path( "$rage1/build/generated", "$tmp/bin", "$tmp/game" );
symlink( "$root/$_", "$rage1/$_" ) or die "symlink $_: $!\n"
    for qw( Makefile Makefile.common Makefile.game debug_script.cfg engine etc external games lib tools tests ), @makefiles;
foreach my $stub ( qw( zcc fuse ) ) {
    write_file( "$tmp/bin/$stub", "#!/bin/sh\necho RUN $stub \"\$\@\"\n" );
    chmod( 0755, "$tmp/bin/$stub" );
}
write_file( "$tmp/game/Makefile", "RAGE1DIR ?= rage1\ninclude \$(RAGE1DIR)/Makefile.game\n" );

# make <args> in <dir>, in a clean make environment: (exit status, output)
sub make_in {
    my ( $dir, $args, $locale ) = @_;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL RAGE1_OUT_DIR PLATFORM LC_COLLATE ) };
    $ENV{'LC_ALL'} = $locale // 'C';
    $ENV{'PATH'} = "$tmp/bin:$ENV{'PATH'}";
    my $out = `cd '$dir' && make $args 2>&1`;
    return ( $?, $out );
}

######## -nogoal, -help

my ( $st, $help ) = make_in( $rage1, 'help' );
is( $st, 0, 'T-make-13-help: exits 0' );
foreach my $goal ( qw( build run debug mem new-game data clean test test-tools test-integration test-update-refs build-minimal ) ) {
    like( $help, qr/^    \Q$goal\E(?: |$)/m, "T-make-13-help: $goal" );
}
unlike( $help, qr/rage1-out-dir/, 'T-make-13-help: no internal goal' );
unlike( $help, qr/§/, 'T-make-13-help: no section of a document' );

( $st, my $out ) = make_in( $rage1, '' );
is( $st, 0, 'T-make-13-nogoal: make: exits 0' );
is( $out, $help, 'T-make-13-nogoal: make: the help' );
foreach my $m ( 'Makefile.common', @makefiles ) {
    write_file( "$rage1/build/generated/features.h", "#define BUILD_FEATURE_CPC_MODE_1_MONO\n" );
    ( $st, $out ) = make_in( $rage1, "-f $m" );
    is( $st, 0, "T-make-13-nogoal: make -f $m: exits 0" ) or diag( $out );
    unlike( $out, qr/RUN|Compiling|Assembling/, "T-make-13-nogoal: make -f $m: compiles nothing" );
}
( $st, $out ) = make_in( "$tmp/game", "RAGE1DIR='$rage1'" );
is( $st, 0, 'T-make-13-nogoal: make in a game: exits 0' );
like( $out, qr/^Game Directory: \Q$tmp\E\/game$/m, 'T-make-13-nogoal: make in a game: its directory' );
like( $out, qr/^    $_ /m, "T-make-13-nogoal: make in a game: $_" ) for qw( build build-debug run run-fuse run-jnext debug mem info );

######## -order

my @names = qw( Zebra.gdata a_b.gdata aB.gdata Live.gdata auto_1.gdata auto_10.gdata auto_2.gdata 1.gdata );
my @dirs = qw( game_config btiles sprites map heroes flow );
my @patches = map { "patches/$_" } qw( map flow game_config btiles sprites heroes );
foreach my $d ( @dirs, @patches ) {
    make_path( "$rage1/build/game_data/$d" );
    write_file( "$rage1/build/game_data/$d/$_", '' ) for @names;
}
make_path( "$rage1/build/game_src" );
foreach my $n ( @names ) {
    write_file( "$rage1/build/game_src/" . $n =~ s/gdata$/$_/r, '' ) for qw( c asm );
}
my @want = map { my $d = $_; map { "build/game_data/$d/$_" } sort @names } @dirs, @patches;
my @locales = grep { /^(?:en_US|es_ES)\.utf-?8$/i } split( /\n/, `locale -a 2>/dev/null` );
foreach my $locale ( 'C', @locales ) {
    ( $st, $out ) = make_in( $rage1, '-n ZX_TARGET=48 data', $locale );
    is_deeply( [ $out =~ /(\S+\.gdata)/g ], \@want, "T-make-13-order: with the locale $locale" );
    foreach my $ext ( qw( c asm ) ) {
        ( $st, $out ) = make_in( $rage1, "-s -f Makefile-zx48 --eval 'sources: ; echo \$(" . uc( $ext ) . "SRC)' sources", $locale );
        is_deeply( [ $out =~ m{build/game_src/(\S+)}g ], [ sort map { s/gdata$/$ext/r } @names ], "T-make-13-order: the .$ext sources, with the locale $locale" );
    }
}
diag( 'T-make-13-order: no other locale on this machine, only C was tested' ) if not @locales;

######## -debug

my $MAP = "_main      = \$7B42 ; addr, public, , main_c, code_compiler, engine/src/main.c:100\n";
# a finished ZX 48K build in <dir>
sub built {
    my $dir = shift;
    make_path( "$dir/build/generated" );
    write_file( "$dir/build/generated/features.h", "#define BUILD_FEATURE_ZX_TARGET_48\n" );
    write_file( "$dir/game-zx48.tap", '' );
    write_file( "$dir/main.map", $MAP );
}
my $FUSE = 'RUN fuse --machine 48 game-zx48.tap --debugger-command';

sub fuse_ok {
    my ( $name, $dir, $args, $commands ) = @_;
    my ( $st, $out ) = make_in( $dir, "-s $args" );
    is( $st, 0, "$name: exits 0" ) or diag( $out );
    is( $out, "$FUSE $commands\n", "$name: FUSE with its commands" );
}
sub refused {
    my ( $name, $dir, $args ) = @_;
    my ( $st, $out ) = make_in( $dir, "-s $args" );
    isnt( $st, 0, "$name: fails" );
    like( $out, qr/^\*\* Error: line 2 of the script: there is no public symbol '_nope' in main\.map$/m, "$name: the message" );
    unlike( $out, qr/RUN fuse/, "$name: FUSE does not start" );
}

built( $rage1 );
fuse_ok( "T-make-13-debug: RAGE1's script", $rage1, 'debug', 'br $7b42' );
write_file( "$tmp/bad.cfg", "br {_main}\nbr {_nope}\n" );
refused( 'T-make-13-debug: an unknown symbol', $rage1, "debug DEBUG_SCRIPT='$tmp/bad.cfg'" );

# RAGE1_OUT_DIR: the build is in <dir>
built( "$tmp/out" );
write_file( "$tmp/out/.rage1-out-dir", '' );
write_file( "$tmp/out/main.map", $MAP =~ s/7B42/8184/r );
fuse_ok( 'T-make-13-debug: RAGE1_OUT_DIR', $rage1, "debug RAGE1_OUT_DIR='$tmp/out'", 'br $8184' );

######## -gamedebug

my $R = "RAGE1DIR='$rage1' debug";
make_path( "$tmp/game/debug" );
fuse_ok( "T-make-13-gamedebug: no script in the game: RAGE1's", "$tmp/game", $R, 'br $7b42' );
write_file( "$tmp/game/debug_script.cfg", "# mine\nbr {_main+1}\n" );
fuse_ok( "T-make-13-gamedebug: the game's script", "$tmp/game", $R, 'br $7b43' );
fuse_ok( "T-make-13-gamedebug: the game's script, RAGE1_OUT_DIR", "$tmp/game", "$R RAGE1_OUT_DIR='$tmp/out'", 'br $8185' );
write_file( "$tmp/game/debug_script.cfg", "# mine\nbr {_nope}\n" );
refused( 'T-make-13-gamedebug: an unknown symbol', "$tmp/game", $R );

done_testing();

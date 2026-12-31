#!/usr/bin/env perl
# T-make-12: a build takes the game's settings from all its .gdata files,
# whatever their names, patches and lines cut with '\' included (#537)
#
# 'make config', the datagen goal and the goals that need no compiler run in a
# temporary directory with the Makefiles, tools/, lib/, etc/, engine/, tests/ and
# external/ linked from the repository, on a game (the one of the datagen
# tests) whose configuration file is Settings.gdata and whose
# PATCH_GAME_CONFIG has another LOADING_SCREEN and a second SUB:
#   -name      there is no complaint about a missing Game.gdata, and the name
#              of the game is shown
#   -screen    ZX: the loading screen is the one of the patch, and it is on the
#              tape and in the loader; without a LOADING_SCREEN there is none
#   -subs      zx128 and cpc6128: the SUBs of both files are compiled, each
#              one compressed if it has COMPRESS=1, and are in the loader, in
#              the order of their lines
#   -backend   the GFX_BACKEND and the SCREEN_STORE that the Makefiles use are
#              those of datagen: of a patch, or in a line cut with '\' (#541)
#   -platform  tools/detect-platform.sh, and the platform that 'make build'
#              takes from it: a PLATFORM (or ZX_TARGET) line with a comment
#              after it, cut with '\', or in the second file; not the ones in
#              a comment, nor in a file that ends in '\'
# SKIP if z88dk-zx0 is not on PATH.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use BankTest qw( $ROOT slurp write_file bytes );
use File::Path qw( make_path remove_tree );
use File::Temp qw( tempdir );
use Test::More;

plan( skip_all => 'z88dk-zx0 not on PATH' ) if system( 'sh -c "command -v z88dk-zx0" >/dev/null 2>&1' ) != 0;

my $tmp = tempdir( 'make12-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n"
    for qw( Makefile Makefile.common Makefile-zx48 Makefile-zx128 Makefile-cpc-banked lib etc engine external tests );
# a copy: the tools find build/ from their own directory
system( 'cp', '-r', "$ROOT/tools", $tmp ) == 0 or die "cp failed\n";
make_path( "$tmp/build" );
write_file( "$tmp/main_CODE.bin", bytes( 2, 1000 ) );

# make with <args> in the temporary tree: ( exit status, output )
sub run_make {
    my $args = shift;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL PLATFORM ZX_TARGET ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make $args 2>&1`;
    return ( $?, $out );
}
sub make_var {
    my ( $var, $args ) = @_;
    my ( $st, $out ) = run_make( "$args --eval 'show-var: ; \@echo \"$var=\$($var)\"' show-var" );
    return $out =~ /^\Q$var\E=(.*)$/m ? join( ' ', split( ' ', $1 ) ) : $out;
}

# the game of the datagen tests in <tmp>/game, with <config> in its
# GAME_CONFIG, in Settings.gdata, and <patch>, if any, in a patch
sub make_test_game {
    my ( $config, $patch ) = @_;
    remove_tree( "$tmp/game" );
    make_path( "$tmp/game/game_src" );
    system( 'cp', '-r', "$ROOT/tests/tools/fixtures/datagen/base/game_data", "$tmp/game/" ) == 0 or die "cp failed\n";
    my $gc = "$tmp/game/game_data/game_config";
    my $text = slurp( "$gc/Game.gdata" );
    $text =~ s/^\tZX_TARGET\t48\n/$config/m or die "no ZX_TARGET\n";
    unlink( "$gc/Game.gdata" );
    write_file( "$gc/Settings.gdata", $text );
    write_file( "$tmp/game/game_data/patches/game_config/p.gdata", "PATCH_GAME_CONFIG\n${patch}END_GAME_CONFIG\n" ) if defined $patch;
    write_file( "$tmp/game/game_data/$_.scr", bytes( ord( $_ ), 6912 ) ) for qw( a b );
    foreach my $sub ( qw( zz aa ) ) {
        write_file( "$tmp/game/game_src/sub_$sub/$sub.txt", $sub x 200 );
        write_file( "$tmp/game/game_src/sub_$sub/Makefile", "sub.bin: $sub.txt\n\tcp \$< \$@\n" );
    }
}

foreach my $platform ( qw( zx48 zx128 cpc6128 ) ) {
    my ( $makefile, $vars, $data ) = $platform eq 'cpc6128' ? ( 'Makefile-cpc-banked', '', 'data-cpc6128' ) : ( "Makefile-$platform", 'ZX_TARGET=' . $platform =~ s/zx//r, 'data' );
    my $banked = $platform ne 'zx48';
    # where each SUB can be, on the ZX 48K and on the others
    my ( $first, $second ) = $banked ? ( 'LOAD_ADDRESS=0x9000', 'LOAD_ADDRESS=0xA000 ORG_ADDRESS=0xD200 \\' . "\n\t\tCOMPRESS=1" ) : ( 'LOAD_ADDRESS=0xD200', 'LOAD_ADDRESS=0xE000' );
    make_test_game( "\tPLATFORM\t$platform\n\tLOADING_SCREEN\tSCR=game_data/a.scr WAIT_ANY_KEY=1\n\tSINGLE_USE_BLOB\tNAME=zz $first\n",
        "\tLOADING_SCREEN\t\\\n\t\tSCR=game_data/b.scr // the other one\n\tSINGLE_USE_BLOB\t\\\n\t\tNAME=aa $second\n" );
    my ( $st, $out ) = run_make( "-s $vars PLATFORM=$platform target_game=game config" );
    is( $st, 0, "T-make-12-name: $platform: make config exits 0" ) or diag( $out );
    like( $out, qr/^Game Configuration : Base$/m, "T-make-12-name: $platform: the name of the game" );
    ( $st, my $out2 ) = run_make( "-s $vars $data" );
    is( $st, 0, "T-make-12-name: $platform: make $data exits 0" ) or diag( $out2 );

    # the SUBs: the rules that compile them, and the loader
    is( make_var( 'SUB_BINS', "-f $makefile" ), 'sub_zz.bin sub_aa.bin', "T-make-12-subs: $platform: the SUBs, in the order of their lines" );
    ( $st, my $out3 ) = run_make( "-s -f $makefile subs loader" );
    is( $st, 0, "T-make-12-subs: $platform: make subs loader exits 0" ) or diag( $out3 );
    is( -e "$tmp/build/generated/sub_$_.bin" ? slurp( "$tmp/build/generated/sub_$_.bin" ) : undef, $_ x 200, "T-make-12-subs: $platform: sub_$_.bin is compiled" ) for qw( zz aa );
    ok( !-e "$tmp/build/generated/sub_zz.bin.zx0", "T-make-12-subs: $platform: zz is not compressed" );
    is( ( -e "$tmp/build/generated/sub_aa.bin.zx0" ? 1 : 0 ), ( $banked ? 1 : 0 ), "T-make-12-subs: $platform: aa is, if it has COMPRESS=1" );
    unlike( "$out$out2$out3", qr/No such file|Use of uninitialized/, "T-make-12-name: $platform: no complaints" );

    if ( $platform eq 'cpc6128' ) {
        my $subs = "$tmp/build/generated/asmloader/subs.txt";
        is_deeply( [ map { ( split )[0] } split( /\n/, -e $subs ? slurp( $subs ) : '' ) ], [ qw( zz aa ) ], "T-make-12-subs: $platform: both are in the loader" );
        next;
    }
    is( make_var( 'TAPS', "-f $makefile" ), 'build/generated/loader.tap screen.tap build/generated/asmloader/asmloader.tap main.tap sub_zz.tap sub_aa.tap',
        "T-make-12-screen: $platform: the screen and the SUBs are on the tape" );
    is( make_var( 'BAS_LOADER_SRC', "-f $makefile" ), 'loader-with-screen.bas', "T-make-12-screen: $platform: the BASIC loader" );
    is( make_var( 'LOADING_SCREEN_FLAG', "-f $makefile" ), '-s', "T-make-12-screen: $platform: the flag of loadertool" );
    ( $st, $out ) = run_make( "-s -f $makefile build/generated/screen.scr" );
    is( $st, 0, "T-make-12-screen: $platform: make screen.scr exits 0" ) or diag( $out );
    ok( slurp( "$tmp/build/generated/screen.scr" ) eq bytes( ord( 'b' ), 6912 ), "T-make-12-screen: $platform: it is the one of the patch" );

    # without them
    make_test_game( "\tPLATFORM\t$platform\n" );
    run_make( "-s $vars PLATFORM=$platform target_game=game config" );
    run_make( "-s $vars $data" );
    is( make_var( 'TAPS', "-f $makefile" ), 'build/generated/loader.tap build/generated/asmloader/asmloader.tap main.tap', "T-make-12-screen: $platform: no screen nor SUBs without their lines" );
    is( make_var( 'BAS_LOADER_SRC', "-f $makefile" ), 'loader.bas', "T-make-12-screen: $platform: and the other BASIC loader" );
    ( $st, $out ) = run_make( "-s -f $makefile loader" );
    is( $st, 0, "T-make-12-subs: $platform: make loader without SUBs exits 0" ) or diag( $out );
}

# [ platform, the lines of the configuration, those of a patch, the backend, the SCREEN_STORE ]
foreach my $row (
    [ 'zx48',		'', undef, 'sp1', '' ],
    [ 'zx48',		"\tGFX_BACKEND \\\n\t\tJSP // cut\n\tSCREEN_STORE \\\n\t\tcellmap\n", undef, 'jsp', 'CELLMAP' ],
    [ 'zx128',		"\tSPRITE_ENGINE\tSP1\n\tSCREEN_STORE\tCELLMAP\n", "\tSPRITE_ENGINE \\\n\t\tJSP\n\tSCREEN_STORE \\\n\t\tBTILE\n", 'jsp', 'BTILE' ],
    [ 'zx128',		"\tGFX_BACKEND\tJSP\n", "\tGFX_BACKEND \\\n\t\tSP1\n", 'sp1', '' ],
    [ 'cpc6128',	'', "\tSCREEN_STORE \\\n\t\t CELLMAP\n", 'jsp', 'CELLMAP' ],
) {
    my ( $platform, $config, $patch, $backend, $store ) = @$row;
    my ( $makefile, $vars, $data ) = $platform eq 'cpc6128' ? ( 'Makefile-cpc-banked', '', 'data-cpc6128' ) : ( "Makefile-$platform", 'ZX_TARGET=' . $platform =~ s/zx//r, 'data' );
    my $name = "T-make-12-backend: $platform: $backend, " . ( $store || 'no SCREEN_STORE' );
    make_test_game( "\tPLATFORM\t$platform\n$config", $patch );
    run_make( "-s $vars PLATFORM=$platform target_game=game config" );
    my ( $st, $out ) = run_make( "-s $vars $data" );
    is( $st, 0, "$name: make $data exits 0" ) or diag( $out );
    is( make_var( 'BUILD_GFX_BACKEND', "-f $makefile" ), $backend, "$name: the backend" );
    is( make_var( 'GAME_SCREEN_STORE', "-f $makefile" ), $store, "$name: the store" );
}

# [ case, the platform, the lines of the configuration, another file read before ]
foreach my $row (
    [ 'plain',		'zx48',		"\tPLATFORM\tzx48\n" ],
    [ 'comment',	'zx48',		"\tPLATFORM\tzx48 // the 48K\n" ],
    [ 'comment, no blank', 'cpc464',	"PLATFORM CPC464// the 464\n" ],
    [ 'cut',		'zx128',	"\tPLATFORM \\\n\n\t\tzx128\n" ],
    [ 'cut, comment',	'cpc6128',	"\tPLATFORM \\ // the machine\n\t\tcpc6128\n" ],
    [ 'commented out',	'zx128',	"//\tPLATFORM\tcpc464\n\tPLATFORM\tzx128\n" ],
    [ 'ZX_TARGET',	'zx128',	"\tZX_TARGET\t128 // the 128K\n" ],
    [ 'both',		'cpc464',	"\tZX_TARGET\t48\n\tPLATFORM\tcpc464\n" ],
    [ 'second file',	'zx48',		"\tPLATFORM\tzx48\n", "// PLATFORM zx128 \\\n" ],
    [ 'after a cut end', 'zx48',	"\tPLATFORM\tzx48\n", "BEGIN_RULE \\\n" ],
    [ 'none',		'',		"" ],
) {
    my ( $case, $want, $config, $other ) = @$row;
    make_test_game( $config );
    # the line must be the first one of the file, for the case of the cut end
    write_file( "$tmp/game/game_data/game_config/Settings.gdata", $config );
    write_file( "$tmp/game/game_data/game_config/A.gdata", $other ) if defined $other;
    my $got = `cd '$tmp' && ./tools/detect-platform.sh game 2>/dev/null`;
    chomp( $got );
    is( $got, $want, "T-make-12-platform: $case: detect-platform.sh" );
    is( make_var( '_RESOLVED_PLATFORM', '-s target_game=game' ), $want, "T-make-12-platform: $case: make" );
}
make_path( "$tmp/game/cpc464/game_data" );
write_file( "$tmp/game/game_data/game_config/Settings.gdata", "PLATFORM zx48\n" );
is( make_var( '_RESOLVED_PLATFORM', '-s target_game=game PLATFORM=CPC464' ), 'cpc464', 'T-make-12-platform: PLATFORM= of the command line' );

done_testing();

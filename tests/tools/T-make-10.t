#!/usr/bin/env perl
# T-make-10: a program has only the optional engine functions it calls (#527)
# (doc/testing/TEST-PLAN.md §5.3)
#
# The engine sources of ENGINE_LIB_CSRC (Makefile.common) and JSP's are linked
# from a library, $(RAGE1_LIB), not as objects.
#   -lists     with each platform's Makefile: every source of ENGINE_LIB_CSRC
#              exists, none is in CSRC, nor is any of JSP's in CSRC or ASMSRC,
#              and every engine/src/*.c of the ZX is in one of the two lists
#   -a16       the trampoline of animation_sequence_tick() is an object, below
#              0xC000 with the others, in a game with animated BTiles, and in
#              the library in a game without them
#   -link-<p>  the Makefiles' own rules link a program that calls
#              hotzone_is_inside(), from fake engine sources with one function
#              each: main.map has it, and not the others of ENGINE_LIB_CSRC
# -link SKIPs if zcc is not on PATH.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use BankTest qw( $ROOT run_tool slurp write_file );
use File::Copy qw( copy );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my %features = (
    'zx48'       => [ qw( ZX_TARGET_48 PLATFORM_ZX48 GFX_BACKEND_JSP ) ],
    'zx128'      => [ qw( ZX_TARGET_128 PLATFORM_ZX128 GFX_BACKEND_JSP ) ],
    'cpc-flat'   => [ qw( PLATFORM_CPC464 PLATFORM_CPC_FLAT GFX_BACKEND_JSP CPC_MODE_1_MONO ) ],
    'cpc-banked' => [ qw( PLATFORM_CPC6128 PLATFORM_CPC_BANKED GFX_BACKEND_JSP CPC_MODE_1_MONO ) ],
);

# a tree with the repository's build files and an empty build/
sub tree {
    my ( $p, $links, @features ) = @_;
    my $tmp = tempdir( 'make10-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    foreach ( "Makefile-$p", 'Makefile.common', 'etc', 'tools', 'lib', @$links, map { s{.*/}{}r } glob( "$ROOT/{zpragma,mmap,crt0}-*" ) ) {
        symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n";
    }
    make_path( "$tmp/build/game_src" );
    write_file( "$tmp/build/game_data/game_config/Game.gdata", '' );
    write_file( "$tmp/build/generated/features.h", join( '', map { "#define BUILD_FEATURE_$_\n" } @features ) );
    write_file( "$tmp/build/generated/game_data.h", "#define GFX_JSP_MAX_SPRITES\t\t4\n" );
    return $tmp;
}

sub make_in {
    my ( $dir, @args ) = @_;
    return run_tool( cwd => $dir, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' }, cmd => [ 'make', '-s', @args ] );
}

# the value of a variable of the tree's Makefile: a list
sub make_var {
    my ( $dir, $p, $var ) = @_;
    my $r = make_in( $dir, '-f', "Makefile-$p", "--eval=t-make-10: ; \$(info \$($var))", 't-make-10', 'BUILD_GFX_BACKEND=jsp' );
    diag( $r->{'err'} ) if $r->{'status'};
    return split( ' ', $r->{'out'} );
}

my %lib;    # platform => [ the names of ENGINE_LIB_CSRC, without their directory ]
foreach my $p ( sort keys %features ) {
    my $tmp = tree( $p, [ 'engine', 'external' ], @{ $features{ $p } } );
    my @lib = make_var( $tmp, $p, 'ENGINE_LIB_CSRC' );
    $lib{ $p } = [ map { s{.*/}{}r } @lib ];
    my %csrc = map { $_ => 1 } make_var( $tmp, $p, 'CSRC' );
    my @jsp = grep { m{^external/jsp/} } keys %csrc, make_var( $tmp, $p, 'ASMSRC' );
    ok( @lib && !( grep { !-f "$ROOT/$_" } @lib ), "T-make-10-lists: $p: the sources of ENGINE_LIB_CSRC exist" ) or diag( "@lib" );
    is( join( ' ', grep { $csrc{ $_ } } @lib ), '', "T-make-10-lists: $p: none is in CSRC" );
    ok( !@jsp && ( grep { m{/jsp_init\.o$} } make_var( $tmp, $p, 'RAGE1_LIB_OBJS' ) ), "T-make-10-lists: $p: JSP is in the library only" ) or diag( "@jsp" );
    if ( $p =~ /^zx/ ) {
        my %known = ( %csrc, map { $_ => 1 } @lib, make_var( $tmp, $p, 'ENGINE_CPC_ONLY_CSRC' ) );
        is( join( ' ', grep { !$known{ $_ } } map { "engine/src/$_" } map { s{.*/}{}r } glob( "$ROOT/engine/src/*.c" ) ), '',
            "T-make-10-lists: $p: no engine source is left out" );
    }

    my $a16 = 'engine/src/00lowmem_a16_a8_r8.c';
    ok( ( grep { $_ eq $a16 } @lib ), "T-make-10-a16: $p: in the library without animated BTiles" );
    $tmp = tree( $p, [ 'engine', 'external' ], @{ $features{ $p } }, 'ANIMATED_BTILES' );
    ok( !( grep { $_ eq $a16 } make_var( $tmp, $p, 'ENGINE_LIB_CSRC' ) ) && ( grep { $_ eq $a16 } make_var( $tmp, $p, 'CSRC' ) ),
        "T-make-10-a16: $p: an object with them" );
}

SKIP: {
    my @links = ( [ 'zx48', 'main.bin' ], [ 'zx128', 'main.bin' ], [ 'cpc-flat', 'dsk' ], [ 'cpc-banked', 'main.bin' ] );
    skip( 'zcc not on PATH', 3 * @links ) if system( 'sh -c "command -v zcc" >/dev/null 2>&1' ) != 0;
    foreach ( @links ) {
        my ( $p, $goal ) = @$_;
        my $tmp = tree( $p, [], @{ $features{ $p } } );
        # JSP: its headers, which the Makefiles read, and no sources
        make_path( "$tmp/external/jsp/include", "$tmp/external/jsp/lib" );
        copy( $_, "$tmp/external/jsp/include/" ) or die "$_: $!\n" foreach glob( "$ROOT/external/jsp/include/*.h" );
        write_file( "$tmp/engine/src/$_", 'unsigned char in_' . s{\.c$}{}r . "( void ) { return 1; }\n" ) foreach @{ $lib{ $p } };
        # (the only engine source that Makefile-cpc-flat names)
        write_file( "$tmp/engine/banked_code/audio/audio_zx_ay_vortex2.c", "typedef int nothing;\n" );
        write_file( "$tmp/engine/src/main.c", "unsigned char in_hotzone( void );\nunsigned char r;\nvoid main( void ) { r = in_hotzone(); }\n" );
        my $r = make_in( $tmp, '-f', "Makefile-$p", 'BUILD_GFX_BACKEND=jsp', $goal );
        is( $r->{'status'}, 0, "T-make-10-link-$p: it links" ) or diag( $r->{'out'}, $r->{'err'} );
        my $map = -f "$tmp/main.map" ? slurp( "$tmp/main.map" ) : '';
        like( $map, qr/^_in_hotzone\s/m, "T-make-10-link-$p: the function the program calls is there" );
        is( join( ' ', $map =~ /^_(in_\w+)\s/mg ), 'in_hotzone', "T-make-10-link-$p: and none of the others" );
    }
}

done_testing();

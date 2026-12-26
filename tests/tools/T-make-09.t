#!/usr/bin/env perl
# T-make-09: JSP's C variables are at the end of a ZX 128K program
# (doc/testing/TEST-PLAN.md §5.3)
#
# Makefile-zx128 puts them in section bss_user, the last one of mmap-zx.inc,
# and not in bss_compiler with the engine's, so that they do not take room
# below 0xC000.  In a temporary directory (the Makefiles, etc/ and tools/
# linked from the repository, JSP's sources and an engine source copied) the
# rules compile a JSP source and one that is not JSP's:
#   -128      JSP's variables are in bss_user, the other's in bss_compiler
#   -48       with Makefile-zx48 both are in bss_compiler (nothing is paged)
#   -last     bss_user is the last section of mmap-zx.inc with contents
# -128 and -48 SKIP if zcc is not on PATH.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use BankTest qw( $ROOT run_tool slurp write_file );
use File::Copy qw( copy );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

# the sections with variables of an object: (section => 1)
sub bss_sections {
    my ( $dir, $obj ) = @_;
    my $r = run_tool( cwd => $dir, cmd => [ 'z88dk-z80nm', $obj ] );
    return join( ' ', sort( $r->{'out'} =~ /^\s*Section (bss_\w+): [1-9]/mg ) );
}

SKIP: {
    skip( 'zcc not on PATH', 6 ) if system( 'sh -c "command -v zcc" >/dev/null 2>&1' ) != 0;
    foreach my $zx ( 128, 48 ) {
        my $tmp = tempdir( 'make09-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
        symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n" foreach "Makefile-zx$zx", 'Makefile.common', 'etc', 'tools',
            map { s{.*/}{}r } glob( "$ROOT/zpragma-zx*.inc" );
        make_path( "$tmp/external/jsp/lib", "$tmp/external/jsp/include" );
        copy( $_, "$tmp/external/jsp/include/" ) or die "$_: $!\n" foreach glob( "$ROOT/external/jsp/include/*.h" );
        copy( "$ROOT/external/jsp/lib/jsp_tile_table.c", "$tmp/external/jsp/lib/" ) or die "jsp_tile_table.c: $!\n";
        write_file( "$tmp/engine/src/other.c", "unsigned char other[ 10 ];\n" );
        write_file( "$tmp/build/generated/features.h", "#define BUILD_FEATURE_ZX_TARGET_$zx\n#define BUILD_FEATURE_GFX_BACKEND_JSP\n" );
        write_file( "$tmp/build/generated/game_data.h", "#define GFX_JSP_MAX_SPRITES\t\t4\n" );
        my $r = run_tool( cwd => $tmp, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' },
            cmd => [ 'make', '-s', '-f', "Makefile-zx$zx", 'BUILD_GFX_BACKEND=jsp', 'external/jsp/lib/jsp_tile_table.o', 'engine/src/other.o' ] );
        is( $r->{'status'}, 0, "T-make-09-$zx: both compile" ) or diag( $r->{'out'}, $r->{'err'} );
        my $want = $zx == 128 ? 'bss_user' : 'bss_compiler';
        is( bss_sections( $tmp, 'external/jsp/lib/jsp_tile_table.o' ), $want, "T-make-09-$zx: JSP's variables are in $want" );
        is( bss_sections( $tmp, 'engine/src/other.o' ), 'bss_compiler', "T-make-09-$zx: the others are in bss_compiler" );
    }
}

my @sections = slurp( "$ROOT/mmap-zx.inc" ) =~ /^section\s+(\w+)/mgi;
@sections = grep { !/^(?:BSS_UNINITIALIZED|BSS_END|code_crt_interrupt_vector_table)$/ } @sections;
is( $sections[-1], 'bss_user', 'T-make-09-last: bss_user is the last section with contents' );

done_testing();

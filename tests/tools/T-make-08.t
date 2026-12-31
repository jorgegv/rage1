#!/usr/bin/env perl
# T-make-08: a CODESET or the banked code of a ZX 128K game cannot use JSP
# (doc/testing/TEST-PLAN.md §5.3)
#
# JSP's code and data above 0xC000 are not there while another bank is paged
# in (doc/design/CODESET-DESIGN.md).  The rules of Makefile-zx128 run on their own in
# a temporary directory (Makefile-zx128, Makefile.common, mmap-zx.inc, etc/,
# tools/ and external/ linked from the repository):
#   -call     a CODESET that calls jsp_redraw(): its link fails, naming the
#             symbol; the same CODESET without the call builds
#   -clean    lowmemcheck passes on maps without JSP, one of a game function
#             whose name only contains "jsp_" among them
#   -codeset  a CODESET with its own copy of JSP code: lowmemcheck fails,
#             naming the map, the JSP symbol and the rule
#   -banked   the same in the banked code
# -call SKIPs if zcc is not on PATH.  T-make-02 has the same for SP1.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use BankTest qw( $ROOT run_tool write_file );
use File::Temp qw( tempdir );
use Test::More;

my $tmp = tempdir( 'make08-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n" foreach qw( Makefile-zx128 Makefile.common mmap-zx.inc zpragma-zx128.inc etc tools external );

# runs a goal of Makefile-zx128 for a JSP game: (exit status, output)
sub make {
    my $r = run_tool( cwd => $tmp, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' },
        cmd => [ 'make', '-s', '-f', 'Makefile-zx128', 'BUILD_GFX_BACKEND=jsp', @_ ] );
    return ( $r->{'status'}, $r->{'out'} . $r->{'err'} );
}

my $gen = 'build/generated';
write_file( "$tmp/$gen/features.h", "#define BUILD_FEATURE_ZX_TARGET_128\n#define BUILD_FEATURE_GFX_BACKEND_JSP\n" );
write_file( "$tmp/$gen/game_data.h", "#define GFX_JSP_MAX_SPRITES\t\t4\n" );

SKIP: {
    skip( 'zcc not on PATH', 2 ) if system( 'sh -c "command -v zcc" >/dev/null 2>&1' ) != 0;
    foreach my $call ( 0, 1 ) {
        # the rule has no prerequisites: a CODESET for each
        my $src = "$tmp/$gen/codesets/codeset_$call.src";
        write_file( "$src/codeset_data.asm", "    section code_compiler\n    org 0xC000\n    extern _my_fn\n    dw _my_fn\n" );
        write_file( "$src/my_fn.c", "#include \"jsp.h\"\nvoid my_fn( void ) { " . ( $call ? 'jsp_redraw(); ' : '' ) . "}\n" );
        my ( $st, $out ) = make( "$gen/codesets/codeset_$call.bin" );
        if ( $call ) {
            ok( $st != 0 && $out =~ /undefined symbol: _?jsp_redraw/, 'T-make-08-call: a CODESET that calls JSP does not link' ) or diag( $out );
        } else {
            is( $st, 0, 'T-make-08-call: the same CODESET without the call builds' ) or diag( $out );
        }
    }
}

# lines as z88dk writes them in a map
sub sym {
    my ( $name, $file ) = @_;
    return sprintf( "%-31s = \$C100 ; addr, public, , mod_c, code_compiler, %s:10\n", $name, $file );
}
my $codeset = "$gen/codesets/codeset_0.map";
my $banked  = 'engine/banked_code/banked_code.map';
my %clean = (
    $codeset => sym( '_my_fn', "$gen/codesets/codeset_0.src/my_fn.c" ) . sym( '_after_jsp_redraw', "$gen/codesets/codeset_0.src/my_fn.c" ),
    $banked  => sym( '_bullet_add', 'engine/banked_code/common/bullet.c' ),
);
write_file( "$tmp/main.map", sym( '_lowsym', 'mod.c' ) =~ s/C100/8800/r );

# lowmemcheck with the clean maps plus a line in one of them
sub lowmemcheck {
    my ( $map, $line ) = @_;
    write_file( "$tmp/$_", $clean{ $_ } . ( $_ eq ( $map // '' ) ? $line : '' ) ) foreach keys %clean;
    return make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS=lowsym' );
}

my $rule = 'JSP must not be used from a CODESET or banked code';
my ( $st, $out ) = lowmemcheck();
ok( $st == 0 && $out =~ /Checking banked maps for SP1 and JSP code\.\.\.OK/, 'T-make-08-clean: maps without JSP pass' ) or diag( $out );

( $st, $out ) = lowmemcheck( $codeset, sym( '_jsp_tile_table', "$gen/codesets/codeset_0.src/jsp_tiles.c" ) );
ok( $st != 0 && $out =~ /\Q$codeset\E: JSP symbol '_jsp_tile_table' linked into a bank: $rule/ && $out !~ /my_fn|after_jsp|\Q$banked\E/,
    'T-make-08-codeset: JSP code in a CODESET fails the build' ) or diag( $out );

( $st, $out ) = lowmemcheck( $banked, sym( 'jsp_dtt_mark', 'external/jsp/lib/jsp_dtt.asm' ) );
ok( $st != 0 && $out =~ /\Q$banked\E: JSP symbol 'jsp_dtt_mark' linked into a bank: $rule/ && $out !~ /\Q$codeset\E/,
    'T-make-08-banked: JSP code in the banked code fails the build' ) or diag( $out );

done_testing();

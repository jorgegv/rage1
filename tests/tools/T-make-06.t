#!/usr/bin/env perl
# T-make-06: the cpc-flat code origin has a lower bound (doc/design/CPC-MEMORY-MAP.md;
# #393, #461)
#
# Makefile-cpc-flat refuses a code origin (CPC_CRT_ORG_CODE on the make
# command line, else memory_map.cpc-flat.crt_org_code) below 0x0100,
# low_stack_top: the program would overwrite the stack at 0x0040-0x00FF
# (#459), the Z80 restart vectors at 0x0000-0x003F and the interrupt jump at
# 0x0038 (0x0040 before #461).  'make -n -f Makefile-cpc-flat section-check-cpc'
# runs alone in a temporary directory (Makefile-cpc-flat, Makefile.common,
# etc/ and external/ linked from the repository, and the features.h datagen
# writes for a CPC_MODE 1_MONO game, which a JSP build reads;
# no zcc):
#   -low      0x0000, 0x003F and 0x00FF: exits non-zero, naming the origin,
#             the bound and the stack, before any step
#   -bad      a value that is not a number: the same
#   -ok       0x0100 and 0x1200 (map F1): exits 0, the check runs with it
#   -default  no CPC_CRT_ORG_CODE: exits 0 with the configured 0x0100 (F3,
#             #456)
#   -stack    the stack top (REGISTER_SP) and the guard word: in every
#             CPC_MODE (2, #456; 1_MONO, 1_IMASK and 0, #459) the stack is
#             below the program, from 0x0100, with its guard word at 0x003E
#   -gfx      a game without GFX_BACKEND builds with JSP, the default of
#             every CPC game (#403, #405), whatever features.h says (before
#             #405 the build took the backend from features.h)
#   -store    tools/check-cpc-flat-map.sh, on a map one byte over load_limit or
#             over JSP's tables: the message has the byte and names the other
#             SCREEN_STORE (#530), BTILE with cell maps and CELLMAP without them

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make06-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );
foreach my $f ( qw( Makefile-cpc-flat Makefile.common etc external ) ) {
    symlink( "$root/$f", "$tmp/$f" ) or die "symlink $f: $!\n";
}
make_path( "$tmp/build/generated" );
open( my $fh, '>', "$tmp/build/generated/features.h" ) or die "features.h: $!\n";
print $fh "#define BUILD_FEATURE_CPC_MODE_1_MONO\n#define BUILD_FEATURE_GFX_BACKEND_JSP\n";
close( $fh );

# make -n section-check-cpc with make variables <vars>: (exit status, output)
sub check {
    my ( $vars, $goal ) = @_;
    $goal //= 'section-check-cpc';
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL CPC_CRT_ORG_CODE ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make -n -f Makefile-cpc-flat $goal $vars 2>&1`;
    return ( $?, $out );
}

foreach my $org ( qw( 0x0000 0x003F 0x00FF ) ) {
    my ( $st, $out ) = check( "CPC_CRT_ORG_CODE=$org" );
    isnt( $st, 0, "T-make-06-low: $org is refused" );
    like( $out, qr{the code origin $org \(CPC_CRT_ORG_CODE\) is below 0x0100}, "T-make-06-low: $org: the message names it and the bound" ) or diag( $out );
    like( $out, qr{would overwrite the stack, which is 192 bytes below 0x0100 \(low_stack_top\)}, "T-make-06-low: $org: the message names the stack" ) or diag( $out );
    unlike( $out, qr{check-cpc-flat-map}, "T-make-06-low: $org: no step runs" );
}

{
    my ( $st, $out ) = check( 'CPC_CRT_ORG_CODE=foo' );
    isnt( $st, 0, 'T-make-06-bad: foo is refused' );
    like( $out, qr{the code origin foo \(CPC_CRT_ORG_CODE\) is below 0x0100, or not a number}, 'T-make-06-bad: the message names it' ) or diag( $out );
}

foreach my $org ( qw( 0x0100 0x1200 ) ) {
    my ( $st, $out ) = check( "CPC_CRT_ORG_CODE=$org" );
    is( $st, 0, "T-make-06-ok: $org is taken" ) or diag( $out );
    like( $out, qr{check-cpc-flat-map\.sh main\.map $org }, "T-make-06-ok: $org: the check runs with it" ) or diag( $out );
}

{
    my ( $st, $out ) = check( '' );
    is( $st, 0, 'T-make-06-default: the configured origin is taken' ) or diag( $out );
    like( $out, qr{check-cpc-flat-map\.sh main\.map 0x0100 }, 'T-make-06-default: the check runs with 0x0100' ) or diag( $out );
}

foreach my $m ( map { [ $_, 'REGISTER_SP=0x0100', 'guard=-DCPC_STACK_GUARD_ADDRESS=0x003E' ] } qw( 2 1_MONO 1_IMASK 0 ) ) {
    my ( $mode, $sp, $guard ) = @$m;
    open( my $fh, '>', "$tmp/build/generated/features.h" ) or die "features.h: $!\n";
    print $fh "#define BUILD_FEATURE_CPC_MODE_$mode\n#define BUILD_FEATURE_GFX_BACKEND_JSP\n";
    close( $fh );
    my ( $st, $out ) = check( q{--eval 'sp: ; echo "$(CFLAGS)" ; echo "guard=$(CPC_STACK_GUARD_CFLAGS)"'}, 'sp' );
    is( $st, 0, "T-make-06-stack: CPC_MODE $mode: exits 0" ) or diag( $out );
    like( $out, qr{-pragma-define:\Q$sp\E }, "T-make-06-stack: CPC_MODE $mode: $sp" ) or diag( $out );
    like( $out, qr{echo "\Q$guard\E"$}m, "T-make-06-stack: CPC_MODE $mode: $guard" ) or diag( $out );
}

{
    my ( $st, $out ) = check( q{--eval 'gfx: ; echo "gfx=$(BUILD_GFX_BACKEND)"'}, 'gfx' );
    is( $st, 0, 'T-make-06-gfx: exits 0' ) or diag( $out );
    like( $out, qr{^echo "gfx=jsp"$}m, 'T-make-06-gfx: no GFX_BACKEND gives JSP' ) or diag( $out );
    # a features.h without JSP (a game without screens from #403 to #405):
    # JSP all the same
    open( my $fh, '>', "$tmp/build/generated/features.h" ) or die "features.h: $!\n";
    print $fh "#define BUILD_FEATURE_CPC_MODE_1_MONO\n#define BUILD_FEATURE_GFX_BACKEND_SP1\n";
    close( $fh );
    ( $st, $out ) = check( q{--eval 'gfx: ; echo "gfx=$(BUILD_GFX_BACKEND)"'}, 'gfx' );
    is( $st, 0, 'T-make-06-gfx: no JSP in features.h: exits 0' ) or diag( $out );
    like( $out, qr{^echo "gfx=jsp"$}m, 'T-make-06-gfx: no JSP in features.h still gives JSP' ) or diag( $out );
}

foreach my $c ( [ 0xA6FD, 0xA800, "past load_limit" ], [ 0xA000, 0xB0B4, "inside JSP's tables" ] ) {
    my ( $image, $end, $what ) = @$c;
    foreach my $store ( qw( CELLMAP BTILE ) ) {
        my %sym = ( __head => 0x0100, REGISTER_SP => 0x0100, __BSS_head => $image, __BSS_END_tail => $end,
            _jsp_btt => 0xB0B3, _jsp_ftt => 0xB883, _jsp_dtt => 0xB983, _jsp_rottbl => 0xBA00, $store eq 'BTILE' ? ( _cell_map_draw => 0x2000 ) : () );
        open( my $fh, '>', "$tmp/flat.map" ) or die "flat.map: $!\n";
        printf $fh "%-31s = \$%04X ; addr, public, , mod_c, code_compiler, mod.c:1\n", $_, $sym{ $_ } foreach sort keys %sym;
        close( $fh );
        my $out = `'$root/tools/check-cpc-flat-map.sh' '$tmp/flat.map' 0x0100 0xA6FC 192 2>&1`;
        ok( $? != 0 && $out =~ /^  ERROR: .*\Q$what\E.*: 1 bytes too many: reduce the program size, or try SCREEN_STORE $store \(doc\/manual\/16-MEMORY\.md\)$/m,
            "T-make-06-store: a program $what: try $store" ) or diag( $out );
    }
}

done_testing();

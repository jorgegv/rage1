#!/usr/bin/env perl
# T-make-06: the cpc-flat code origin has a lower bound (doc/CPC-MEMORY-MAP.md;
# #393)
#
# Makefile-cpc-flat refuses a code origin (CPC_CRT_ORG_CODE on the make
# command line, else memory_map.cpc_flat.crt_org_code) below 0x0040: the
# program would overwrite the Z80 restart vectors at 0x0000-0x003F and the
# interrupt jump at 0x0038.  'make -n -f Makefile-cpc-flat section-check-cpc'
# runs alone in a temporary directory (Makefile-cpc-flat, Makefile.common
# and etc/ linked from the repository; no zcc):
#   -low      0x0000 and 0x003F: exits non-zero, naming the origin and the
#             bound, before any step
#   -bad      a value that is not a number: the same
#   -ok       0x0040 and 0x1200 (map F1): exits 0, the check runs with it
#   -default  no CPC_CRT_ORG_CODE: exits 0 with the configured 0x0200 (F2)

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'make06-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );
foreach my $f ( qw( Makefile-cpc-flat Makefile.common etc ) ) {
    symlink( "$root/$f", "$tmp/$f" ) or die "symlink $f: $!\n";
}

# make -n section-check-cpc with make variables <vars>: (exit status, output)
sub check {
    my $vars = shift;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL CPC_CRT_ORG_CODE ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make -n -f Makefile-cpc-flat section-check-cpc $vars 2>&1`;
    return ( $?, $out );
}

foreach my $org ( qw( 0x0000 0x003F ) ) {
    my ( $st, $out ) = check( "CPC_CRT_ORG_CODE=$org" );
    isnt( $st, 0, "T-make-06-low: $org is refused" );
    like( $out, qr{the code origin $org \(CPC_CRT_ORG_CODE\) is below 0x0040}, "T-make-06-low: $org: the message names it and the bound" ) or diag( $out );
    unlike( $out, qr{check-cpc-flat-map}, "T-make-06-low: $org: no step runs" );
}

{
    my ( $st, $out ) = check( 'CPC_CRT_ORG_CODE=foo' );
    isnt( $st, 0, 'T-make-06-bad: foo is refused' );
    like( $out, qr{the code origin foo \(CPC_CRT_ORG_CODE\) is below 0x0040, or not a number}, 'T-make-06-bad: the message names it' ) or diag( $out );
}

foreach my $org ( qw( 0x0040 0x1200 ) ) {
    my ( $st, $out ) = check( "CPC_CRT_ORG_CODE=$org" );
    is( $st, 0, "T-make-06-ok: $org is taken" ) or diag( $out );
    like( $out, qr{check-cpc-flat-map\.sh main\.map $org }, "T-make-06-ok: $org: the check runs with it" ) or diag( $out );
}

{
    my ( $st, $out ) = check( '' );
    is( $st, 0, 'T-make-06-default: the configured origin is taken' ) or diag( $out );
    like( $out, qr{check-cpc-flat-map\.sh main\.map 0x0200 }, 'T-make-06-default: the check runs with 0x0200' ) or diag( $out );
}

done_testing();

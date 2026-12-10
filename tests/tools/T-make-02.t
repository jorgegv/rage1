#!/usr/bin/env perl
# T-make-02: the build's memory map checks fail the build (doc/testing/TEST-PLAN.md §5.3)
#
# make build ends with two checks of main.map (Makefile-48, Makefile-128):
# section-check (tools/check_mmap_sections.sh: every section in main.map is
# declared in mmap.inc) and, 128K only, lowmemcheck (tools/lowmemsym.pl:
# the LOWMEM symbols are linked below 0xC000).  Both only printed their
# findings, and section-check reported sections that mmap.inc declares
# through its include "../../clib_*.inc" files (D-22, #237).  The two rules
# run here on their own, in a temporary directory (Makefile-128,
# Makefile.common, mmap.inc and tools/ linked from the repository) with a
# fake main.map:
#   -include      sections of mmap.inc and of its z88dk include files
#                 (code_alloc_malloc, code_arch, ...): make exits 0, no finding
#   -section      plus a section mmap.inc does not declare: make exits non-zero
#                 and names it
#   -lowmem       LOWMEM symbols below 0xC000: make exits 0, "OK"
#   -lowmem-high  one LOWMEM symbol at 0xC012: make exits non-zero and names it
# SKIP if zcc is not on PATH (the include files are z88dk's).

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Temp qw( tempdir );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );

plan( skip_all => 'zcc not on PATH' ) if system( 'sh -c "command -v zcc" >/dev/null 2>&1' ) != 0;

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

my $tmp = tempdir( 'make-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
symlink( "$root/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile-128 Makefile.common mmap.inc tools );

# a main.map with a symbol at <addr> in each <section>
sub write_map {
    my ( @syms ) = @_;
    write_file( "$tmp/main.map", join( '', map {
        sprintf( "%-31s = \$%04X ; addr, public, , mod_c, %s, mod.c:1\n", $_->[0], $_->[1], $_->[2] )
    } @syms ) );
}

# runs a make target in a clean make environment: (exit status, output)
sub make {
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL ) };
    $ENV{'LANG'} = 'C';
    my $out = `cd '$tmp' && make -s -f Makefile-128 @_ 2>&1`;
    return ( $?, $out );
}

# sections of mmap.inc itself and of its include files (clib_code.inc,
# clib_bss.inc, clib_data.inc, clib_rodata.inc): the ones B-16b reported
my @good = (
    [ '_main',     0x8184, 'code_compiler' ],
    [ '_user',     0x8200, 'code_user' ],
    [ '_malloc',   0x8300, 'code_alloc_malloc' ],
    [ '_arch',     0x8400, 'code_arch' ],
    [ '_errno',    0x8500, 'bss_error' ],
    [ '_heap',     0x8600, 'data_alloc_malloc' ],
    [ '_ascii',    0x8700, 'rodata_fcntl' ],
    [ '_lowsym',   0x8800, 'code_compiler' ],
    [ '_lowdata',  0xBFFF, 'data_compiler' ],
);

write_map( @good );
my ( $st, $out ) = make( 'section-check' );
ok( $st == 0 && $out !~ /\*\* Section/, 'T-make-02-include: sections declared through include pass' ) or diag( $out );

write_map( @good, [ '_planted', 0x8900, 'code_planted' ] );
( $st, $out ) = make( 'section-check' );
ok( $st != 0 && $out =~ /\*\* Section 'code_planted' is not present in mmap\.inc/, 'T-make-02-section: an undeclared section fails the build' ) or diag( $out );

write_map( @good );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st == 0 && $out =~ /Checking LOWMEM symbols\.\.\.OK/, 'T-make-02-lowmem: LOWMEM symbols below 0xC000 pass' ) or diag( $out );

write_map( @good, [ '_highsym', 0xC012, 'code_compiler' ] );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym highsym lowdata"' );
ok( $st != 0 && $out =~ /\*\* Warning: symbol 'highsym' linked at address \$C012/, 'T-make-02-lowmem-high: a LOWMEM symbol at 0xC012 fails the build' ) or diag( $out );

done_testing();

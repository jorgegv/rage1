#!/usr/bin/env perl
# T-make-02: the build's memory map checks fail the build (doc/testing/TEST-PLAN.md §5.3)
#
# make build ends with two checks of main.map (Makefile-zx48, Makefile-zx128):
# section-check (tools/check_mmap_sections.sh: every section in main.map is
# declared in mmap-zx.inc) and, 128K only, lowmemcheck (tools/lowmemsym.pl:
# the LOWMEM symbols are linked below 0xC000).  Both only printed their
# findings, and section-check reported sections that mmap.inc declares
# through its include "crt/newlib/clib_*.inc" files (D-22, #237).  The two rules
# run here on their own, in a temporary directory (Makefile-zx128,
# Makefile.common, mmap-zx.inc, etc/ and tools/ linked from the repository)
# with a fake main.map:
#   -include      sections of mmap.inc and of its z88dk include files
#                 (code_alloc_malloc, code_arch, ...): make exits 0, no finding
#   -section      plus a section mmap.inc does not declare: make exits non-zero
#                 and names it
#   -prefix       plus code_l_s, a prefix of the declared code_l_sdcc: a
#                 finding (sections match by whole name)
#   -install      the script alone, ZCCCFG unset, with zcc in <prefix>/bin
#                 and z88dk's files in <prefix>/share/z88dk (make install
#                 layout; fake clib_*.inc files): exit 0, no finding
#   -nolib        the same without <prefix>/share/z88dk: exit 1 and says so
#   -lowmem       LOWMEM symbols below 0xC000: make exits 0, "OK"
#   -lowmem-high  one LOWMEM symbol at 0xC012: make exits non-zero, names it and
#                 says that it is 19 bytes over; at 0xC000, 1 byte
#   -bank-runtime the codeset and banked code maps hold z88dk runtime copies
#                 (SDCC helpers, beeper fx, _GLOBAL_ZX_PORT_FE) and no SP1
#                 code: make exits 0, "OK" (#259)
#   -bank-sp1-codeset  SP1 code (sp1_UpdateNow) in codeset_0.map: make exits
#                 non-zero, naming the map, the SP1 symbol and the rule
#   -bank-sp1-banked   the same in banked_code.map
#   -bank-sp1-path     an SP1 module (temp/sp1/) in another section: a finding
#   -banner48     make -f Makefile-zx48 build with its steps stubbed (MYMAKE
#                 a script that logs its goal): 'Build completed SUCCESSFULLY'
#                 is printed last, after section-check (#302)
#   -banner48-fail     section-check failing: no banner, make exits non-zero
#   -banner128    the same with Makefile-zx128: the banner after lowmemcheck and
#                 section-check; -banner128-lowmem and -banner128-section:
#                 either failing, no banner
#   -banner-final the final TAP rule (make final) prints no banner
# SKIP if zcc is not on PATH (the include files are z88dk's).

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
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
symlink( "$root/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile-zx128 Makefile.common mmap-zx.inc etc tools );
make_path( "$tmp/build/generated/codesets", "$tmp/engine/banked_code" );

# maps of the code linked to run in a bank (lowmemcheck's BANKED_MAPS):
# lines as z88dk v23854 writes them (v22110 writes the same fields)
my $codeset_map = "$tmp/build/generated/codesets/codeset_0.map";
my $banked_map  = "$tmp/engine/banked_code/banked_code.map";
my %bank_line = (
    codeset_fn  => "_my_user_init                   = \$C009 ; addr, public, , user_functions_c, code_compiler, build/generated/codesets/codeset_0.src/user_functions.c:748\n",
    table       => "_all_banked_functions           = \$C000 ; addr, public, , _00banked_function_table_asm, code_compiler, build/generated/banked/128/00banked_function_table.asm:28\n",
    port_fe     => "_GLOBAL_ZX_PORT_FE              = \$F2CA ; addr, public, , _GLOBAL_ZX_PORT_FE, data_arch, arch/zx/globals/z80/_GLOBAL_ZX_PORT_FE.asm:5\n",
    enter_ix    => "___sdcc_enter_ix                = \$F2D7 ; addr, public, , ___sdcc_enter_ix, code_l_sdcc, l/sdcc/___sdcc_enter_ix.asm:7\n",
    beepfx      => "asm_bit_beepfx                  = \$F2E8 ; addr, public, , asm_bit_beepfx, code_sound_bit, sound/bit/z80/asm_bit_beepfx.asm:27\n",
    sp1_c       => "_sp1_UpdateNow                  = \$C04D ; addr, public, , sp1_UpdateNow, code_temp_sp1, temp/sp1/zx/c/sdcc_iy/sp1_UpdateNow.asm:11\n",
    sp1_asm     => "asm_sp1_UpdateNow               = \$C04D ; addr, public, , asm_sp1_UpdateNow, code_temp_sp1, temp/sp1/zx/updater/asm_sp1_UpdateNow.asm:21\n",
    sp1_local   => "doneupdate                      = \$C07C ; addr, local, , asm_sp1_UpdateNow, code_temp_sp1, temp/sp1/zx/updater/asm_sp1_UpdateNow.asm:71\n",
    sp1_path    => "asm_sp1_Moved                   = \$C100 ; addr, public, , asm_sp1_Moved, code_clib, temp/sp1/zx/updater/asm_sp1_Moved.asm:5\n",
);
sub write_bank_maps {
    my ( $codeset, $banked ) = @_;
    write_file( $codeset_map, join( '', @bank_line{ @$codeset } ) );
    write_file( $banked_map,  join( '', @bank_line{ @$banked } ) );
}
my @runtime_codeset = qw( codeset_fn enter_ix );
my @runtime_banked  = qw( table port_fe enter_ix beepfx );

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
    my $out = `cd '$tmp' && make -s -f Makefile-zx128 @_ 2>&1`;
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
ok( $st != 0 && $out =~ /\*\* Section 'code_planted' is not present in mmap-zx\.inc/, 'T-make-02-section: an undeclared section fails the build' ) or diag( $out );

write_map( @good, [ '_prefix', 0x8900, 'code_l_s' ] );
( $st, $out ) = make( 'section-check' );
ok( $st != 0 && $out =~ /\*\* Section 'code_l_s' is not present in mmap-zx\.inc/, 'T-make-02-prefix: a section that is only a prefix of a declared one fails the build' ) or diag( $out );

# make install layout: <prefix>/bin/zcc, <prefix>/share/z88dk/lib/crt/newlib/...
# (fake include files declaring the sections of @good that mmap.inc does
# not), ZCCCFG unset
{
    my $prefix = "$tmp/install";
    make_path( "$prefix/bin", "$prefix/share/z88dk/lib/crt/newlib" );
    write_file( "$prefix/bin/zcc", "#!/bin/sh\nexit 0\n" );
    chmod( 0755, "$prefix/bin/zcc" ) or die "chmod: $!\n";
    my %inc = ( code => 'code_alloc_malloc code_arch', data => 'data_alloc_malloc', rodata => 'rodata_fcntl', smc => '', bss => '' );
    for my $k ( keys %inc ) {
        write_file( "$prefix/share/z88dk/lib/crt/newlib/clib_$k.inc", join( '', map { "section $_\n" } split( ' ', $inc{ $k } ) ) );
    }
    local %ENV = %ENV;
    delete $ENV{'ZCCCFG'};
    $ENV{'PATH'} = "$prefix/bin:$ENV{'PATH'}";
    write_map( @good );
    $out = `cd '$tmp' && ./tools/check_mmap_sections.sh main.map mmap-zx.inc 2>&1`;
    ok( $? == 0 && $out eq '', 'T-make-02-install: ZCCCFG unset, z88dk in <prefix>/share/z88dk' ) or diag( $out );

    rename( "$prefix/share", "$prefix/share.off" ) or die "rename: $!\n";
    $out = `cd '$tmp' && ./tools/check_mmap_sections.sh main.map mmap-zx.inc 2>&1`;
    ok( $? != 0 && $out =~ /Cannot find z88dk's lib\/crt\/newlib/, 'T-make-02-nolib: no z88dk include directory fails loudly' ) or diag( $out );
}

write_bank_maps( \@runtime_codeset, \@runtime_banked );
write_map( @good );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st == 0 && $out =~ /Checking LOWMEM symbols\.\.\.OK/, 'T-make-02-lowmem: LOWMEM symbols below 0xC000 pass' ) or diag( $out );

write_map( @good, [ '_highsym', 0xC012, 'code_compiler' ] );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym highsym lowdata"' );
ok( $st != 0 && $out =~ /\*\* Warning: symbol 'highsym' linked at address \$C012/, 'T-make-02-lowmem-high: a LOWMEM symbol at 0xC012 fails the build' ) or diag( $out );
like( $out, qr/must be below \$C000, and the highest starts 19 bytes over it: /, 'T-make-02-lowmem-high: its bytes over' );

write_map( @good, [ '_highsym', 0xC000, 'code_compiler' ] );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym highsym lowdata"' );
ok( $st != 0 && $out =~ /the highest starts 1 bytes over it: /, 'T-make-02-lowmem-high: a LOWMEM symbol at 0xC000 is one byte over' ) or diag( $out );

# SP1 code in the maps of the code that runs in a bank (#259)
my $rule = qr/linked into a bank: SP1 must not be used from a CODESET or banked code/;
write_map( @good );
write_bank_maps( \@runtime_codeset, \@runtime_banked );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st == 0 && $out =~ /Checking banked maps for SP1 and JSP code\.\.\.OK/ && $out !~ /\*\* Error/,
    'T-make-02-bank-runtime: z88dk runtime copies in the codeset and banked code maps pass' ) or diag( $out );

write_bank_maps( [ @runtime_codeset, qw( sp1_c sp1_asm sp1_local ) ], \@runtime_banked );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st != 0 && $out =~ /\*\* Error: build\/generated\/codesets\/codeset_0\.map: SP1 symbol '_sp1_UpdateNow' $rule/
        && $out =~ /SP1 symbol 'asm_sp1_UpdateNow'/ && $out !~ /'doneupdate'/ && $out !~ /banked_code\.map/,
    'T-make-02-bank-sp1-codeset: SP1 code in a codeset map fails the build' ) or diag( $out );

write_bank_maps( \@runtime_codeset, [ @runtime_banked, qw( sp1_c sp1_asm sp1_local ) ] );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st != 0 && $out =~ /\*\* Error: engine\/banked_code\/banked_code\.map: SP1 symbol '_sp1_UpdateNow' $rule/
        && $out !~ /codeset_0\.map/,
    'T-make-02-bank-sp1-banked: SP1 code in the banked code map fails the build' ) or diag( $out );

write_bank_maps( [ @runtime_codeset, 'sp1_path' ], \@runtime_banked );
( $st, $out ) = make( 'lowmemcheck', 'ALL_LOWMEM_SYMBOLS="lowsym lowdata"' );
ok( $st != 0 && $out =~ /\*\* Error: build\/generated\/codesets\/codeset_0\.map: SP1 symbol 'asm_sp1_Moved' $rule/,
    'T-make-02-bank-sp1-path: an SP1 module (temp/sp1/) in another section fails the build' ) or diag( $out );

# the success banner is the last step of 'build', after the checks (#302):
# the steps run by $(MYMAKE) are stubbed by a script that logs its goal and
# fails the one in FAIL_STEP; fake BASIC loaders for build's cp
symlink( "$root/Makefile-zx48", "$tmp/Makefile-zx48" ) or die "symlink Makefile-zx48: $!\n";
make_path( "$tmp/engine/loader-zx48", "$tmp/engine/loader-zx128" );
write_file( "$tmp/engine/loader-zx$_/loader.bas", "10 REM loader $_\n" ) for qw( 48 128 );
write_file( "$tmp/step.sh", "echo \"step: \$*\"\nfor a in \"\$@\"; do [ \"\$a\" = \"\$FAIL_STEP\" ] && exit 1; done\nexit 0\n" );
my $banner = 'Build completed SUCCESSFULLY';
sub build_steps {
    my ( $zx, $fail ) = @_;
    local %ENV = %ENV;
    delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL ) };
    $ENV{'LANG'} = 'C';
    $ENV{'FAIL_STEP'} = $fail;
    my $out = `cd '$tmp' && make -s -f Makefile-zx$zx build MYMAKE='sh $tmp/step.sh' 2>&1`;
    return ( $?, $out );
}

( $st, $out ) = build_steps( 48, '' );
ok( $st == 0 && $out =~ /^step: final\nstep: section-check\n\Q$banner\E\n\z/m && $out =~ /^step: -j8 main$/m,
    'T-make-02-banner48: the 48K build prints the banner last, after section-check' ) or diag( $out );
( $st, $out ) = build_steps( 48, 'section-check' );
ok( $st != 0 && $out =~ /^step: section-check$/m && $out !~ /\Q$banner\E/,
    'T-make-02-banner48-fail: a failing section-check prints no banner' ) or diag( $out );

( $st, $out ) = build_steps( 128, '' );
ok( $st == 0 && $out =~ /^step: final\nstep: lowmemcheck\nstep: section-check\n\Q$banner\E\n\z/m && $out =~ /^step: main$/m,
    'T-make-02-banner128: the 128K build prints the banner last, after lowmemcheck and section-check' ) or diag( $out );
( $st, $out ) = build_steps( 128, 'lowmemcheck' );
ok( $st != 0 && $out =~ /^step: lowmemcheck$/m && $out !~ /^step: section-check$/m && $out !~ /\Q$banner\E/,
    'T-make-02-banner128-lowmem: a failing lowmemcheck prints no banner' ) or diag( $out );
( $st, $out ) = build_steps( 128, 'section-check' );
ok( $st != 0 && $out =~ /^step: section-check$/m && $out !~ /\Q$banner\E/,
    'T-make-02-banner128-section: a failing section-check prints no banner' ) or diag( $out );

write_file( "$tmp/a.tap", "tap a\n" );
( $st, $out ) = make( 'final', 'TAPS=a.tap' );
ok( $st == 0 && $out =~ /^Building final TAP game\.tap\.\.\.$/m && $out !~ /\Q$banner\E/,
    'T-make-02-banner-final: the final TAP rule prints no banner' ) or diag( $out );

done_testing();

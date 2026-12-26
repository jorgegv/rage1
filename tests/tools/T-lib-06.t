#!/usr/bin/env perl
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# T-lib-06 (TEST-PLAN.md 5.6): the tier P reports on synthetic inputs made
# here. tests/perf/profile.pl (P-03): the base run is subtracted key by key
# (ROM and RAM bank 0 sharing a key), each key goes to the map of its bank
# (home, banked code, codeset), a label in an smc section (JSP's redraw
# internals, #450) gets its own entry, ROM and unlabelled time get their own
# entries, and a base run with more time than the run is an error.
# tests/perf/coverage.pl (P-04): covered and uncovered engine functions,
# non-engine functions ignored, the page of a banked function (bank 4, not
# bank 0), the loader/SUB exclusion, the discovery of U and I runs only, a
# run without coverage counted apart, and no run at all an error.
# tests/perf/check.pl (P-01, #265): a figure over the threshold FAILs on a
# build of the budgets' toolchain (or of an unnamed one) and is SKIP on a
# build of another toolchain (a host build); budgets without a toolchain
# line are an error.

use strict;
use warnings;

use Test::More;
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use File::Basename;
use FindBin;

my $profile  = "$FindBin::Bin/../perf/profile.pl";
my $coverage = "$FindBin::Bin/../perf/coverage.pl";
my $check    = "$FindBin::Bin/../perf/check.pl";
my $tmp = tempdir( CLEANUP => 1 );

sub write_file {
    my ( $f, $c ) = @_;
    make_path( dirname( $f ) );
    open( my $fh, '>', $f ) or die "$f: $!";
    print $fh $c;
    close $fh;
    return $f;
}

sub slurp {
    open( my $fh, '<', shift ) or return '';
    local $/;
    return <$fh>;
}

# map lines: [ name, addr, source ] (code_compiler functions), or a const
sub fn { sprintf( "%-30s = \$%04X ; addr, public, , m, code_compiler, %s:1\n", @_ ) }
sub cst { sprintf( "%-30s = \$%04X ; const, public, def, , ,\n", @_ ) }
# a public asm label in section smc_user (JSP's self-modifying redraw code)
sub smc { sprintf( "%-30s = \$%04X ; addr, public, , m, smc_user, %s:1\n", @_ ) }

########################################################################
# P-03: profile.pl
########################################################################

my $pd = "$tmp/prof";
write_file( "$pd/main.map", fn( '_main', 0x8184, 'engine/src/main.c' ) . fn( '_foo', 0x8200, 'engine/src/foo.c' )
    . smc( 'rd_row', 0x8300, 'lib/zx/jsp_redraw.asm' )
    . fn( '_home_hi', 0xC000, 'engine/src/hi.c' ) . cst( '__code_compiler_tail', 0xC100 ) );
# ENGINE_CODE_MEMORY_BANK is 4 (pages 8, 9); codeset 0 in bank 6 (page 12)
write_file( "$pd/banked.map", fn( '_banked_fn', 0xC000, 'engine/banked_code/common/b.c' ) . cst( '__code_compiler_tail', 0xC100 ) );
write_file( "$pd/cs0.map", fn( '_cs_fn', 0xC000, 'build/generated/codesets/codeset_0.src/u.c' ) . cst( '__code_compiler_tail', 0xC100 ) );
write_file( "$pd/bank_bins.cfg", "# <type> <bank_num> <path> <codesets/datasets>\ndataset 1 b1.bin 0\ncodeset 6 b6.bin 0\n" );
# key = page << 13 | offset; columns: key, last logical PC, T-states
write_file( "$pd/base.dat", "000010 0010 1000\n008000 8000 400\n" );
write_file( "$pd/full.dat", join( '',
    "000010 c010 1500\n",    # ROM 1000 before main + 500 of bank 0 at 0xC010 after it
    "000100 0100 50\n",      # ROM after main
    "008000 8000 400\n",     # loader, before main only: 0
    "008210 8210 300\n",     # _foo
    "008310 8310 40\n",      # rd_row (smc_user)
    "010004 c004 200\n",     # page 8: bank 4, banked code
    "018004 c004 100\n",     # page 12: bank 6, codeset 0
    "014100 4100 70\n" ) );  # page 10, 0x4100: below the first label

my @pargs = ( '--game', 'g', '--target', '128', '--map', "$pd/main.map", '--banked-map', "$pd/banked.map",
              '--codeset-map', "0=$pd/cs0.map", '--bank-bins', "$pd/bank_bins.cfg", '--toolchain', 'zcc test' );
is( system( 'perl', $profile, @pargs, '--profile', "$pd/full.dat", '--base', "$pd/base.dat", '--out', "$pd/p.txt" ), 0,
    'profile.pl: exit 0' );
my $p = slurp( "$pd/p.txt" );
like( $p, qr/^# T-states: run 2660, up to main \(subtracted\) 1400, after main 1260, ROM after main 50$/m, 'totals and ROM after main' );
like( $p, qr/^# toolchain: zcc test$/m, 'toolchain in the header' );
my %row = map { /^\s+(\d+)\s+\S+%\s+(\S+)\s+(.+?)\s*$/ ? ( "$2 $3" => $1 ) : () } split( /\n/, $p );
is( $row{'main _home_hi'}, 500, 'ROM/bank 0 shared key: base subtracted, the rest to bank 0 (main.map)' );
is( $row{'main _foo'}, 300, 'home function' );
is( $row{'main rd_row'}, 40, 'smc_user label: its own entry, not the code label before it' );
is( $row{'banked _banked_fn'}, 200, 'engine code bank: banked code map' );
is( $row{'codeset0 _cs_fn'}, 100, 'codeset bank: codeset map' );
is( $row{'rom (ROM)'}, 50, 'ROM time after main' );
is( $row{'main (below the first code label)'}, 70, 'below the first label' );
ok( !exists( $row{'main _main'} ), 'time before main only: no entry' );
is( scalar( keys %row ), 7, 'nothing else' );

system( 'perl', $profile, @pargs, '--top', '2', '--profile', "$pd/full.dat", '--base', "$pd/base.dat", '--out', "$pd/top.txt" );
is( scalar( grep { /^\s+\d/ } split( /\n/, slurp( "$pd/top.txt" ) ) ), 2, '--top 2: two rows' );

write_file( "$pd/base2.dat", "000010 0010 2000\n" );
isnt( system( "perl $profile @pargs --profile $pd/full.dat --base $pd/base2.dat --out $pd/p2.txt 2>/dev/null" ), 0,
    'more time in the base run than in the run: error' );

########################################################################
# P-04: coverage.pl
########################################################################

my $r = "$tmp/results";

# tier U run, 48K, its own build: main.map, a loader and a SUB
my $u = "$r/prog/var\@48-sp1";
write_file( "$u/jnext.out", "JNEXT binary: x\nJNEXT command: jnext --headless --load $u/game.tap --map m\n" );
write_file( "$u/build/generated/features.h", "#define BUILD_FEATURE_ZX_TARGET_48\n" );
write_file( "$u/main.map", fn( '_eng_a', 0x8000, 'engine/src/a.c' ) . fn( '_eng_b', 0x8010, 'engine/src/a.c' )
    . fn( '_game_fn', 0x8020, 'game_src/x.c' ) . fn( '_eng_sub', 0x9000, 'engine/src/s.c' )
    . fn( '_eng_c000', 0xDFF0, 'engine/src/c.c' ) . cst( '__code_compiler_tail', 0xE010 ) );
write_file( "$u/build/generated/asmloader/asmloader.map", cst( '__head', 0x5E00 ) . cst( '__tail', 0x5E40 ) );
# a SUB loaded at 0x6000 and swapped to its ORG_ADDRESS 0x9000 to run, 16
# bytes; another one run where it is loaded (0x5000, below every function)
write_file( "$u/build/generated/asmloader/asmloader.asm", join( '',
    "    ;; Load SUB 's'\n    ld a,0xff\n    ld de,16\n    ld ix,0x6000\n    call LD_BYTES\n",
    "    ;; Load SUB 't'\n    ld de,4\n    ld ix,0x5000\n    call LD_BYTES\n",
    "    ;; Run SUB 's' with ints disabled\n    ld hl,0x6000\n    ld de,0x9000\n    ld bc,16\n    call memswap\n\n",
    "    di\n    call 0x9000\n    ld hl,0x6000\n    ld de,0x9000\n    ld bc,16\n    call memswap\n",
    "    ;; Run SUB 't' with ints disabled\n    di\n    call 0x5000\n" ) );
write_file( "$u/build/generated/sub_s.bin", 'x' x 16 );
write_file( "$u/build/generated/sub_t.bin", 'x' x 4 );
# executed: _eng_a, the SUB range (= all of _eng_sub's executed bytes), the
# loader, the game function, the second page of _eng_c000
write_file( "$u/coverage/8000-P04.ctl", "# jnext space P04\nc \$8000\nu \$8008\nc \$8020\nu \$8024\nc \$9000\nu \$9010\n" );
write_file( "$u/coverage/4000-P0A.ctl", "# jnext space P0A\nu \$4000\nc \$5000\nu \$5004\nc \$5E00\nu \$5E40\n" );
write_file( "$u/coverage/E000-P01.ctl", "# jnext space P01\nc \$E000\nu \$E002\n" );
write_file( "$u/coverage/0000-ROM0.ctl", "c \$0000\n" );

# tier I run, 128K, the build in the tier I cache: banked code in bank 4
my $ic = "$r/integration/game";
my $i = "$r/integration/I-game-x";
write_file( "$i/jnext.out", "JNEXT command: jnext --load $ic/game.tap --map m\n" );
write_file( "$ic/build/generated/features.h", "#define BUILD_FEATURE_ZX_TARGET_128\n" );
write_file( "$ic/toolchain", "zcc container\n" );
write_file( "$ic/main.map", fn( '_eng_b', 0x8100, 'engine/src/a.c' ) . cst( '__code_compiler_tail', 0x8110 ) );
write_file( "$ic/engine/banked_code/banked_code.map", fn( '_bk1', 0xC000, 'engine/banked_code/common/k.c' )
    . fn( '_bk2', 0xC008, 'engine/banked_code/common/k.c' ) . cst( '__code_compiler_tail', 0xC010 ) );
write_file( "$i/coverage/C000-P08.ctl", "c \$C000\nu \$C008\n" );    # bank 4: _bk1
write_file( "$i/coverage/C000-P00.ctl", "u \$C000\nc \$C008\n" );    # bank 0 at 0xC008: not _bk2

# not U or I runs: their coverage covers _eng_b and must not count
for my $d ( "$r/perf/game", "$r/build/game\@build48" ) {
    write_file( "$d/jnext.out", "JNEXT command: jnext --load $u/game.tap\n" );
    write_file( "$d/coverage/8000-P04.ctl", "c \$8000\n" );
}
# a U run without coverage
write_file( "$r/prog/other\@48-sp1/jnext.out", "JNEXT command: jnext --load $u/game.tap\n" );

is( system( "perl $coverage --results $r >/dev/null" ), 0, 'coverage.pl: exit 0' );
my $c = slurp( "$r/coverage/report.txt" );
like( $c, qr/^# runs: 2 \(tier U 1, tier I 1\); 1 U\/I run\(s\) without coverage\/ not counted$/m, 'U and I runs only' );
like( $c, qr/^# toolchain: unknown \(1 U\)$/m, 'tier U toolchain unknown' );
like( $c, qr/^# toolchain: zcc container \(1 I\)$/m, 'tier I toolchain from the cache' );
like( $c, qr/^# engine functions: 6 in the builds, 3 covered, 3 not covered$/m, 'counts (game function ignored)' );
like( $c, qr/^# loader\/SUB exclusion: 3 executed block\(s\) dropped in 1 run\(s\)$/m, 'loader and SUB blocks dropped' );
my @unc = map { /^\s+(\S+)\s+(\S+)\s+in (\d+) run\(s\)(.*)$/ ? "$1 $2 $3$4" : () }
    split( /\n/, ( split( /^## engine functions with no executed block/m, $c ) )[1] // '' );
is_deeply( \@unc, [
    'engine/banked_code/common/k.c _bk2 1',
    'engine/src/a.c _eng_b 2',
    'engine/src/s.c _eng_sub 1, loader/SUB range only',
], 'uncovered: _bk2 (bank 0 is not bank 4), _eng_b (perf/build runs ignored), _eng_sub (SUB range only)' );
unlike( $c, qr/_eng_a|_eng_c000|_bk1 |_game_fn/, 'covered functions (one across 0xE000) and the game function not listed' );

isnt( system( "perl $coverage --results $tmp/empty --out $tmp/e.txt 2>/dev/null" ), 0, 'no run with coverage: error' );

########################################################################
# P-01: check.pl, host builds (#265)
########################################################################

my $kd = "$tmp/check";
# worst 5 000 000 (+25 % over its budget), avg 100 000 (on budget)
write_file( "$kd/run.log", join( '', map { "[jds F:1 C:1] $_\n" }
    'PERF P01 PART 100 10000000', 'PERF P01 MAX 5000000', 'PERF P01 LOOP 3000 2900', 'PERF P01 D54 1000 0',
    'PERF P02 TRK 10 1000 200', 'PERF P02 NOTRK 10 1000 200', 'PERF P06 HEAP 1000 1100 5 0', 'PERF END 6000' ) );
write_file( "$kd/budgets.txt", "threshold 15\ntoolchain v1-ctr\ng 4000000 100000\n" );
my @kargs = ( '--game', 'g', '--log', "$kd/run.log", '--budgets', "$kd/budgets.txt", '--heap-size', '200' );
sub p01 { my $o = `perl $check @_ 2>&1`; return $o =~ /^(CASE P-01-g \S+.*)$/m ? $1 : $o }
like( p01( @kargs, '--toolchain', "'zcc - Frontend - v1-ctr'" ), qr/^CASE P-01-g FAIL regression over 15%: worst \+25\.0%/,
    'over budget, the budgets\' toolchain: FAIL' );
like( p01( @kargs ), qr/^CASE P-01-g FAIL regression over 15%/, 'over budget, no --toolchain: FAIL' );
like( p01( @kargs, '--toolchain', "'zcc - Frontend - v2-host'" ),
    qr/^CASE P-01-g SKIP not judged, toolchain v2-host is not the budgets' v1-ctr \(#265\): over 15%: worst \+25\.0%/,
    'over budget, another toolchain: SKIP with the figures' );
write_file( "$kd/budgets2.txt", "threshold 15\ng 4000000 100000\n" );
isnt( system( "perl $check @kargs --budgets $kd/budgets2.txt >/dev/null 2>&1" ), 0, 'budgets without a toolchain line: error' );

# P-06: with JSP there is no heap (size 0), so nothing may allocate
my @jargs = map { $_ eq '200' ? '0' : $_ } @kargs;
sub p06 { my $o = `perl $check @_ 2>&1`; return $o =~ /^(CASE P-06-g \S+.*)$/m ? $1 : $o }
like( p06( @kargs ), qr/^CASE P-06-g PASS used=100 of 200 /, 'P-06: SP1, below the end of the heap: PASS' );
like( p06( @jargs ), qr/^CASE P-06-g FAIL no heap, allocations=5$/, 'P-06: allocations without a heap: FAIL' );
write_file( "$kd/run.log", slurp( "$kd/run.log" ) =~ s/P06 HEAP 1000 1100 5 0/P06 HEAP 0 0 0 0/r );
like( p06( @jargs ), qr/^CASE P-06-g PASS no heap, allocations=0$/, 'P-06: no heap and no allocation: PASS' );

done_testing();

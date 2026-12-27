#!/usr/bin/env perl
# T-loader-05: SUBs on the CPC 6128, tools/loadertool.pl --platform
# cpc-banked (doc/testing/TEST-PLAN.md §5.3, #422).
# The boot stage (engine/loader-cpc-banked/boot.asm) loads the SUBs with
# AMSDOS after the bank files, switches the firmware off and runs them, as
# the ZX 128 loader does, before it unpacks the program (#515).  For a game with
# SUBs loadertool writes <out>/boot_subs.inc, the boot stage's SUB code
# (boot_load_subs: open, direct read and abandon of SUB<n>.BIN at each
# LOAD_ADDRESS, n its order in GAME_CONFIG; boot_run_subs: each SUB run in
# GAME_CONFIG order with interrupts disabled, swapped or decompressed as on
# ZX 128, the gate array given back 0x8D and 0xC0 after each), and
# <out>/subs.txt, "<name> <load address> <file> <binary>" per SUB; a game
# without SUBs gets neither (nor the legacy asmloader.asm).  Checks, a
# rejection being a non-zero exit with a message naming the SUB:
#   - generation: RUN_ADDRESS inside the run range; nothing below boot_org
#     (0x0200: restart vectors and the boot stage's stack) or past 0xFFFF;
#     nothing loaded over AMSDOS's RAM, load_limit (0xA6FC) to 0xBFFF (but a
#     SUB may run there); SUBs overlapping each other as on ZX; COMPRESS=1
#     and ORG_ADDRESS other than LOAD_ADDRESS accepted;
#   - -c <boot.bin> (with main.bin.zx0, the packed program, in the input
#     directory), after the boot stage is assembled: nothing loaded over GAME
#     (boot_org to boot_org + boot.bin size), nothing decompressed or run
#     unswapped over it, a swapped SUB may run over the payload (the last
#     main.bin.zx0-size bytes of GAME) but not over the boot stage's code.
# The generated code also assembles with the real boot.asm (z88dk-z80asm,
# SKIP if absent), and Makefile-cpc-banked runs the -c check.
#
# The boot stage itself (#515; SKIP without z88dk):
#   - run in z88dk-ticks from the firmware's stack, 0xC000, inside the RAM
#     the program is unpacked to: the program is at 0x8000, byte for byte,
#     the screen 0x4000-0x7FFF is clear and 0x0038 has ei; ret;
#   - run there with stubs of the CAS calls, with banks and SUBs, and the
#     loading screen stage of both platforms: every file is closed with CAS IN
#     ABANDON, which leaves the disc motor on, but the last one of the 464
#     (tier C checks that the motor is off when the game runs);
#   - Makefile-cpc-banked's boot target takes a GAME that ends at 0x8000,
#     where it unpacks the program, and refuses one byte more; a packer that
#     fails leaves no main.bin.zx0;
#   - it makes the same checks, and the -c one, on boot_nr.bin, the boot stage
#     of the tape and of a loading screen, the longer one with WAIT_ANY_KEY,
#     and prints the end of the longer one;
#   - with the block of BTile cells shared by the datasets (#516): run in
#     z88dk-ticks, the block is at 0x0100, over where the boot stage was,
#     whole, and the rest as without it; the boot target counts it in GAME,
#     for its end and for the SUBs, and refuses a block below 0x0100 or
#     stack_top, above boot_org, or that ends above the dataset buffer.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use File::Copy qw( copy );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use BankTest qw( $ROOT make_loader_tree run_tool slurp write_file );

sub tree {
    return make_loader_tree( target => 48, main => 1, subs => [ @_ ] );
}

sub gen {
    my $dir = shift;
    my $res = run_tool( cwd => $dir,
        cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--platform', 'cpc-banked',
            '-i', 'build/generated', '-o', 'build/generated/asmloader' ] );
    for my $f ( qw( asmloader.asm loader.bas boot_subs.inc subs.txt ) ) {
        my $p = "$dir/build/generated/asmloader/$f";
        $res->{ $f } = -f $p ? slurp( $p ) : undef;
    }
    return $res;
}

sub run_gen { return gen( tree( @_ ) ); }

sub rejected {
    my ( $name, $sub, @subs ) = @_;
    my $res = run_gen( @subs );
    isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'}, qr/'$sub'/, "$name: message names SUB '$sub'" );
}

sub accepted {
    my ( $name, @subs ) = @_;
    my $res = run_gen( @subs );
    is( $res->{'status'}, 0, "$name: accepted" ) or diag( $res->{'err'} );
    ok( defined $res->{'boot_subs.inc'}, "$name: boot_subs.inc written" );
}

# -c: GAME of $boot bytes, its last $main bytes the payload.  main.bin, in
# the working directory as in a build, is bigger: it must not count
sub layout {
    my ( $boot, $main, @subs ) = @_;
    my $dir = tree( @subs );
    write_file( "$dir/boot.bin", 'b' x $boot );
    write_file( "$dir/build/generated/main.bin.zx0", 'm' x $main );
    write_file( "$dir/main.bin", 'm' x ( 2 * $main ) );
    return run_tool( cwd => $dir,
        cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--platform', 'cpc-banked',
            '-i', 'build/generated', '-c', 'boot.bin' ] );
}

# GAME at 0x0200-0x41FF: the boot stage's code 0x0200-0x02FF, the payload
# 0x0300-0x41FF
my ( $BOOT, $MAIN ) = ( 0x4000, 0x3F00 );

sub layout_rejected {
    my ( $name, $sub, @subs ) = @_;
    my $res = layout( $BOOT, $MAIN, @subs );
    isnt( $res->{'status'}, 0, "-c: $name: rejected" );
    like( $res->{'err'}, qr/'$sub'/, "-c: $name: message names SUB '$sub'" );
}

sub layout_accepted {
    my ( $name, @subs ) = @_;
    my $res = layout( $BOOT, $MAIN, @subs );
    is( $res->{'status'}, 0, "-c: $name: accepted" ) or diag( $res->{'err'} );
}

{
    my $res = run_gen();
    is( $res->{'status'}, 0, 'no SUBs: exit 0' ) or diag( $res->{'err'} );
    ok( !defined $res->{ $_ }, "no SUBs: no $_" ) for qw( boot_subs.inc subs.txt asmloader.asm loader.bas );
}

{
    my $res = run_gen( { name => 'one', size => 0x100, load => '0x6000' } );
    is( $res->{'status'}, 0, 'one SUB: exit 0' ) or diag( $res->{'err'} );
    ok( !defined $res->{ $_ }, "one SUB: no $_" ) for qw( asmloader.asm loader.bas );
    is( $res->{'subs.txt'}, "one 0x6000 SUB0.BIN sub_one.bin\n", 'one SUB: subs.txt' );
    my $want = <<'EOF';
boot_load_subs:
    ;; Load SUB 'one' from SUB0.BIN at 0x6000
    ld b,8
    ld hl,boot_sub_file_0
    ld de,0x6000
    call CAS_IN_OPEN
    jp nc,boot_error
    ld hl,0x6000
    call CAS_IN_DIRECT
    jp nc,boot_error
    call CAS_IN_ABANDON
    ret
boot_run_subs:
    ;; Run SUB 'one' with ints disabled
    di
    call 0x6000
    di
    ld bc,0x7F8D
    out (c),c
    ld bc,0x7FC0
    out (c),c
    ret
boot_sub_file_0:
    defm "SUB0.BIN"
EOF
    # the code, without comment-only lines, blank lines and end-of-line
    # comments (but the ";; Load"/";; Run" headers)
    my $got = join( '', map { ( /^\s*;; (?:Load|Run) SUB/ ? $_ : s/\s*;.*$//r ) . "\n" }
        grep { /\S/ and ( !/^\s*;/ or /^\s*;; (?:Load|Run) SUB/ ) } split( /\n/, $res->{'boot_subs.inc'} // '' ) );
    is( $got, $want, 'one SUB: boot_subs.inc: load, run with interrupts disabled, gate array 0x8D and 0xC0 after it' );
}

my @three = (
    { name => 'b', size => 0x100, load => '0x9000', org => '0x1400' },			# swapped
    { name => 'a', size => 0x200, zsize => 0x80, load => '$A000', org => '0x8000', compress => 1 },
    { name => 'c', size => 0x100, load => '24576', run => '0x6010' } );			# plain, 0x6000
{
    my $res = run_gen( @three );
    is( $res->{'status'}, 0, 'three SUBs: exit 0' ) or diag( $res->{'err'} );
    is( $res->{'subs.txt'}, "b 0x9000 SUB0.BIN sub_b.bin\na 0xa000 SUB1.BIN sub_a.bin.zx0\nc 0x6000 SUB2.BIN sub_c.bin\n",
        'three SUBs: subs.txt, the compressed binary for a' );
    my $inc = $res->{'boot_subs.inc'} // '';
    my ( $load, $run ) = $inc =~ /^boot_load_subs:\n(.*?)^boot_run_subs:\n(.*?)^\s+ret\n/sm;
    my @loads = ( $load // '' ) =~ /ld hl,(boot_sub_file_\d)\n.*?ld hl,(0x[0-9a-f]+)\n\s*call CAS_IN_DIRECT/sg;
    is_deeply( \@loads, [ qw( boot_sub_file_0 0x9000 boot_sub_file_1 0xa000 boot_sub_file_2 0x6000 ) ],
        'three SUBs: loaded in GAME_CONFIG order, each at its LOAD_ADDRESS (compressed: as stored)' );
    like( $inc, qr/^boot_sub_file_0:\n\s*defm "SUB0\.BIN"\n^boot_sub_file_1:\n\s*defm "SUB1\.BIN"\n^boot_sub_file_2:\n\s*defm "SUB2\.BIN"\n/m,
        'three SUBs: the file names' );
    # the run block as a trace
    my @trace;
    for ( split( /\n/, $run // '' ) ) {
        s/\s*;.*$//;
        next unless /\S/;
        s/^\s+//;
        push @trace, $_;
    }
    my $restore = [ 'di', 'ld bc,0x7F8D', 'out (c),c', 'ld bc,0x7FC0', 'out (c),c' ];
    is_deeply( \@trace, [
            'ld hl,0x9000', 'ld de,0x1400', 'ld bc,256', 'call memswap',
            'di', 'call 0x1400', @$restore,
            'ld hl,0x9000', 'ld de,0x1400', 'ld bc,256', 'call memswap',
            'ld hl,0xa000', 'ld de,0x8000', 'call dzx0_standard',
            'di', 'call 0x8000', @$restore,
            'di', 'call 0x6010', @$restore,
        ], 'three SUBs: run in GAME_CONFIG order: b swapped in and back, a decompressed, c in place at its RUN_ADDRESS; interrupts disabled, gate array restored after each' );
    is( scalar( () = $inc =~ /^memswap:/mg ), 1, 'three SUBs: one memswap routine' );
    unlike( $inc, qr/^dzx0_standard:/m, 'three SUBs: no dzx0_standard routine: boot.asm has it (#515)' );
    unlike( $inc, qr/\bei\b/, 'three SUBs: no ei' );

    # assembled with the real boot stage
    my $z80asm = grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} // '' );
    SKIP: {
        skip( 'z88dk-z80asm not on PATH', 2 ) unless $z80asm;
        my $dir = tree( @three );
        my $g = gen( $dir );
        write_file( "$dir/build/generated/main.bin.zx0", 'm' x 0x100 );
        write_file( "$dir/build/generated/boot_banks.inc", "boot_banks:\n\tdefb\t4\n\tdefc\tBOOT_NUM_BANKS = 1\n" );
        copy( "$ROOT/engine/loader-cpc-banked/boot.asm", "$dir/boot.asm" ) or die "copy: $!";
        my @asm = ( 'z88dk-z80asm', '-b', '-DBOOT_ORG=0x0200', '-DMAIN_ORG=0x8000', '-Ibuild/generated', "-I$ROOT" );
        my $with = run_tool( cwd => $dir, cmd => [ @asm, '-DBOOT_SUBS', '-Ibuild/generated/asmloader', '-o=with.bin', 'boot.asm' ] );
        is( $with->{'status'}, 0, 'three SUBs: boot.asm with BOOT_SUBS assembles' ) or diag( $with->{'out'} . $with->{'err'} );
        my $without = run_tool( cwd => $dir, cmd => [ @asm, '-o=without.bin', 'boot.asm' ] );
        ok( $without->{'status'} == 0 && -s "$dir/with.bin" > -s "$dir/without.bin",
            'three SUBs: and without BOOT_SUBS, shorter (no SUB code)' );
    }
}

# generation checks
accepted( 'SUB at boot_org', { name => 'a', size => 0x10, load => '0x0200' } );
rejected( 'SUB one byte below boot_org', 'a', { name => 'a', size => 0x10, load => '0x01FF' } );
rejected( 'SUB run one byte below boot_org', 'a', { name => 'a', size => 0x10, load => '0xC000', org => '0x01FF' } );
accepted( 'SUB ending at 0xFFFF', { name => 'a', size => 0x10, load => '0xFFF0' } );
rejected( 'SUB past 0xFFFF', 'a', { name => 'a', size => 0x10, load => '0xFFF1' } );
accepted( 'SUB loaded up to load_limit', { name => 'a', size => 0x10, load => '0xA6EC' } );
rejected( 'SUB loaded one byte over load_limit', 'a', { name => 'a', size => 0x10, load => '0xA6ED' } );
rejected( 'SUB loaded at 0xBFF0', 'a', { name => 'a', size => 0x10, load => '0xBFF0' } );
accepted( 'SUB loaded at 0xC000', { name => 'a', size => 0x10, load => '0xC000' } );
accepted( 'SUB swapped into AMSDOS RAM', { name => 'a', size => 0x100, load => '0xC000', org => '0xA700' } );
accepted( 'SUB decompressed into AMSDOS RAM', { name => 'a', size => 0x100, zsize => 0x80, load => '0xC000', org => '0xA700', compress => 1 } );
rejected( 'compressed SUB loaded over load_limit', 'a', { name => 'a', size => 0x100, zsize => 0x80, load => '0xA6A0', org => '0xC000', compress => 1 } );
accepted( 'RUN_ADDRESS at the last byte of the run range', { name => 'a', size => 0x100, load => '0x9000', org => '0x4000', run => '0x40FF' } );
rejected( 'RUN_ADDRESS past the run range', 'a', { name => 'a', size => 0x100, load => '0x9000', org => '0x4000', run => '0x4100' } );
rejected( 'RUN_ADDRESS in the load range, outside the run range', 'a', { name => 'a', size => 0x100, load => '0x9000', org => '0x4000', run => '0x9000' } );
rejected( 'overlapping SUBs', 'b',
    { name => 'a', size => 0x100, load => '0x6000' },
    { name => 'b', size => 0x100, load => '0x60FF' } );
accepted( 'touching SUBs',
    { name => 'a', size => 0x100, load => '0x6000' },
    { name => 'b', size => 0x100, load => '0x6100' } );
rejected( 'SUB decompressed over a later SUB', 'a',
    { name => 'a', size => 0x200, zsize => 0x80, load => '0x9000', org => '0x6000', compress => 1 },
    { name => 'b', size => 0x100, load => '0x6100' } );

# layout checks (-c): GAME 0x0200-0x41FF, code 0x0200-0x02FF, payload 0x0300-0x41FF
layout_accepted( 'SUB loaded right after GAME', { name => 'a', size => 0x10, load => '0x4200' } );
layout_rejected( 'SUB loaded over the end of GAME', 'a', { name => 'a', size => 0x10, load => '0x41FF' } );
layout_rejected( 'SUB loaded over the boot stage code', 'a', { name => 'a', size => 0x10, load => '0x0200' } );
layout_accepted( 'swapped SUB run over the payload', { name => 'a', size => 0x100, load => '0x9000', org => '0x1400' } );
layout_accepted( 'swapped SUB run from the payload start', { name => 'a', size => 0x100, load => '0x9000', org => '0x0300' } );
layout_rejected( 'swapped SUB run over the last byte of the code', 'a', { name => 'a', size => 0x100, load => '0x9000', org => '0x02FF' } );
layout_rejected( 'swapped SUB loaded over the payload', 'a', { name => 'a', size => 0x100, load => '0x1400', org => '0x9000' } );
layout_rejected( 'compressed SUB decompressed over the payload', 'a', { name => 'a', size => 0x100, zsize => 0x80, load => '0x9000', org => '0x1400', compress => 1 } );
layout_rejected( 'compressed SUB decompressed over the end of GAME', 'a', { name => 'a', size => 0x100, zsize => 0x80, load => '0x9000', org => '0x4101', compress => 1 } );
layout_accepted( 'compressed SUB decompressed right after GAME', { name => 'a', size => 0x100, zsize => 0x80, load => '0x9000', org => '0x4200', compress => 1 } );
{
    my $dir = tree( { name => 'a', size => 0x10, load => '0x9000' } );
    my $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--platform', 'cpc-banked', '-i', 'build/generated', '-c', 'missing.bin' ] );
    isnt( $res->{'status'}, 0, '-c: a missing boot stage binary: error' );
    $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--platform', 'cpc-banked', '-c', 'boot.bin' ] );
    isnt( $res->{'status'}, 0, '-c without -i: usage error' );
    like( $res->{'err'}, qr/usage/, '-c without -i: the usage message' );
}

# the boot stage run, and the boot target of Makefile-cpc-banked (#515)
SKIP: {
    my %has = map { my $t = $_; $t => scalar( grep { -x "$_/$t" } split( /:/, $ENV{'PATH'} // '' ) ) } qw( z88dk-z80asm z88dk-zx0 z88dk-ticks z88dk-appmake );
    my @missing = grep { !$has{ $_ } } sort keys %has;
    skip( "@missing not on PATH", 51 ) if @missing;

    # a program of 0x6000 bytes, up to 0xDFFF, over the firmware's stack
    my $dir = make_loader_tree( target => 48, main => 1, subs => [] );
    my $prog = join( '', map { pack( 'v', ( $_ * 40503 ) & 0xFFF0 ) } 1 .. 0x3000 );
    write_file( "$dir/main.bin", $prog );
    my $res = run_tool( cwd => $dir, cmd => [ 'z88dk-zx0', '-f', 'main.bin', 'build/generated/main.bin.zx0' ] );
    is( $res->{'status'}, 0, 'boot stage: the program packed' ) or diag( $res->{'err'} );
    write_file( "$dir/build/generated/boot_banks.inc", "boot_banks:\n\tdefc\tBOOT_NUM_BANKS = 0\n" );
    my $shared = join( '', map { pack( 'v', $_ * 40503 & 0xFFFF ) } 1 .. 0x400 );
    write_file( "$dir/build/generated/shared_btile_cells.bin", $shared );
    foreach my $case ( [ 'boot stage' ], [ 'boot stage, shared cells', '-DSHARED_BTILE_CELLS_BASE=0x0100' ] ) {
        my ( $name, @opts ) = @$case;
        # -DBOOT_NO_RESTART: the only firmware call without banks is CAS NOISY
        $res = run_tool( cwd => $dir, cmd => [ 'z88dk-z80asm', '-b', '-DBOOT_NO_RESTART', @opts, '-DBOOT_ORG=0x0200', '-DMAIN_ORG=0x8000',
            '-Ibuild/generated', "-I$ROOT", '-o=boot.bin', "$ROOT/engine/loader-cpc-banked/boot.asm" ] );
        is( $res->{'status'}, 0, "$name: assembles" ) or diag( $res->{'out'} . $res->{'err'} );
        my $ram = "\0" x 0x10000;
        substr( $ram, 0, 6 ) = pack( 'CvCv', 0x31, 0xC000, 0xC3, 0x0200 );	# ld sp,0xC000; jp 0x0200
        substr( $ram, 0x4000, 0x4000 ) = 's' x 0x4000;
        my $boot = slurp( "$dir/boot.bin" );
        substr( $ram, 0x0200, length( $boot ) ) = $boot;
        substr( $ram, 0xBC6B, 1 ) = "\xC9";					# CAS NOISY: ret
        write_file( "$dir/ram.in", $ram );
        unlink( "$dir/ram.out" );
        $res = run_tool( cwd => $dir, timeout => 60, cmd => [ 'z88dk-ticks', '-pc', '0', '-end', '8000', '-counter', '40000000', '-output', 'ram.out', 'ram.in' ] );
        $ram = -f "$dir/ram.out" ? slurp( "$dir/ram.out" ) : '';
        # it prints the T-states it ran: all 40000000 if it never got to 0x8000
        my ( $ticks ) = $res->{'out'} =~ /^(\d+)$/m;
        ok( defined $ticks && $ticks < 40000000, "$name: jumps to 0x8000" ) or diag( $res->{'out'} . $res->{'err'} );
        ok( substr( $ram, 0x8000, length( $prog ) ) eq $prog, "$name: the program is unpacked at 0x8000, whole" );
        ok( substr( $ram, 0x4000, 0x4000 ) eq "\0" x 0x4000, "$name: the screen is clear" );
        is( unpack( 'H*', substr( $ram, 0x0038, 2 ) ), 'fbc9', "$name: ei; ret at 0x0038" );
        ok( substr( $ram, 0x0100, length( $shared ) ) eq $shared, "$name: the block is at 0x0100, whole" ) if @opts;
    }

    # the calls that load the files, each stage run with stubs that write a
    # letter each: O open, D direct, A abandon, C close.  A file closed with
    # CLOSE turns the disc motor off, and the next one waits a second for it
    my $calls = sub {
        my ( $name, $src, $org, $next, @opts ) = @_;
        $res = run_tool( cwd => $dir, cmd => [ 'z88dk-z80asm', '-b', @opts, '-Ibuild/generated', '-Ibuild/generated/asmloader', "-I$ROOT", '-o=stage.bin', "$ROOT/$src" ] );
        is( $res->{'status'}, 0, "$name: assembles" ) or diag( $res->{'out'} . $res->{'err'} );
        my $ram = "\0" x 0x10000;
        substr( $ram, 0, 6 ) = pack( 'CvCv', 0x31, 0xC000, 0xC3, $org );	# ld sp,0xC000; jp $org
        my $stage = slurp( "$dir/stage.bin" );
        substr( $ram, $org, length( $stage ) ) = $stage;
        substr( $ram, $_, 1 ) = "\xC9" for 0xBC6B, 0xBC0E, 0xBC32, 0xBC38;	# CAS NOISY, SCR SET MODE, INK and BORDER: ret
        my %stub = ( 0xBC77 => 'O', 0xBC83 => 'D', 0xBC7D => 'A', 0xBC7A => 'C' );
        my $at = 0xF100;							# past the unpacked program, as the letters, from 0xF000
        foreach my $call ( sort keys %stub ) {
            substr( $ram, $call, 3 ) = pack( 'Cv', 0xC3, $at );
            # push hl; ld hl,(0xF0FE); ld (hl),letter; inc hl; ld (0xF0FE),hl; pop hl; scf; ret
            substr( $ram, $at, 14 ) = pack( 'CCvCaCCvCCC', 0xE5, 0x2A, 0xF0FE, 0x36, $stub{ $call }, 0x23, 0x22, 0xF0FE, 0xE1, 0x37, 0xC9 );
            $at += 16;
        }
        substr( $ram, 0xF0FE, 2 ) = pack( 'v', 0xF000 );
        write_file( "$dir/ram.in", $ram );
        unlink( "$dir/ram.out" );
        run_tool( cwd => $dir, timeout => 60, cmd => [ 'z88dk-ticks', '-pc', '0', '-end', sprintf( '%x', $next ), '-counter', '40000000', '-output', 'ram.out', 'ram.in' ] );
        $ram = -f "$dir/ram.out" ? slurp( "$dir/ram.out" ) : "\0" x 0x10000;
        return unpack( 'Z*', substr( $ram, 0xF000, 0xFE ) );
    };
    my @boot = ( 'engine/loader-cpc-banked/boot.asm', 0x0200, 0x8000, '-DBOOT_NO_RESTART', '-DBOOT_ORG=0x0200', '-DMAIN_ORG=0x8000' );
    write_file( "$dir/build/generated/boot_banks.inc", "boot_banks:\n\tdefb\t4,5\n\tdefc\tBOOT_NUM_BANKS = 2\n" );
    is( $calls->( 'files, two banks', @boot ), 'ODA' x 2, 'files, two banks: the motor stays on after each one' );
    # two SUBs that only return (swapped: their code is not in the RAM image)
    write_file( "$dir/build/generated/asmloader/boot_subs.inc",
        ( gen( tree( map { { name => $_, size => 0x10, load => $_ eq 'a' ? '0x5000' : '0x5100' } } qw( a b ) ) )->{'boot_subs.inc'} // '' ) =~ s/^(\s*)call 0x5[01]00$/$1nop/mgr );
    is( $calls->( 'files, two banks and two SUBs', @boot, '-DBOOT_SUBS' ), 'ODA' x 4, 'files, two banks and two SUBs: the motor stays on after each one' );
    write_file( "$dir/build/generated/loadscreen_inks.inc", "\tdefc\tLS_MODE = 1\n\tdefb\t0,1,2,3\n" );
    my @ls = ( 'engine/loader-cpc/loadscreen.asm', 0x0040, 0x0200, '-DLS_TAPE', '-DLS_ORG=0x0040', '-DLS_NEXT=0x0200' );
    is( $calls->( 'files, loading screen on the 6128', @ls, '-DLS_BOOT_STAGE' ), 'ODA' x 2, 'files, loading screen on the 6128: the motor stays on for the boot stage' );
    is( $calls->( 'files, loading screen on the 464', @ls ), 'ODAODC', 'files, loading screen on the 464: MAIN is the last, the motor goes off' );
    like( slurp( "$ROOT/Makefile-cpc-banked" ), qr/-DLS_BOOT_STAGE -DLS_ORG=(?s:.*)-DLS_TAPE -DLS_BOOT_STAGE -DLS_ORG=/, 'files: Makefile-cpc-banked builds both loading screen stages with -DLS_BOOT_STAGE' );
    unlike( slurp( "$ROOT/Makefile-cpc-flat" ), qr/LS_BOOT_STAGE/, 'files: and Makefile-cpc-flat does not' );

    # make boot, as in a build
    my $mk = tempdir( 'loader05-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    symlink( "$ROOT/$_", "$mk/$_" ) or die "symlink $_: $!" for qw( Makefile-cpc-banked Makefile.common etc external engine tools );
    my $features = "#define BUILD_FEATURE_CPC_MODE_1_MONO\n#define BUILD_FEATURE_GFX_BACKEND_JSP\n";
    write_file( "$mk/build/generated/features.h", $features );
    write_file( "$mk/main.bin", 'm' x 0x100 );
    my $make = sub {
        local %ENV = %ENV;
        delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL ) };
        return run_tool( cwd => $mk, env => { LANG => 'C' }, cmd => [ 'make', '-f', 'Makefile-cpc-banked', @_ ] );
    };
    my $game = sub {
        my ( $size, @vars ) = @_;
        write_file( "$mk/build/generated/main.bin.zx0", 'z' x $size );
        return $make->( 'boot', @vars );
    };
    $res = $game->( 1 );
    is( $res->{'status'}, 0, 'make boot: a small GAME' ) or diag( $res->{'out'} . $res->{'err'} );
    my $max = 0x8000 - 0x0200 - ( -s "$mk/build/generated/boot.bin" ) + 1;
    $res = $game->( $max );
    is( $res->{'status'}, 0, 'make boot: a GAME that ends at 0x7FFF' ) or diag( $res->{'out'} . $res->{'err'} );
    like( $res->{'out'}, qr/^  GAME: \$0200-\$7FFF \(the program: 256 bytes, $max packed\)$/m, 'make boot: its size report' );
    $res = $game->( $max + 1 );
    isnt( $res->{'status'}, 0, 'make boot: a GAME one byte longer: refused' );
    like( $res->{'out'}, qr/\*\* ERROR: build\/generated\/boot\.bin, [^\n]* ends at \$8001, past crt_org_code \$8000/, 'make boot: the message' );

    make_path( "$mk/build/generated/asmloader" );
    # the boot target with a SUB at the given address
    my $with_sub = sub {
        my ( $sub_addr, @vars ) = @_;
        my $addr = sprintf( '0x%04X', $sub_addr );
        write_file( "$mk/build/game_data/game_config/Game.gdata",
            "BEGIN_GAME_CONFIG\n\tNAME\tTest\n\tZX_TARGET\t48\n\tSINGLE_USE_BLOB\tNAME=late LOAD_ADDRESS=$addr\nEND_GAME_CONFIG\n" );
        write_file( "$mk/build/generated/sub_late.bin", 's' x 0x10 );
        my $g = gen( $mk );
        $g->{'status'} == 0 or die "loadertool: $g->{'err'}";
        return $game->( 0x100, @vars );
    };
    # where each boot stage ends
    my $end_of = sub { return 0x0200 + ( -s "$mk/build/generated/$_[0]" ); };

    $res = $with_sub->( 0x7000 );
    is( $res->{'status'}, 0, 'make boot: a SUB far from GAME' ) or diag( $res->{'out'} . $res->{'err'} );
    $res = $with_sub->( $end_of->( 'boot.bin' ) - 1 );
    ok( $res->{'status'} != 0 && $res->{'err'} =~ /'late'/, 'make boot: a SUB on the last byte of boot.bin: refused' );
    unlink( "$mk/build/game_data/game_config/Game.gdata" );

    # WAIT_ANY_KEY: boot_nr.bin is the longer one
    write_file( "$mk/build/generated/features.h", "$features#define BUILD_FEATURE_LOADING_SCREEN_WAIT_ANY_KEY\n" );
    $res = $game->( $max );
    isnt( $res->{'status'}, 0, 'make boot, WAIT_ANY_KEY: boot_nr.bin past 0x8000: refused' );
    is( $end_of->( 'boot.bin' ), 0x8000, 'make boot, WAIT_ANY_KEY: with boot.bin inside' );
    like( $res->{'out'}, qr/\*\* ERROR: build\/generated\/boot_nr\.bin, [^\n]* past crt_org_code \$8000/, 'make boot, WAIT_ANY_KEY: the message' );
    $res = $with_sub->( 0x7000 );
    my $nr_end = $end_of->( 'boot_nr.bin' );
    cmp_ok( $nr_end, '>', $end_of->( 'boot.bin' ), 'make boot, WAIT_ANY_KEY: boot_nr.bin is the longer one' );
    like( $res->{'out'}, qr/^  GAME: \$0200-\$@{[ sprintf( '%04X', $nr_end - 1 ) ]} /m, 'make boot, WAIT_ANY_KEY: the end it prints is that of boot_nr.bin' );
    $res = $with_sub->( $nr_end - 1 );
    ok( $res->{'status'} != 0 && $res->{'err'} =~ /'late'/, 'make boot, WAIT_ANY_KEY: a SUB on the last byte of boot_nr.bin: refused' )
        or diag( $res->{'out'} . $res->{'err'} );
    $res = $with_sub->( $nr_end );
    is( $res->{'status'}, 0, 'make boot, WAIT_ANY_KEY: a SUB right after boot_nr.bin' ) or diag( $res->{'out'} . $res->{'err'} );

    # the shared BTile cells (#516), in a game without SUBs
    my $shared_at = sub {	# what datagen leaves in game_data.h
        write_file( "$mk/build/generated/game_data.h", sprintf( "#define BUILD_SHARED_BTILE_CELLS_BASE     0x%04X\n#define BUILD_SHARED_BTILE_CELLS_MAXSIZE  2048\n#define BUILD_DATASET_BASE_ADDRESS        0x%04X\n",
            $_[0], $_[0] + 2048 ) );
    };
    unlink( "$mk/build/game_data/game_config/Game.gdata", glob( "$mk/build/generated/asmloader/*" ) );
    write_file( "$mk/build/generated/features.h", $features );
    $res = $game->( 0x100 );
    my $without = $end_of->( 'boot.bin' );
    write_file( "$mk/build/generated/shared_btile_cells.bin", $shared );
    $shared_at->( 0x0100 );
    $res = $game->( 0x100 );
    is( $res->{'status'}, 0, 'make boot, shared cells: a small GAME' ) or diag( $res->{'out'} . $res->{'err'} );
    my $with = $end_of->( 'boot.bin' );
    cmp_ok( $with, '>', $without + 0x800, 'make boot, shared cells: they are in GAME' );
    ok( index( slurp( "$mk/build/generated/$_" ), $shared ) > 0, "make boot, shared cells: and in $_" ) for qw( boot.bin boot_nr.bin );
    $res = $game->( $max - ( $with - $without ) );
    is( $res->{'status'}, 0, 'make boot, shared cells: a GAME that ends at 0x7FFF' ) or diag( $res->{'out'} . $res->{'err'} );
    is( $end_of->( 'boot.bin' ), 0x8000, 'make boot, shared cells: it does' );
    $res = $game->( $max - ( $with - $without ) + 1 );
    ok( $res->{'status'} != 0 && $res->{'out'} =~ /ends at \$8001, past crt_org_code \$8000/, 'make boot, shared cells: one byte longer: refused' );
    $with_sub->( 0x7000 );
    $with = $end_of->( 'boot.bin' );	# with the code of the SUBs
    $res = $with_sub->( $with );
    is( $res->{'status'}, 0, 'make boot, shared cells: a SUB right after GAME' ) or diag( $res->{'out'} . $res->{'err'} );
    $res = $with_sub->( $with - 1 );
    ok( $res->{'status'} != 0 && $res->{'err'} =~ /'late'/, 'make boot, shared cells: a SUB on its last byte: refused' );
    unlink( "$mk/build/game_data/game_config/Game.gdata" );
    # a dataset one byte longer than what the block leaves of the buffer: its
    # .bin is there, and make runs only the packing and the checks
    like( $make->( '--eval', "show-var: ; \@echo 'max=\$(DATASET_MAXSIZE)'", 'show-var' )->{'out'}, qr/^max=@{[ 0x30B3 - 0x0900 ]}$/m, 'shared cells: the largest dataset' );
    write_file( "$mk/zcc", "#!/bin/sh\nwhile [ \"\$1\" != -o ]; do shift; done\nhead -c @{[ 0x30B3 - 0x0900 + 1 ]} /dev/zero > \$2\n" );
    chmod( 0755, "$mk/zcc" );
    make_path( "$mk/build/generated/datasets/dataset_0.src" );
    $res = $make->( 'ZCC=./zcc', 'build/generated/datasets/dataset_0.bin' );
    ok( $res->{'status'} != 0 && $res->{'out'} =~ /\*\* ERROR: dataset_0\.bin \(10164b\) > DATASET_MAXSIZE \(10163b\): 1 bytes too many \(the shared BTile cells take 2048 of the buffer: their SIZE can be lower\): move screens/,
        'shared cells: a dataset one byte too long: the message' ) or diag( $res->{'out'} . $res->{'err'} );
    $shared_at->( 0x0201 );
    $res = $game->( 0x100 );
    isnt( $res->{'status'}, 0, 'make boot, shared cells above boot_org: refused' );
    like( $res->{'err'}, qr/the shared BTile cells go right above the stack, at 0x0201, but above boot_org 0x0200 the boot stage cannot copy them: lower memory_map\.cpc-banked\.stack_top\./, 'make boot, shared cells above boot_org: the message' );
    $shared_at->( 0x0200 );
    $res = $game->( 0x100 );
    is( $res->{'status'}, 0, 'make boot, shared cells at boot_org' ) or diag( $res->{'out'} . $res->{'err'} );
    unlink( "$mk/build/generated/game_data.h" );
    unlink( "$mk/build/generated/shared_btile_cells.bin" );

    unlink( "$mk/build/generated/main.bin.zx0" );
    write_file( "$mk/zx0", "#!/bin/sh\necho half > \"\$3\"\nexit 1\n" );
    chmod( 0755, "$mk/zx0" );
    $res = $make->( '-o', 'main.bin', 'ZX0=./zx0', 'build/generated/main.bin.zx0' );
    ok( $res->{'status'} != 0 && !-e "$mk/build/generated/main.bin.zx0", 'a packer that fails: error, no main.bin.zx0' );
}

# the build runs the check after assembling the boot stage, with the SUB code
like( slurp( "$ROOT/Makefile-cpc-banked" ),
    qr/^\tz88dk-z80asm [^\n]*\$\(if \$\(SUB_BINS\),-DBOOT_SUBS -I\$\(GENERATED_DIR_ASMLOADER\)\)[^\n]*\$\(BOOT_SRC\)\n(?:\t.*\n)*?\t\t\t\.\/tools\/loadertool\.pl --platform=cpc-banked -i \$\(GENERATED_DIR\) -c \$\$b \|\| exit 1;/m,
    'Makefile-cpc-banked: boot assembles the SUB code and runs loadertool -c on the boot stage' );

done_testing();

#!/usr/bin/env perl
# T-loader-04: SUBs on the CPC 464, tools/loadertool.pl --platform cpc-flat
# (doc/testing/TEST-PLAN.md §5.3, #364).
# A cpc-flat game with SUBs boots from a BASIC loader: loadertool writes it
# to <out>/loader.bas, an ASCII program (lines 10, 20..., CR LF, Ctrl-Z at
# the end) that keeps BASIC's variables below the lowest SUB (MEMORY), loads
# every SUB from SUB<n>.BIN (n its order in GAME_CONFIG) at LOAD_ADDRESS,
# CALLs each at RUN_ADDRESS in GAME_CONFIG order, then
# RUNs the main binary MAIN.  <out>/subs.txt lists the SUB files for
# Makefile-cpc-flat, "<name> <load address> <file>" per SUB in the same
# order.  <out>/loader-tape.bas is the tape's loader (#435): the same with
# '!' before each file name (no cassette messages) and RUN"!MAIN.  A game
# without SUBs gets none of these files.  A SUB must fit in the RAM
# BASIC leaves free, [0x1400, 0xA67C); it runs where it is loaded, so
# ORG_ADDRESS must be LOAD_ADDRESS, RUN_ADDRESS must be inside it, and
# COMPRESS=1 is rejected; overlapping SUBs are rejected as on ZX.  A
# rejection is a non-zero exit with a message naming the SUB.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_tool slurp );

sub run_cpc {
    my $dir = make_loader_tree( target => 48, main => 1, subs => [ @_ ] );
    my $res = run_tool( cwd => $dir,
        cmd => [ $^X, "$ROOT/tools/loadertool.pl", '--platform', 'cpc-flat',
            '-i', 'build/generated', '-o', 'build/generated/asmloader' ] );
    for my $f ( qw( asmloader.asm loader.bas loader-tape.bas subs.txt ) ) {
        my $p = "$dir/build/generated/asmloader/$f";
        $res->{ $f } = -f $p ? slurp( $p ) : undef;
    }
    return $res;
}

sub bas {
    my $n = 0;
    return join( '', map { $n += 10; "$n $_\r\n" } @_ ) . "\x1a";
}

sub rejected {
    my ( $name, $sub, @subs ) = @_;
    my $res = run_cpc( @subs );
    isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'}, qr/'$sub'/, "$name: message names SUB '$sub'" );
}

sub accepted {
    my ( $name, @subs ) = @_;
    my $res = run_cpc( @subs );
    is( $res->{'status'}, 0, "$name: accepted" ) or diag( $res->{'err'} );
    ok( defined $res->{'loader.bas'}, "$name: loader.bas written" );
}

{
    my $res = run_cpc();
    is( $res->{'status'}, 0, 'no SUBs: exit 0' ) or diag( $res->{'err'} );
    ok( defined $res->{'asmloader.asm'}, 'no SUBs: asmloader.asm written' );
    ok( !defined $res->{'loader.bas'}, 'no SUBs: no loader.bas' );
    ok( !defined $res->{'subs.txt'}, 'no SUBs: no subs.txt' );
    ok( !defined $res->{'loader-tape.bas'}, 'no SUBs: no loader-tape.bas' );
}

{
    my $res = run_cpc( { name => 'sp1buf', size => 0x100, load => '0x4000' } );
    is( $res->{'status'}, 0, 'one SUB: exit 0' ) or diag( $res->{'err'} );
    is( $res->{'loader.bas'}, bas( 'MEMORY &3FFF', 'LOAD"SUB0.BIN",&4000', 'CALL &4000', 'RUN"MAIN.' ),
        'one SUB: the BASIC loader' );
    is( $res->{'loader-tape.bas'}, bas( 'MEMORY &3FFF', 'LOAD"!SUB0.BIN",&4000', 'CALL &4000', 'RUN"!MAIN' ),
        'one SUB: the tape loader' );
    is( $res->{'subs.txt'}, "sp1buf 0x4000 SUB0.BIN\n", 'one SUB: subs.txt' );
}

{
    # GAME_CONFIG order b, a, c; a is the lowest; c runs past its start
    my $res = run_cpc(
        { name => 'b', size => 0x100, load => '0x6000' },
        { name => 'a', size => 0x100, load => '$2000' },
        { name => 'c', size => 0x100, load => '40960', run => '0xA010' } );
    is( $res->{'status'}, 0, 'three SUBs: exit 0' ) or diag( $res->{'err'} );
    is( $res->{'loader.bas'}, bas( 'MEMORY &1FFF',
            'LOAD"SUB0.BIN",&6000', 'LOAD"SUB1.BIN",&2000', 'LOAD"SUB2.BIN",&A000',
            'CALL &6000', 'CALL &2000', 'CALL &A010', 'RUN"MAIN.' ),
        'three SUBs: MEMORY below the lowest, all loaded, then run, in GAME_CONFIG order' );
    is( $res->{'loader-tape.bas'}, bas( 'MEMORY &1FFF',
            'LOAD"!SUB0.BIN",&6000', 'LOAD"!SUB1.BIN",&2000', 'LOAD"!SUB2.BIN",&A000',
            'CALL &6000', 'CALL &2000', 'CALL &A010', 'RUN"!MAIN' ),
        'three SUBs: the tape loader, in the same order' );
    is( $res->{'subs.txt'}, "b 0x6000 SUB0.BIN\na 0x2000 SUB1.BIN\nc 0xa000 SUB2.BIN\n", 'three SUBs: subs.txt' );
}

accepted( 'SUB at the lowest address', { name => 'a', size => 0x10, load => '0x1400' } );
rejected( 'SUB one byte below the lowest address', 'a', { name => 'a', size => 0x10, load => '0x13FF' } );
rejected( 'SUB at 0x0800', 'a', { name => 'a', size => 0x10, load => '0x0800' } );
accepted( 'SUB ending at HIMEM', { name => 'a', size => 0x10, load => '0xA66C' } );
rejected( 'SUB ending one byte past HIMEM', 'a', { name => 'a', size => 0x10, load => '0xA66D' } );
rejected( 'SUB in the screen', 'a', { name => 'a', size => 0x10, load => '0xD1ED' } );
rejected( 'compressed SUB', 'a', { name => 'a', size => 0x100, zsize => 0x80, load => '0x4000', org => '0x5000', compress => 1 } );
rejected( 'ORG_ADDRESS other than LOAD_ADDRESS', 'a', { name => 'a', size => 0x100, load => '0x4000', org => '0x5000' } );
accepted( 'ORG_ADDRESS equal to LOAD_ADDRESS', { name => 'a', size => 0x100, load => '0x4000', org => '0x4000' } );
accepted( 'RUN_ADDRESS at the last byte', { name => 'a', size => 0x100, load => '0x4000', run => '0x40FF' } );
rejected( 'RUN_ADDRESS past the SUB', 'a', { name => 'a', size => 0x100, load => '0x4000', run => '0x4100' } );
rejected( 'RUN_ADDRESS before the SUB', 'a', { name => 'a', size => 0x100, load => '0x4000', run => '0x3FFF' } );
rejected( 'overlapping SUBs', 'b',
    { name => 'a', size => 0x100, load => '0x4000' },
    { name => 'b', size => 0x100, load => '0x40FF' } );
accepted( 'touching SUBs',
    { name => 'a', size => 0x100, load => '0x4000' },
    { name => 'b', size => 0x100, load => '0x4100' } );

done_testing();

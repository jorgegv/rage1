#!/usr/bin/env perl
# T-loader-02: SUB overlap checks of tools/loadertool.pl
# (doc/testing/TEST-PLAN.md §5.3).  128K trees (tests/tools/lib/BankTest.pm)
# with main_CODE.bin of 18000 bytes, loaded at 0x8184 by the loader at 0x8000
# (so main is [0x8184, 0xC7D4)), and one 48K tree (loader at 0x5E00, main at
# 0x5F00).
#
# Ranges are half-open, [address, address + size): SUBs whose load ranges
# overlap are rejected, touching ones are accepted (D-16, fixed: #231).
# A compressed SUB decompresses to [ORG, ORG + size) before the SUBs after it
# have run (doc/design/SINGLE-USE-BLOBS.md: SUBs run in GAME_CONFIG order), so it
# must not intersect the load range of a later SUB (compressed or not: all
# SUBs are loaded before any runs; a swapped SUB is moved to its ORG range
# only while it runs, so that range does not count).  The loader loads main
# right after itself, then loads and runs every SUB before jumping to main
# (tools/loadertool.pl), so a SUB loaded or decompressed over the loader
# [loader ORG, main start) or over the main binary is rejected; a swapped
# SUB's ORG range is rejected over the loader (it is running) but accepted
# over main (the swap back restores it) (D-16, fixed: #231).  On
# 128K, banks are loaded into pages 1, 3, 4, 6 and 7 while SUBs are loaded
# with page 0 at 0xC000, so a SUB cannot overlap a bank and there is no bank
# case.  A rejection is a non-zero exit with a message naming the SUB.
# A SUB whose range ends exactly at the loader ORG touches the loader and is
# accepted: the BASIC stack sits right below the loader, so the loader moves
# SP to the main start before its first load (D-112, fixed: #275).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_loader_tree run_loadertool );

sub run_subs {
    return run_loadertool( make_loader_tree( target => 128, main => 18000, banks => { 1 => 100 }, subs => [ @_ ] ), 128 );
}

sub run_subs_48 {
    return run_loadertool( make_loader_tree( target => 48, main => 18000, subs => [ @_ ] ), 48 );
}

sub rejected {
    my ( $name, $sub, @subs ) = @_;
    my $res = run_subs( @subs );
    my $ok = isnt( $res->{'status'}, 0, "$name: rejected" );
    like( $res->{'err'}, qr/'$sub'/, "$name: message names SUB '$sub'" );
    return $ok;
}

sub accepted {
    my ( $name, @subs ) = @_;
    my $res = run_subs( @subs );
    is( $res->{'status'}, 0, "$name: accepted" );
    ok( defined $res->{'asm'}, "$name: asmloader.asm written" );
}

# load ranges
rejected( 'load ranges overlapping by one byte', 'b',
    { name => 'a', size => 0x100, load => '0x6000' },
    { name => 'b', size => 0x10,  load => '0x60FF' } );
rejected( 'load range inside another', 'b',
    { name => 'a', size => 0x400, load => '0x6000' },
    { name => 'b', size => 0x10,  load => '0x6100' } );
accepted( 'disjoint load ranges',
    { name => 'a', size => 0x100, load => '0x6000' },
    { name => 'b', size => 0x10,  load => '0x6200' } );
accepted( 'touching load ranges',
    { name => 'a', size => 0x100, load => '0x6000' },
    { name => 'b', size => 0x10,  load => '0x6100' } );
accepted( 'touching load ranges, compressed SUB first',
    { name => 'c', size => 0x400, zsize => 0x100, load => '0x6000', org => '0xD200', compress => 1 },
    { name => 'b', size => 0x10,  load => '0x6100' } );

# decompression of an earlier compressed SUB over a later SUB that runs in place
rejected( 'decompression starting inside a later SUB', 'z',
    { name => 'z', size => 1000, zsize => 100, load => '0x6000', org => '0xD200', compress => 1 },
    { name => 'p', size => 0x100, load => '0xD1ED' } );
{
    my $res = run_subs(
        { name => 'z', size => 0x1000, zsize => 100, load => '0x6000', org => '0xD000', compress => 1 },
        { name => 'p', size => 0x100, load => '0xD1ED' } );
    isnt( $res->{'status'}, 0, 'decompression covering a later SUB: rejected' );
    like( $res->{'err'}, qr/'z'.*'p'/, 'decompression covering a later SUB: message names SUBs \'z\' and \'p\'' );
}
rejected( 'decompression covering the load range of a later compressed SUB', 'z',
    { name => 'z', size => 0x1000, zsize => 100, load => '0x6000', org => '0xD000', compress => 1 },
    { name => 'c', size => 0x400, zsize => 0x100, load => '0xD100', org => '0xE000', compress => 1 } );
accepted( 'decompression over the ORG range of a later swapped SUB',
    { name => 'z', size => 0x1000, zsize => 100, load => '0x6000', org => '0xD000', compress => 1 },
    { name => 's', size => 0x200, load => '0x7000', org => '0xCF00' } );
accepted( 'decompression covering an earlier SUB',
    { name => 'p', size => 0x100, load => '0xD1ED' },
    { name => 'z', size => 0x1000, zsize => 100, load => '0x6000', org => '0xD000', compress => 1 } );
accepted( 'decompression touching a later SUB',
    { name => 'z', size => 1000, zsize => 100, load => '0x6000', org => '0xD200', compress => 1 },
    { name => 'p', size => 0x13, load => '0xD1ED' } );
accepted( 'decompression ending where a later SUB starts',
    { name => 'z', size => 0x100, zsize => 100, load => '0x6000', org => '0xD200', compress => 1 },
    { name => 'q', size => 0x10, load => '0xD300' } );

# loader and main binary
rejected( 'SUB loaded over the loader (0x8000)', 's', { name => 's', size => 0x200, load => '0x7F00' } );
rejected( 'SUB loaded over the main binary (0x8184..)', 's', { name => 's', size => 0x100, load => '0x9000' } );
rejected( 'SUB loaded over the end of the main binary', 's', { name => 's', size => 0x100, load => '0xC7D3' } );
accepted( 'SUB loaded touching the end of the main binary', { name => 's', size => 0x100, load => '0xC7D4' } );
rejected( 'compressed SUB decompressed over the loader', 'z',
    { name => 'z', size => 0x200, zsize => 100, load => '0x6000', org => '0x7F00', compress => 1 } );
rejected( 'compressed SUB decompressed over the main binary', 'z',
    { name => 'z', size => 0x1000, zsize => 100, load => '0x6000', org => '0xC000', compress => 1 } );
rejected( 'swapped SUB run over the loader', 's', { name => 's', size => 0x100, load => '0x6000', org => '0x8100' } );
accepted( 'swapped SUB run over the main binary', { name => 's', size => 0x100, load => '0x6000', org => '0x9000' } );

# a SUB ending exactly at the loader ORG: accepted, and the stack is moved
# out of its way, to the main start, before the first load (D-112, #275)
sub ends_at_loader {
    my ( $name, $res, $main ) = @_;
    is( $res->{'status'}, 0, "$name: accepted" );
    like( $res->{'asm'} // '', qr/^\s*di\s*\n(?:\s*(?:;[^\n]*)?\n)*\s*ld \(to_basic_sp\),sp\s*\n\s*ld sp,$main\s*$/mi,
        "$name: SP set to the main start before the first load" );
}
ends_at_loader( 'SUB loaded ending at the loader (0x8000)', run_subs( { name => 's', size => 0x100, load => '0x7F00' } ), '0x8184' );
ends_at_loader( 'compressed SUB decompressed ending at the loader (0x8000)',
    run_subs( { name => 'z', size => 0x2500, zsize => 100, load => '0xD1ED', org => '0x5B00', compress => 1 } ), '0x8184' );
ends_at_loader( 'swapped SUB run ending at the loader (0x8000)',
    run_subs( { name => 's', size => 0x100, load => '0x6000', org => '0x7F00' } ), '0x8184' );
ends_at_loader( '48K: SUB loaded ending at the loader (0x5E00)', run_subs_48( { name => 's', size => 0x300, load => '0x5B00' } ), '0x5f00' );
{
    my $res = run_subs_48( { name => 's', size => 0x100, load => '0x5E80' } );
    isnt( $res->{'status'}, 0, '48K: SUB loaded over the loader (0x5E00): rejected' );
    like( $res->{'err'}, qr/'s'.*loader/, '48K: SUB loaded over the loader: message names SUB \'s\' and the loader' );
    $res = run_subs_48( { name => 's', size => 0x100, load => '0x6000' } );
    isnt( $res->{'status'}, 0, '48K: SUB loaded over the main binary (0x5F00..): rejected' );
    like( $res->{'err'}, qr/'s'.*main binary/, '48K: SUB loaded over the main binary: message names SUB \'s\' and the main binary' );
    $res = run_subs_48( { name => 's', size => 0x100, load => '0xD1ED' } );
    is( $res->{'status'}, 0, '48K: SUB loaded above the main binary: accepted' );
}

done_testing();

#!/usr/bin/env perl
# T-loader-02: SUB overlap checks of tools/loadertool.pl
# (doc/testing/TEST-PLAN.md §5.3).  128K trees (tests/tools/lib/BankTest.pm)
# with main_CODE.bin of 18000 bytes, loaded at 0x8184 by the loader at 0x8000.
#
# Ranges are half-open, [address, address + size): SUBs whose load ranges
# overlap are rejected, touching ones are accepted (XFAIL D-16 for touching).
# A compressed SUB decompresses to [ORG, ORG + size) before the SUBs after it
# have run (doc/SINGLE-USE-BLOBS.md: SUBs run in GAME_CONFIG order), so it
# must not intersect the load range of a later SUB (compressed or not: all
# SUBs are loaded before any runs; a swapped SUB is moved to its ORG range
# only while it runs, so that range does not count).  A SUB loaded
# over the loader or over the main binary is rejected (XFAIL D-16).  On
# 128K, banks are loaded into pages 1, 3, 4, 6 and 7 while SUBs are loaded
# with page 0 at 0xC000, so a SUB cannot overlap a bank and there is no bank
# case.  A rejection is a non-zero exit with a message naming the SUB.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_loader_tree run_loadertool );

sub run_subs {
    return run_loadertool( make_loader_tree( target => 128, main => 18000, banks => { 1 => 100 }, subs => [ @_ ] ), 128 );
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
TODO: {
    local $TODO = 'D-16: touching ranges are treated as overlapping';
    accepted( 'touching load ranges',
        { name => 'a', size => 0x100, load => '0x6000' },
        { name => 'b', size => 0x10,  load => '0x6100' } );
}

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
TODO: {
    local $TODO = 'D-16: touching ranges are treated as overlapping';
    accepted( 'decompression touching a later SUB',
        { name => 'z', size => 1000, zsize => 100, load => '0x6000', org => '0xD200', compress => 1 },
        { name => 'p', size => 0x13, load => '0xD1ED' } );
}

# loader and main binary
TODO: {
    local $TODO = 'D-16: SUBs are not checked against the loader or the main binary';
    rejected( 'SUB loaded over the loader (0x8000)', 's', { name => 's', size => 0x200, load => '0x7F00' } );
    rejected( 'SUB loaded over the main binary (0x8184..)', 's', { name => 's', size => 0x100, load => '0x9000' } );
}

done_testing();

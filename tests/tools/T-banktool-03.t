#!/usr/bin/env perl
# T-banktool-03: tools/banktool.pl lays out 12 datasets within a time limit
# (doc/testing/TEST-PLAN.md §5.3) — XFAIL D-15: the permutation search has
# no early exit and visits all 12! orders.
#
# Dataset sizes: the 12 compressed sizes of tests/dataset_bank_optimizer
# (copied to fixtures/banktool/dataset-sizes.txt), with 8000 bytes of banked
# code and no codeset.  They fit in the input order, so a search that stops
# at the first valid layout finishes at once.  The run is killed after
# $limit seconds, so this test takes about that long while D-15 is open.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_bank_tree run_banktool layout_problems slurp );

my $limit = 5;	# seconds

my @sizes = grep { /^\d+$/ } split( /\s+/, slurp( "$FindBin::Bin/fixtures/banktool/dataset-sizes.txt" ) );
is( scalar( @sizes ), 12, 'fixture: 12 dataset sizes' );

my $tree = make_bank_tree( banked_code => 8000, datasets => { map { $_ => $sizes[ $_ ] } 0 .. $#sizes } );
my $res = run_banktool( $tree, timeout => $limit );
TODO: {
    local $TODO = 'D-15: banktool permutation search has no early exit (n! for n datasets)';
    ok( !$res->{'timed_out'}, sprintf( '12 datasets: finished within %d s (%.1f s)', $limit, $res->{'secs'} ) );
    is( $res->{'status'}, 0, '12 datasets: exit 0' );
    is_deeply( [ layout_problems( $tree, $res, datasets => [ 0 .. 11 ] ) ], [], '12 datasets: layout properties' );
}

done_testing();

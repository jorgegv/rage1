#!/usr/bin/env perl
# T-banktool-03: tools/banktool.pl lays out 16 datasets within a time limit,
# and reports a set of 16 datasets with no possible layout within it
# (doc/testing/TEST-PLAN.md §5.3; D-15, fixed in #230).
#
# Dataset sizes: the 12 compressed sizes of misc/experiments/dataset_bank_optimizer
# (copied to fixtures/banktool/dataset-sizes.txt) plus 4 datasets of 1000
# bytes, with 8000 bytes of banked code and no codeset.  They fit in the
# input order, so a search that stops at the first valid layout finishes at
# once (well under a second).  The full search is 16! (about 2e13) orders:
# days on any machine (12! already takes about 5 s), so the verdict does
# not depend on machine speed or load (#194).  The same holds for the two
# sets with no layout: a search that does not see that before trying the
# orders visits all 16! of them.  A run still going is killed after $limit
# seconds.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_bank_tree run_banktool layout_problems slurp );

my $limit = 3;	# seconds

my @sizes = grep { /^\d+$/ } split( /\s+/, slurp( "$FindBin::Bin/fixtures/banktool/dataset-sizes.txt" ) );
is( scalar( @sizes ), 12, 'fixture: 12 dataset sizes' );
push @sizes, ( 1000 ) x 4;

my $tree = make_bank_tree( banked_code => 8000, datasets => { map { $_ => $sizes[ $_ ] } 0 .. $#sizes } );
my $res = run_banktool( $tree, timeout => $limit );
ok( !$res->{'timed_out'}, sprintf( '16 datasets: finished within %d s (%.1f s)', $limit, $res->{'secs'} ) );
is( $res->{'status'}, 0, '16 datasets: exit 0' );
is_deeply( [ layout_problems( $tree, $res, datasets => [ 0 .. 15 ] ) ], [], '16 datasets: layout properties' );

# no layout: 80000 bytes of datasets, 73920 bytes free in the 5 banks; and
# one dataset bigger than a bank, the others small
for my $case ( [ 'total too big', ( 5000 ) x 16 ], [ 'one dataset too big', 16500, ( 1000 ) x 15 ] ) {
    my ( $name, @ds ) = @$case;
    my $t = make_bank_tree( banked_code => 8000, datasets => { map { $_ => $ds[ $_ ] } 0 .. $#ds } );
    my $r = run_banktool( $t, timeout => $limit );
    ok( !$r->{'timed_out'}, sprintf( '%s: finished within %d s (%.1f s)', $name, $limit, $r->{'secs'} ) );
    isnt( $r->{'status'}, 0, "$name: fails" );
    like( $r->{'err'}, qr/no dataset layout possible/, "$name: says there is no layout" );
}

done_testing();

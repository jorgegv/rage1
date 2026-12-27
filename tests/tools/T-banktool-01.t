#!/usr/bin/env perl
# T-banktool-01: bank layout of synthetic datasets and codesets by
# tools/banktool.pl (doc/testing/TEST-PLAN.md §5.3).
#
# Each case builds a temporary tree (tests/tools/lib/BankTest.pm) and checks
# the layout properties: bank binaries of at most 16384 bytes, only in the
# dataset/codeset/banked-code banks; bank 4 starts with banked_code.bin and
# codeset 0 starts bank 6; every dataset's dataset_info entry gives its size,
# and its bytes are at that offset of that bank's binary; no two binaries of a
# bank overlap and nothing else is in the bank; bank_bins.cfg lists each
# dataset and codeset once, in the bank that holds it.  Layouts that cannot
# fit make banktool die with a message.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_bank_tree run_banktool layout_problems );

# runs banktool on a tree and checks the layout properties
sub layout_ok {
    my ( $name, %o ) = @_;
    my $tree = make_bank_tree( %o );
    my $res = run_banktool( $tree );
    is( $res->{'status'}, 0, "$name: exit 0" ) or diag( $res->{'err'} );
    my @p = layout_problems( $tree, $res,
        datasets => [ sort { $a <=> $b } keys %{ $o{'datasets'} || {} } ],
        codesets => [ sort { $a <=> $b } keys %{ $o{'codesets'} || {} } ] );
    is_deeply( \@p, [], "$name: layout properties" );
    return $res;
}

# runs banktool on a tree that cannot be laid out
sub dies_ok {
    my ( $name, $msg, %o ) = @_;
    my $res = run_banktool( make_bank_tree( %o ) );
    isnt( $res->{'status'}, 0, "$name: non-zero exit" );
    like( $res->{'err'}, $msg, "$name: message" );
}

######## layouts that fit

# a typical game: banked code, codeset 0 and five datasets
layout_ok( 'typical',
    banked_code => 6000, codesets => { 0 => 3000 },
    datasets => { 0 => 7000, 1 => 5000, 2 => 9000, 3 => 3000, 4 => 8000 } );

# datasets sharing bank 4 with the banked code and bank 6 with codeset 0,
# forced by the sizes in any bank order: the three 16000s fit only the empty
# banks 1, 3, 7; then the 12000 fits only bank 6 (14384 free) and the 6000
# only bank 4 (6384 free)
my $res = layout_ok( 'shared banks',
    banked_code => 10000, codesets => { 0 => 2000 },
    datasets => { 0 => 16000, 1 => 16000, 2 => 16000, 3 => 6000, 4 => 12000 } );
is_deeply( [ @{ $res->{'info'}[3] }{ qw( bank offset ) } ], [ 4, 10000 ], 'shared banks: the 6000 follows the banked code in bank 4' );
is_deeply( [ @{ $res->{'info'}[4] }{ qw( bank offset ) } ], [ 6, 2000 ], 'shared banks: the 12000 follows codeset 0 in bank 6' );

# banks 4 and 6 full: six datasets fill banks 1, 3 and 7 exactly, which only
# some orders achieve (in input order, the 6th dataset does not fit)
$res = layout_ok( 'exact fit',
    banked_code => 16384, codesets => { 0 => 16384 },
    datasets => { 0 => 10000, 1 => 10000, 2 => 10000, 3 => 6384, 4 => 6384, 5 => 6384 } );
is_deeply( { map { $_ => length( $res->{'banks'}{ $_ } ) } keys %{ $res->{'banks'} } },
    { 1 => 16384, 3 => 16384, 4 => 16384, 6 => 16384, 7 => 16384 }, 'exact fit: every bank full' );

# no codesets
$res = layout_ok( 'no codesets', banked_code => 1000, datasets => { 0 => 100, 1 => 200 } );
ok( !defined( $res->{'banks'}{6} ), 'no codesets: no bank_6.bin' );

######## layouts that cannot fit

dies_ok( 'codeset over 16384 bytes', qr/codeset_0\.bin is too big/,
    banked_code => 1000, codesets => { 0 => 16385 }, datasets => { 0 => 100 } );
dies_ok( 'two codesets (1 codeset bank)', qr/too many codesets/,
    banked_code => 1000, codesets => { map { $_ => 100 } 0 .. 1 }, datasets => { 0 => 100 } );
dies_ok( 'datasets over the free space', qr/no dataset layout possible .*: the datasets have 80000 bytes packed, 1080 more than what is free \(78920\); try SCREEN_STORE CELLMAP/,
    banked_code => 3000, datasets => { map { $_ => 16000 } 0 .. 4 } );
dies_ok( 'dataset over 16384 bytes', qr/no dataset layout possible .*: the largest dataset has 16385 bytes packed, 1 more than the largest free space \(16384\); try/,
    banked_code => 1000, datasets => { 0 => 100, 1 => 16385 } );

dies_ok( 'datasets that fit only in pieces', qr/no dataset layout possible .*: the datasets have 63000 bytes packed and there are 65536 free, but no order of them fits in the pieces/,
    banked_code => 16384, datasets => { map { $_ => 9000 } 0 .. 6 } );
dies_ok( 'no datasets', qr/no dataset layout possible .*: there are no datasets, as no screen has a DATASET$/, banked_code => 1000 );

done_testing();

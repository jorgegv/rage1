#!/usr/bin/env perl
# T-banktool-02: tools/banktool.pl output is deterministic, and a gap in the
# dataset numbering is handled (doc/testing/TEST-PLAN.md §5.3).
#
#  - determinism: the same inputs, run with PERL_HASH_SEED 0..5, give the
#    same bank_bins.cfg, dataset_info.asm and bank binaries;
#  - gap: datagen names datasets after the DATASET= values of the screens,
#    so datasets 0, 1, 3 (no 2) or 1, 2 (no 0) are valid inputs.  They are
#    handled: exit 0, nothing on stderr, the datasets present laid out
#    correctly, bank_bins.cfg listing only them, and dataset_info keeping
#    one well-formed entry per number up to the highest, since the engine
#    indexes it by dataset number (dataset.c).  A missing number gets the
#    entry of the lowest dataset present, so activating it decompresses a
#    valid dataset (init_datasets() always activates dataset 0).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( make_bank_tree run_banktool layout_problems );

######## determinism

my %inputs = ( banked_code => 3000, codesets => { 0 => 2000 },
    datasets => { 0 => 7000, 1 => 7100, 2 => 7200, 3 => 7300, 4 => 7400 } );
my %out;
for my $seed ( 0 .. 5 ) {
    my $tree = make_bank_tree( %inputs );
    my $res = run_banktool( $tree, env => { PERL_HASH_SEED => $seed } );
    is( $res->{'status'}, 0, "seed $seed: exit 0" );
    is_deeply( [ layout_problems( $tree, $res, datasets => [ 0 .. 4 ], codesets => [ 0 ] ) ], [],
        "seed $seed: layout properties" );
    push @{ $out{'cfg'} }, $res->{'cfg'};
    push @{ $out{'info'} }, BankTest::slurp( "$tree->{dir}/out/dataset_info.asm" );
    push @{ $out{'banks'} }, join( '|', map { "$_=" . unpack( 'H*', $res->{'banks'}{ $_ } ) } sort keys %{ $res->{'banks'} } );
}
my $same = sub { my $l = shift; return scalar( grep { $_ ne $l->[0] } @$l ) == 0 };
ok( $same->( $out{'banks'} ), 'bank binaries: the same for every hash seed' );
ok( $same->( $out{'info'} ), 'dataset_info.asm: the same for every hash seed' );
ok( $same->( $out{'cfg'} ), 'bank_bins.cfg: the same for every hash seed' );

######## gap in the dataset numbering

# [ datasets present, missing number, lowest present ]
for my $case ( [ [ 0, 1, 3 ], 2, 0 ], [ [ 1, 2 ], 0, 1 ] ) {
    my ( $present, $missing, $lowest ) = @$case;
    my $name = 'datasets ' . join( ', ', @$present );
    my $tree = make_bank_tree( banked_code => 3000, codesets => { 0 => 2000 },
        datasets => { map { ( $_ => 4000 + 100 * $_ ) } @$present } );
    my $res = run_banktool( $tree );
    is( $res->{'status'}, 0, "$name: exit 0" );
    is( $res->{'err'}, '', "$name: nothing on stderr (no Perl warnings)" );
    is_deeply( [ layout_problems( $tree, $res, datasets => $present, codesets => [ 0 ] ) ], [],
        "$name: layout, dataset_info entries and bank_bins.cfg correct" );
    unlike( $res->{'cfg'} // '', qr/^dataset\s+\d+\s+\S+\s+(?:\d+\s+)*$missing\b/m, "$name: bank_bins.cfg: no dataset $missing" );
    ok( $res->{'info'}[ $lowest ] && defined $res->{'info'}[ $lowest ]{'size'}
            && $res->{'info'}[ $lowest ]{'size'} > 0, "$name: dataset_info: dataset $lowest has a real entry" );
    is_deeply( $res->{'info'}[ $missing ], $res->{'info'}[ $lowest ],
        "$name: dataset_info: missing dataset $missing has the entry of dataset $lowest" );
}

done_testing();

#!/usr/bin/env perl
# T-banktool-02: tools/banktool.pl output is deterministic, and a gap in the
# dataset numbering is handled or rejected (doc/testing/TEST-PLAN.md §5.3).
#
#  - determinism: the same inputs, run with PERL_HASH_SEED 0..5, give the
#    same bank_bins.cfg, dataset_info.asm and bank binaries;
#  - gap: datagen names datasets after the DATASET= values of the .gdata,
#    so datasets 0, 1, 3 (no 2) is a possible input.  It is handled (exit 0,
#    no Perl warnings, datasets 0, 1, 3 laid out correctly and bank_bins.cfg
#    listing only them) or rejected (non-zero exit and a message naming the
#    missing dataset or the gap).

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
TODO: {
    local $TODO = 'D-47 (#188): bank_bins.cfg line order follows Perl hash order (banktool.pl "keys %$bank_layout")';
    ok( $same->( $out{'cfg'} ), 'bank_bins.cfg: the same for every hash seed' );
}

######## gap in the dataset numbering

my $tree = make_bank_tree( banked_code => 3000, codesets => { 0 => 2000 },
    datasets => { 0 => 4000, 1 => 4100, 3 => 4300 } );
my $res = run_banktool( $tree );
my $verdict;
if ( $res->{'status'} != 0 ) {
    $verdict = $res->{'err'} =~ /dataset.*\b2\b|gap|missing/i ? '' : "rejected without naming the gap: $res->{err}";
} else {
    my @p = layout_problems( $tree, $res, datasets => [ 0, 1, 3 ], codesets => [ 0 ] );
    push @p, "stderr: $res->{err}" if $res->{'err'} ne '';
    $verdict = join( '; ', @p );
}
TODO: {
    local $TODO = 'D-48 (#189): a gap in the dataset numbering is laid out with Perl warnings and listed in bank_bins.cfg';
    is( $verdict, '', 'datasets 0, 1, 3: handled or rejected' );
}

done_testing();

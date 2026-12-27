#!/usr/bin/env perl
# T-loader-06: the block of BTile cells shared by the datasets, in the build of
# a ZX 128 game (Makefile-zx128; doc/SHARED-BTILE-CELLS.md, doc/testing/TEST-PLAN.md
# §5.3).
#
# datagen leaves the block in build/generated/shared_btile_cells.bin.  The build
# stores it as one more dataset, and init_datasets() copies it to its address
# (I-default_jsp-tileblock runs that).  The rules run in a temporary build tree,
# with datasets 0, 2 and 10 and a block:
#   -dataset  the block is dataset 11, after the last one and not in a gap:
#             packed, it unpacks to the block, and its .bin.save, which
#             'make mem' and B-12 read, is the block; it is in the list of
#             datasets, and the engine is compiled with its number, its
#             address and its size
#   -none     without a block there is no dataset more, and no define
#   -buffer   a block as big as the dataset buffer is accepted, and one with a
#             byte more stops the build
#   -map      the check of the end of the program (T-make-05) gets the address
#             and the size that datagen leaves in game_data.h, and the place of the block is
#             printed; without a block, neither

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

my $tmp = tempdir( 'loader06-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n" for qw( Makefile-zx128 Makefile.common lib etc external tools engine );
my $gen = "$tmp/build/generated";
make_path( map { "$gen/datasets/dataset_$_.src" } 0, 2, 10 );
# game_data.h, with a block of at most $size bytes at 0xE240, if given
sub game_data_h {
    my $size = shift;
    write_file( "$gen/game_data.h", "#define	BUILD_MAX_DATASET_SIZE			3000\n"
        . ( $size ? "#define BUILD_SHARED_BTILE_CELLS_BASE     0xE240\n#define BUILD_SHARED_BTILE_CELLS_MAXSIZE  $size\n" : '' ) );
}
game_data_h();
write_file( "$tmp/main.map", slurp( "$FindBin::Bin/fixtures/make-05/128-jsp.map" ) );
my $block = "$gen/shared_btile_cells.bin";
my $zx0 = 'build/generated/datasets/dataset_11.zx0';

# runs make in the tree
sub run_make {
    return run_tool( cwd => $tmp, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' },
        cmd => [ 'make', '-s', '-f', 'Makefile-zx128', 'BUILD_GFX_BACKEND=jsp', @_ ] );
}

# the words of a make variable
sub words {
    my $r = run_make( '--eval', "show-var: ; \@echo '\$($_[0])'", 'show-var', @_[ 1 .. $#_ ] );
    is( $r->{'status'}, 0, "make shows $_[0]" ) or diag( $r->{'err'} );
    return split( ' ', $r->{'out'} );
}

######## -none

is( scalar( grep { /dataset_11/ } words( 'ZX0_DATASETS' ) ), 0, 'T-loader-06-none: no dataset more' );
is( scalar( grep { /SHARED_BTILE/ } words( 'CFLAGS' ) ), 0, 'T-loader-06-none: no define' );
{
    my $r = run_make( 'zx-map-check' );
    is( $r->{'status'}, 0, 'T-loader-06-map: without a block' ) or diag( $r->{'out'} . $r->{'err'} );
    like( $r->{'out'}, qr/ bytes free below JSP data at \$E840$/m, 'T-loader-06-map: without a block, the limit is JSP\'s data' );
    unlike( $r->{'out'}, qr/shared BTile cells/, 'T-loader-06-map: without a block, it is not named' );
}

######## -dataset

my $cells = BankTest::bytes( 6, 1500 );
game_data_h( 1536 );
write_file( $block, $cells );
is_deeply( [ sort( words( 'ZX0_DATASETS' ) ) ], [ sort map { "build/generated/datasets/dataset_$_.zx0" } 0, 2, 10, 11 ],
    'T-loader-06-dataset: the block is dataset 11' );
is_deeply( [ sort grep { /SHARED_BTILE/ } words( 'CFLAGS' ) ],
    [ '-DSHARED_BTILE_CELLS_BASE=0xE240', '-DSHARED_BTILE_CELLS_DATASET=11', '-DSHARED_BTILE_CELLS_SIZE=1500' ],
    'T-loader-06-dataset: the defines of the engine: its number, its address and its real size' );
{
    my $r = run_make( $zx0 );
    is( $r->{'status'}, 0, 'T-loader-06-dataset: make packs it' ) or diag( $r->{'out'} . $r->{'err'} );
    is( system( "z88dk-dzx0 -f '$tmp/$zx0' '$tmp/unpacked' >/dev/null 2>&1" ), 0, 'T-loader-06-dataset: it is a ZX0 stream' );
    ok( -e "$tmp/unpacked" && slurp( "$tmp/unpacked" ) eq $cells, 'T-loader-06-dataset: it unpacks to the block' );
    ok( -e "$gen/datasets/dataset_11.bin.save" && slurp( "$gen/datasets/dataset_11.bin.save" ) eq $cells, 'T-loader-06-dataset: dataset_11.bin.save' );
}

######## -map

{
    my $r = run_make( 'zx-map-check' );
    is( $r->{'status'}, 0, 'T-loader-06-map: the block between the program and JSP\'s data' ) or diag( $r->{'out'} . $r->{'err'} );
    like( $r->{'out'}, qr/ bytes free below the shared BTile cells at \$E240$/m, 'T-loader-06-map: the limit is the block' );
    like( $r->{'out'}, qr/^  shared BTile cells: \$E240-\$E81B \(1500 bytes of 1536\)$/m, 'T-loader-06-map: its place is printed' );
    game_data_h( 1537 );
    $r = run_make( 'zx-map-check' );
    game_data_h( 1536 );
    isnt( $r->{'status'}, 0, 'T-loader-06-map: the whole size counts: one byte into JSP\'s data fails' );
    like( $r->{'out'}, qr/the shared BTile cells, 1537 bytes at \$E240, end 1 bytes into JSP data at \$E840/, 'T-loader-06-map: the message' );
}

######## -buffer

foreach my $c ( [ 3000, 1 ], [ 3001, 0 ] ) {
    my ( $size, $ok ) = @$c;
    unlink( glob( "$gen/datasets/dataset_11.*" ) );
    write_file( $block, BankTest::bytes( 7, $size ) );
    my $r = run_make( $zx0 );
    is( !$r->{'status'}, !!$ok, "T-loader-06-buffer: a block of $size bytes and a buffer of 3000: " . ( $ok ? 'accepted' : 'refused' ) )
        or diag( $r->{'out'} . $r->{'err'} );
    like( $r->{'out'}, qr/\*\* ERROR: the shared BTile cells \(3001 bytes\) go through the dataset buffer, which has 3000 bytes: lower the SIZE of SHARED_BTILE_CELLS \(doc\/SHARED-BTILE-CELLS\.md\)$/m, 'T-loader-06-buffer: the message' )
        if not $ok;
}

done_testing();

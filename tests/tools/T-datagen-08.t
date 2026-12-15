#!/usr/bin/env perl
# T-datagen-08: dataset size limit (doc/testing/TEST-PLAN.md §5.1)
#
# BUILD_MAX_DATASET_SIZE (game_data.h) must equal the limit tier B's B-04
# checks every dataset_N.bin.save against: IV_TABLE_ADDR - 0x5B00 - heap
# size.  B-04 (task 13) is not built yet; the limit is derived here the way
# §4 says B-04 will: the IV table address is interrupts_128.iv_table_addr in
# etc/rage1-config.yml, the dataset base is BANKED_DATASET_BASE_ADDRESS
# (engine/include/rage1/dataset.h), and the heap size is the heap_init() size
# (the heap sits just below the IV table, engine/src/memory.c), computed here
# from the fixture with the formula T-datagen-07 checks (20 + 26 * sprites +
# 30 * sprite chars; hero 1x1 and one 1x1 enemy: 2 sprites, 8 chars).  B-08
# also requires that size to equal BUILD_MAX_HEAP_SPRITE_USAGE: checked too.
#
# D-01 (fixed, #219): datagen used base_code_address (0x8184) instead of the
# IV table (0x8000) as the top of the free area, a limit 388 bytes too large.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen add_lines edit_file slurp );
use Test::More;
use YAML qw( LoadFile );

my $root = "$FindBin::Bin/../..";
my $cfg  = LoadFile( "$root/etc/rage1-config.yml" );
my $iv   = $cfg->{'interrupts_128'}{'iv_table_addr'};
$iv = hex( $iv ) if $iv =~ /^0x/i;
# the ZX value: the cpc-banked fallback (in the #ifdef BUILD_FEATURE_PLATFORM_CPC_BANKED
# branch, before its #else) is dropped first; defines may be indented
my $dataset_h = slurp( "$root/engine/include/rage1/dataset.h" );
$dataset_h =~ s/^\s*#\s*ifdef\s+BUILD_FEATURE_PLATFORM_CPC_BANKED\b.*?^\s*#\s*else\b[^\n]*\n//ms;
my ( $base ) = $dataset_h =~ /^\s*#\s*define\s+BANKED_DATASET_BASE_ADDRESS\s+(0x[0-9A-Fa-f]+|\d+)\s*$/m;
ok( defined $base, 'BANKED_DATASET_BASE_ADDRESS found in dataset.h' );
$base = hex( $base ) if ( $base // '' ) =~ /^0x/i;

my $t = make_game();
edit_file( $t, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tZX_TARGET\t128" );
add_lines( $t, 'map/Main.gdata', 'END_SCREEN', 'ENEMY NAME=E1 SPRITE=Hero COLOR=INK_RED MOVEMENT=LINEAR XMIN=8 YMIN=8 XMAX=100 YMAX=8 '
    . 'INITX=8 INITY=8 DX=1 DY=0 SPEED_DELAY=1 ANIMATION_DELAY=2 SEQUENCE_DELAY=1' );
my $res = run_datagen( $t );
is( $res->{status}, 0, 'datagen exits 0' ) or diag( $res->{err} );
my $h = slurp( "$res->{gen}/game_data.h" );
my ( $heap_got ) = $h =~ /^#define\s+BUILD_MAX_HEAP_SPRITE_USAGE\s+(\d+)\s*$/m;
my ( $max_got )  = $h =~ /^#define\s+BUILD_MAX_DATASET_SIZE\s+(\d+)\s*$/m;

my $heap = 20 + 26 * 2 + 30 * 8;
is( $heap_got, $heap, 'T-datagen-08-heap: BUILD_MAX_HEAP_SPRITE_USAGE is the heap size' );
is( $max_got, $iv - $base - $heap, sprintf( 'T-datagen-08: BUILD_MAX_DATASET_SIZE = 0x%04X - 0x%04X - %d', $iv, $base // 0, $heap ) );

done_testing();

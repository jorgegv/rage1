#!/usr/bin/env perl
# T-mem-01: the cpc6128 memory report, tools/mem-summary-cpc6128.sh, and the
# 'mem' rule that picks it (#424)
#
# The script runs in a temporary build tree: its own etc/rage1-config.yml
# (memory_map.cpc-banked, banking.cpc-banked), a main.map with the symbols
# it reads, and the files banktool and the build leave
# (build/generated/bank_bins.cfg, bank_<n>.bin, datasets/dataset_<n>.bin and
# .zx0, codesets/codeset_<n>.bin, engine/banked_code/banked_code.bin):
#   -prog   the program rows from main.map, FREE up to 0xFFFF
#   -low    map S as built by #412: the stack (256 bytes) just below JSP's
#           tables; the buffer holds the largest dataset, and the largest
#           allowed reaches the stack; 0x0040-0x00FF is free
#   -low415 the layout of #415: the stack (192 bytes) at 0x0040-0x00FF,
#           below the buffer, whose largest allowed reaches JSP's tables
#   -shared the block of BTile cells shared by the datasets (#516): its row,
#           between the stack and the buffer, moved up to 0x0900, both where
#           build/generated/game_data.h says
#   -shared-zx  the same block on the ZX 128, tools/mem-summary-<jsp|sp1>-128.sh:
#           its row, below the sprite library's data, counted in TOTAL; none
#           without a block
#   -cellmaps  with the cell maps (#530): the row of their low memory, below
#           JSP's tables, up to which the largest dataset is allowed, and
#           their bytes in a bank
#   -cellmaps-zx  the same on the ZX 128: their low memory, at the end of the
#           dataset buffer, and their bytes in bank 4 and in another
#   -banks  each bank of the config: the banked code in bank 4, the codeset
#           and datasets banktool put in each, USED the size of bank_<n>.bin,
#           an empty bank all FREE
#   -config the merged configuration of a game with its own rage1-config.yml
#           (build/generated/rage1-config.yml) is read, not etc/rage1-config.yml
#   -nosym  a map without REGISTER_SP: exits non-zero, naming it
#   -rule   'make mem' (Makefile.common, with stub scripts) runs the cpc6128
#           script for BUILD_FEATURE_PLATFORM_CPC_BANKED, the cpc464 one for
#           BUILD_FEATURE_PLATFORM_CPC464, and mem-summary-<gfx>-<target>.sh
#           otherwise

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

# a build tree for the layout; returns its directory
sub tree {
    my ( %o ) = ( ds_base => '0x0100', @_ );
    my $dir = tempdir( 'mem01-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    write_file( "$dir/etc/rage1-config.yml", <<"EOF" );
banking:
  cpc-banked:
    swap_window:             0x4000
    bank_size:               16384
    dataset_valid_banks:     [ 5, 6, 7, 4 ]
    codeset_valid_banks:     [ 5, 6, 7 ]
    engine_code_memory_bank: 4
memory_map:
  cpc-banked:
    crt_org_code:               0x8000
    stack_size:                 $o{stack_size}
    banked_dataset_base:        $o{ds_base}
EOF
    my %sym = ( __head => 0x8000, __CODE_head => 0x8100, __DATA_head => 0xC000, __BSS_head => 0xD000,
                __BSS_END_tail => 0xE000, REGISTER_SP => $o{sp}, _jsp_btt => 0x30B3, _jsp_ftt => 0x3233,
                _jsp_dtt => 0x3333, _jsp_rottbl => 0x335B );
    delete $sym{ $_ } for @{ $o{nosym} || [] };
    write_file( "$dir/main.map", join( '', map { sprintf( "%-30s = \$%04X ; addr, public, , x, , x.asm:1\n", $_, $sym{ $_ } ) } sort keys %sym ) );
    my $g = "$dir/build/generated";
    write_file( "$g/datasets/dataset_0.bin", "\0" x 1000 );
    write_file( "$g/datasets/dataset_0.zx0", "\0" x 400 );
    write_file( "$g/datasets/dataset_1.bin", "\0" x 2000 );
    write_file( "$g/datasets/dataset_1.zx0", "\0" x 900 );
    write_file( "$g/shared_btile_cells.bin", "\0" x $o{shared} ) if $o{shared};
    write_file( "$g/game_data.h", "#define BUILD_SHARED_BTILE_CELLS_BASE     0x0100\n#define BUILD_DATASET_BASE_ADDRESS        0x0900\n" ) if $o{shared};
    write_file( "$g/codesets/codeset_0.bin", "\0" x 300 );
    write_file( "$dir/engine/banked_code/banked_code.bin", "\0" x 5000 );
    write_file( "$g/bank_4.bin", "\0" x 5000 );
    write_file( "$g/bank_5.bin", "\0" x 300 );
    write_file( "$g/bank_6.bin", "\0" x 1300 );
    write_file( "$g/bank_bins.cfg", "# <type> <bank_num> <path> <codesets/datasets>\n"
        . "codeset 5 build/generated/bank_5.bin 0\ndataset 6 build/generated/bank_6.bin 0 1\n" );
    return $dir;
}

# runs the script in the tree: (status, stdout without colours, stderr)
sub report {
    my ( $dir, $script ) = ( @_, 'cpc6128' );
    my $r = run_tool( cwd => $dir, cmd => [ 'bash', "$ROOT/tools/mem-summary-$script.sh" ] );
    ( my $out = $r->{'out'} ) =~ s/\e\[[0-9;]*m//g;
    return ( $r->{'status'}, $out, $r->{'err'} );
}

# the text of one section of the report, from its title to the next title
sub section {
    my ( $out, $title ) = @_;
    return $out =~ /^\Q$title\E.*?\n(.*?)(?=^[A-Z]|\z)/ms ? $1 : '';
}

# a "<name> $<start> $<end> <size>" row
sub row { sprintf( '^  %-12s  \$%04x  \$%04x  %5d$', $_[0], $_[1], $_[2], $_[2] - $_[1] + 1 ) }

{
    my ( $st, $out, $err ) = report( tree( stack_size => 256, sp => 0x30B3 ) );
    is( $st, 0, 'T-mem-01-prog: exits 0' ) or diag( $err );
    is( $err, '', 'T-mem-01-prog: nothing on stderr' );
    like( $out, qr/MEMORY AND BANK USAGE REPORT \(CPC 6128\)/, 'T-mem-01-prog: the header' );
    my $p = section( $out, 'PROGRAM (always mapped)' );
    like( $p, qr/${\ row( 'startup', 0x8000, 0x80FF ) }/m, 'T-mem-01-prog: startup' ) or diag( $out );
    like( $p, qr/${\ row( 'code', 0x8100, 0xBFFF ) }/m, 'T-mem-01-prog: code' );
    like( $p, qr/${\ row( 'data', 0xC000, 0xCFFF ) }/m, 'T-mem-01-prog: data' );
    like( $p, qr/${\ row( 'bss', 0xD000, 0xDFFF ) }/m, 'T-mem-01-prog: bss' );
    like( $p, qr/${\ row( 'free', 0xE000, 0xFFFF ) }/m, 'T-mem-01-prog: free up to 0xFFFF' );
    like( $p, qr/^  PROGRAM\s+24576\s*$/m, 'T-mem-01-prog: PROGRAM' );
    like( $p, qr/^  FREE\s+8192\s*$/m, 'T-mem-01-prog: FREE' );

    my $l = section( $out, 'LOW MEMORY' );
    my @rows = ( row( 'free', 0x0040, 0x00FF ), row( 'databuf', 0x0100, 0x08CF ), row( 'free', 0x08D0, 0x2FB2 ),
                 row( 'stack', 0x2FB3, 0x30B2 ), row( 'jspdata', 0x30B3, 0x3FFF ) );
    like( $l, qr/${\ join( '\n', @rows ) }/m, 'T-mem-01-low: the rows, in address order' ) or diag( $out );
    like( $l, qr/^  Largest dataset: 2000 bytes; max\. allowed: 11955 bytes$/m, 'T-mem-01-low: largest dataset, and allowed up to the stack' );
    like( $l, qr/^  FREE\s+${\ ( 192 + 0x2FB3 - 0x08D0 ) }\s*$/m, 'T-mem-01-low: FREE, both free rows' );

    my %bank = map { $_ => section( $out, "BANK $_" ) } 4 .. 7;
    like( $bank{4}, qr/^  banked_code\s+5000$/m, 'T-mem-01-banks: bank 4 holds the banked code' ) or diag( $out );
    like( $bank{4}, qr/^  USED\s+5000\s*\n  FREE\s+11384\s*$/m, 'T-mem-01-banks: bank 4 used and free' );
    like( $bank{5}, qr/^  codeset_0\s+300$/m, 'T-mem-01-banks: bank 5 holds codeset 0' );
    like( $bank{5}, qr/^  USED\s+300\s*\n  FREE\s+16084\s*$/m, 'T-mem-01-banks: bank 5 used and free' );
    like( $bank{6}, qr/^  dataset_0\s+400  \(1000 uncompressed\)\n  dataset_1\s+900  \(2000 uncompressed\)$/m, 'T-mem-01-banks: bank 6 holds datasets 0 and 1, compressed' );
    like( $bank{6}, qr/^  USED\s+1300\s*\n  FREE\s+15084\s*$/m, 'T-mem-01-banks: bank 6 used and free' );
    like( $bank{7}, qr/^  \(empty\)$/m, 'T-mem-01-banks: bank 7 is empty' );
    like( $bank{7}, qr/^  USED\s+0\s*\n  FREE\s+16384\s*$/m, 'T-mem-01-banks: bank 7 all free' );
    unlike( $bank{$_}, qr/banked_code/, "T-mem-01-banks: no banked code in bank $_" ) for 5 .. 7;
}

{
    my ( $st, $out, $err ) = report( tree( stack_size => 192, sp => 0x0100 ) );
    is( $st, 0, 'T-mem-01-low415: exits 0' ) or diag( $err );
    my $l = section( $out, 'LOW MEMORY' );
    my @rows = ( row( 'stack', 0x0040, 0x00FF ), row( 'databuf', 0x0100, 0x08CF ), row( 'free', 0x08D0, 0x30B2 ),
                 row( 'jspdata', 0x30B3, 0x3FFF ) );
    like( $l, qr/${\ join( '\n', @rows ) }/m, 'T-mem-01-low415: the rows, in address order' ) or diag( $out );
    like( $l, qr/^  Largest dataset: 2000 bytes; max\. allowed: 12211 bytes$/m, 'T-mem-01-low415: allowed up to the JSP tables' );
    like( $l, qr/^  FREE\s+${\ ( 0x30B3 - 0x08D0 ) }\s*$/m, 'T-mem-01-low415: FREE' );
}

{
    my $dir = tree( stack_size => 192, sp => 0x0100 );
    ( my $yml = slurp( "$dir/etc/rage1-config.yml" ) ) =~ s/stack_size: +192/stack_size: 128/ or die;
    write_file( "$dir/build/generated/rage1-config.yml", $yml );
    my ( $st, $out, $err ) = report( $dir );
    is( $st, 0, 'T-mem-01-config: exits 0' ) or diag( $err );
    like( $out, qr/${\ row( 'stack', 0x0080, 0x00FF ) }/m, 'T-mem-01-config: the stack size of the merged configuration' ) or diag( $out );
}

{
    my ( $st, $out, $err ) = report( tree( stack_size => 192, sp => 0x0100, shared => 2032 ) );
    is( $st, 0, 'T-mem-01-shared: exits 0' ) or diag( $err );
    my $l = section( $out, 'LOW MEMORY' );
    my @rows = ( row( 'stack', 0x0040, 0x00FF ), row( 'sharedcells', 0x0100, 0x08EF ), row( 'free', 0x08F0, 0x08FF ),
                 row( 'databuf', 0x0900, 0x10CF ), row( 'free', 0x10D0, 0x30B2 ), row( 'jspdata', 0x30B3, 0x3FFF ) );
    like( $l, qr/${\ join( '\n', @rows ) }/m, 'T-mem-01-shared: the rows, in address order' ) or diag( $out );
}

{
    my $dir = tree( stack_size => 192, sp => 0x0100 );
    write_file( "$dir/build/generated/game_data.h", "#define CELL_MAP_CELL_SIZE      16\n#define CELL_MAP_LOW_SIZE       4000\n" );
    my $cfg = "$dir/build/generated/bank_bins.cfg";
    write_file( $cfg, slurp( $cfg ) . "cells 7 build/generated/bank_7.bin 1234\n" );
    my ( $st, $out, $err ) = report( $dir );
    is( $st, 0, 'T-mem-01-cellmaps: exits 0' ) or diag( $err );
    my $l = section( $out, 'LOW MEMORY' );
    my @rows = ( row( 'databuf', 0x0100, 0x08CF ), row( 'free', 0x08D0, 0x2112 ), row( 'cellmap', 0x2113, 0x30B2 ), row( 'jspdata', 0x30B3, 0x3FFF ) );
    like( $l, qr/${\ join( '\n', @rows ) }/m, 'T-mem-01-cellmaps: the rows, in address order' ) or diag( $out );
    like( $l, qr/max\. allowed: 8211 bytes$/m, 'T-mem-01-cellmaps: the largest dataset allowed is up to the cell maps' );
    like( section( $out, 'BANK 7' ), qr/^  cells\s+1234$/m, 'T-mem-01-cellmaps: the cells in bank 7' );
}

foreach my $c ( [ 'jsp', 0xE840 ], [ 'sp1', 0xD1ED ] ) {
    my ( $gfx, $data ) = @$c;
    my %total;
    foreach my $size ( 0, 100, 'cellmaps' ) {
        my $maps = $size eq 'cellmaps';
        my $dir = tree( stack_size => 192, sp => 0x8181, shared => $maps ? 0 : $size );
        symlink( "$ROOT/engine/include", "$dir/engine/include" ) or die "symlink: $!\n";
        write_file( "$dir/etc/rage1-config.yml", "interrupts_128:\n  iv_table_addr: 0x8000\n  base_code_address: 0x8184\n" );
        write_file( "$dir/main.map", slurp( "$dir/main.map" ) . join( '', map { "$_->[0] = \$$_->[1] ; addr\n" }
            [ __Start => '8184' ], [ __data_compiler_head => 'A000' ], [ __data_stdlib_tail => 'A100' ], [ __bss_compiler_head => 'A100' ],
            [ __bss_stdlib_tail => 'A200' ], [ __code_compiler_head => 'A200' ], [ __code_user_tail => 'B000' ],
            [ __smc_jump_vectors_head => 'B000' ], [ __smc_user_tail => 'B010' ] ) );
        write_file( "$dir/build/generated/game_data.h", "#define BUILD_MAX_DATASET_SIZE 9000\n"
            . ( $size && !$maps ? sprintf( "#define BUILD_SHARED_BTILE_CELLS_BASE     0x%04X\n", $data - 512 ) : '' ) . ( $maps ? "#define CELL_MAP_LOW_SIZE       2500\n" : '' ) );
        write_file( "$dir/build/generated/bank_bins.cfg", slurp( "$dir/build/generated/bank_bins.cfg" ) . "cells 4 x 300\ncells 7 x 1234\n" ) if $maps;
        rename( "$dir/build/generated/datasets/dataset_$_.bin", "$dir/build/generated/datasets/dataset_$_.bin.save" ) for 0, 1;
        my ( $st, $out, $err ) = report( $dir, "$gfx-128" );
        ( $total{ $size } ) = $out =~ /^  TOTAL +(\d+)/m;
        if ( $maps ) {
            my @rows = ( row( 'databuf', 0x5B00, 0x5B00 + 6499 ), row( 'cellmap', 0x5B00 + 6500, 0x5B00 + 8999 ),
                $gfx eq 'sp1' ? row( 'heap', 0x5B00 + 9000, 0x7FFF ) : () );
            like( $out, qr/${\ join( '\n', @rows ) }/m, "T-mem-01-cellmaps-zx: $gfx: the rows" ) or diag( $out );
            like( section( $out, 'BANK 4' ), qr/^  cells\s+300\n\n  TOTAL\s+5300\s*$/m, "T-mem-01-cellmaps-zx: $gfx: the cells in bank 4" ) or diag( $out );
            like( section( $out, 'BANK 7' ), qr/^  cells\s+1234\n\n  TOTAL\s+1234\s*$/m, "T-mem-01-cellmaps-zx: $gfx: the cells in bank 7" );
            like( $out, qr/Max\. allowed dataset size: 6500$/m, "T-mem-01-cellmaps-zx: $gfx: the largest dataset" );
            next;
        }
        my $row = row( 'sharedcells', $data - 512, $data - 413 );
        $size ? like( $out, qr/$row/m, "T-mem-01-shared-zx: $gfx: the row" ) : unlike( $out, qr/sharedcells/, "T-mem-01-shared-zx: $gfx: no block, no row" );
    }
    is( $total{100}, $total{0} + 100, "T-mem-01-shared-zx: $gfx: counted in TOTAL" );
}

{
    my ( $st, $out, $err ) = report( tree( stack_size => 256, sp => 0x30B3, nosym => [ 'REGISTER_SP' ] ) );
    isnt( $st, 0, 'T-mem-01-nosym: a map without REGISTER_SP: exits non-zero' );
    like( $err, qr/no REGISTER_SP in main\.map/, 'T-mem-01-nosym: the message names it' ) or diag( $err );
}

# the 'mem' rule of Makefile.common, with stub scripts that print their name
{
    my $dir = tempdir( 'mem01r-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    symlink( "$ROOT/$_", "$dir/$_" ) or die "symlink $_: $!\n" for qw( Makefile.common etc external );
    foreach my $s ( qw( cpc6128 cpc464 sp1-48 ) ) {
        write_file( "$dir/tools/mem-summary-$s.sh", "#!/bin/sh\necho mem-summary-$s\n" );
        chmod( 0755, "$dir/tools/mem-summary-$s.sh" );
    }
    foreach my $c ( [ "#define BUILD_FEATURE_PLATFORM_CPC_BANKED\n#define BUILD_FEATURE_PLATFORM_CPC6128\n", 'cpc6128' ],
                    [ "#define BUILD_FEATURE_PLATFORM_CPC_FLAT\n#define BUILD_FEATURE_PLATFORM_CPC464\n", 'cpc464' ],
                    [ "#define BUILD_FEATURE_ZX_TARGET_48\n", 'sp1-48' ] ) {
        my ( $features, $want ) = @$c;
        write_file( "$dir/build/generated/features.h", $features );
        my $r = run_tool( cwd => $dir, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' },
            cmd => [ 'make', '-s', '-f', 'Makefile.common', 'mem', 'BUILD_GFX_BACKEND=sp1', 'ZX_TARGET=48' ] );
        is( $r->{'status'}, 0, "T-mem-01-rule: $want: exits 0" ) or diag( $r->{'err'} );
        is( $r->{'out'}, "mem-summary-$want\n", "T-mem-01-rule: $want: runs mem-summary-$want.sh" );
    }
}

done_testing();

#!/usr/bin/env perl
# T-mem-02: only SP1 games have a heap on the ZX (doc/testing/TEST-PLAN.md §5.3)
#
# The heap is for SP1's sprites (engine/src/memory.c).  The same game goes
# through datagen with SP1 and with JSP, for the 48K and the 128K, and
# engine/src/memory.c is linked with what datagen wrote:
#   -datagen  BUILD_MAX_HEAP_SPRITE_USAGE is 0 with JSP, and the largest
#             dataset reaches the IV table; not so with SP1
#   -engine   no heap in the program with JSP (neither _malloc_heap nor the
#             48K's array, nor z88dk's heap code); with SP1 there is
#   -malloc   a game that calls malloc() links with SP1; with JSP it does
#             not, and the message names __malloc_heap
#   -report   tools/mem-summary-jsp-128.sh: the dataset buffer goes up to the
#             IV table, and there is no heap row
# -engine and -malloc SKIP if zcc is not on PATH.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( make_game run_datagen edit_file slurp );
use BankTest qw( $ROOT run_tool );
use File::Copy qw( copy );
use File::Path qw( make_path );
use Test::More;
use YAML qw( LoadFile );

my $iv = LoadFile( "$ROOT/etc/rage1-config.yml" )->{'interrupts_128'}{'iv_table_addr'};
$iv = hex( $iv ) if $iv =~ /^0x/i;
my $have_zcc = system( 'sh -c "command -v zcc" >/dev/null 2>&1' ) == 0;

sub put {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh );
}

# links memory.c with a program; malloc => 1: one that calls malloc()
sub link_memory {
    my ( $dir, $gen, $zx, %opt ) = @_;
    put( "$dir/main.c", "#include <stdint.h>\n#include <stdlib.h>\nuint8_t memory_current_memory_bank;\nvoid *p;\n"
        . "void init_memory(void);\nvoid main(void) { init_memory(); " . ( $opt{'malloc'} ? 'p = malloc( 10 ); ' : '' ) . "}\n" );
    put( "$gen/banked_function_defs.h", '' );	# not datagen's (tools/generate_banked_function_defs.pl), and not used here
    copy( "$ROOT/mmap-zx.inc", "$dir/mmap.inc" ) or die "mmap-zx.inc: $!\n";
    copy( "$ROOT/engine/src/memory.c", "$dir/memory.c" ) or die "memory.c: $!\n";
    my @org = $zx == 128 ? ( '-pragma-define:CRT_ORG_CODE=0x8184', '-pragma-define:REGISTER_SP=0x8181' ) : ();
    return run_tool( cwd => $dir, env => { LANG => 'C' }, cmd => [ qw( zcc +zx -vn -compiler=sdcc -clib=sdcc_iy -startup=31 ),
        "-pragma-include:$ROOT/zpragma-zx$zx.inc", @org,
        "-I$gen", "-I$ROOT/engine/include", "-I$ROOT/external/jsp/include", qw( -m main.c memory.c -o main.bin ) ] );
}

my $heap_syms = qr/^(?:__malloc_heap|__rage1_heap|asm_heap_init)\s/m;
foreach my $zx ( 48, 128 ) {
    foreach my $gfx ( qw( SP1 JSP ) ) {
        my $t = make_game();
        edit_file( $t, 'game_config/Game.gdata', qr/^\tZX_TARGET\t48$/m, "\tPLATFORM\tzx$zx\n\tGFX_BACKEND\t$gfx" );
        my $res = run_datagen( $t );
        is( $res->{'status'}, 0, "T-mem-02-datagen: $zx $gfx: datagen exits 0" ) or diag( $res->{'err'} );
        my %n = slurp( "$res->{gen}/game_data.h" ) =~ /^#define\s+(BUILD_MAX_DATASET_SIZE|BUILD_MAX_HEAP_SPRITE_USAGE)\s+(-?\d+)\s*$/mg;
        my ( $heap, $max ) = @n{ qw( BUILD_MAX_HEAP_SPRITE_USAGE BUILD_MAX_DATASET_SIZE ) };
        if ( $gfx eq 'JSP' ) {
            is( $heap, 0, "T-mem-02-datagen: $zx JSP: no heap" );
            is( $max, $iv - 0x5B00, "T-mem-02-datagen: $zx JSP: the largest dataset reaches the IV table" );
        } else {
            cmp_ok( $heap, '>', 0, "T-mem-02-datagen: $zx SP1: a heap" );
            is( $max, $iv - 0x5B00 - $heap, "T-mem-02-datagen: $zx SP1: the largest dataset ends below the heap" );
        }

        SKIP: {
            skip( 'zcc not on PATH', 3 ) if not $have_zcc;
            my $r = link_memory( $t, $res->{'gen'}, $zx );
            is( $r->{'status'}, 0, "T-mem-02-engine: $zx $gfx: memory.c links" ) or diag( $r->{'out'}, $r->{'err'} );
            my $map = -e "$t/main.map" ? slurp( "$t/main.map" ) : '';
            if ( $gfx eq 'JSP' ) {
                unlike( $map, $heap_syms, "T-mem-02-engine: $zx JSP: no heap in the program" );
            } else {
                like( $map, $heap_syms, "T-mem-02-engine: $zx SP1: the heap is in the program" );
            }
            $r = link_memory( $t, $res->{'gen'}, $zx, malloc => 1 );
            if ( $gfx eq 'JSP' ) {
                ok( $r->{'status'} != 0 && "$r->{out}$r->{err}" =~ /undefined symbol: __malloc_heap/,
                    "T-mem-02-malloc: $zx JSP: malloc() does not link" ) or diag( $r->{'out'}, $r->{'err'} );
            } else {
                is( $r->{'status'}, 0, "T-mem-02-malloc: $zx SP1: malloc() links" ) or diag( $r->{'out'}, $r->{'err'} );
            }
        }

        next if $zx == 48 or $gfx eq 'SP1';
        # the report, on this game's game_data.h; the program's rows are not
        # looked at: a map with nothing but the symbols it reads is enough
        make_path( "$t/etc", "$t/engine/include/rage1", "$t/engine/banked_code" );
        copy( "$ROOT/$_", "$t/$_" ) or die "$_: $!\n" foreach qw( etc/rage1-config.yml engine/include/rage1/dataset.h );
        put( "$t/engine/banked_code/banked_code.bin", "\0" x 100 );
        put( "$res->{gen}/bank_bins.cfg", '' );
        put( "$t/main.map", join( '', map { "$_ = \$9000 ; addr, public, , x, , x.asm:1\n" } qw( __Start __data_compiler_head __data_stdlib_tail
            __bss_compiler_head __bss_stdlib_tail __code_compiler_head __code_user_tail __smc_jump_vectors_head __smc_user_tail __bss_user_head __bss_user_tail __BSS_END_tail ) ) );
        my $r = run_tool( cwd => $t, cmd => [ 'bash', "$ROOT/tools/mem-summary-jsp-128.sh" ] );
        my $row = sprintf( '  %-12s  \$5b00  \$%04x  %5d', 'databuf', $iv - 1, $iv - 0x5B00 );
        like( $r->{'out'}, qr/^$row\n  intstk /m, 'T-mem-02-report: the dataset buffer up to the IV table' ) or diag( $r->{'out'}, $r->{'err'} );
        unlike( $r->{'out'}, qr/heap/i, 'T-mem-02-report: no heap' );
    }
}

done_testing();

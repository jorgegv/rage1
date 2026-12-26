#!/usr/bin/env perl
# T-config-03: a game's own rage1-config.yml changes values of the engine's
# etc/rage1-config.yml (tools/merge-config.pl, 'make config';
# doc/testing/TEST-PLAN.md §5.2).
#
# 'make config' runs in a temporary build tree (links to the real Makefiles,
# tools, lib and etc) with games that have, or not, that file:
#   -merge   sections merge key by key, lists and values replace, every other
#            value stays as in the engine's file, and interrupts_128 is still
#            the same as interrupts.zx128, whichever of the two the game sets
#   -read    the merged values are those of every reader: the make variables
#            of the ZX and CPC Makefiles, datagen (lib/RAGE/Config.pm) and
#            'make mem' (tools/mem-summary-*.sh; the cpc6128 one is run in
#            T-mem-01), also when 'config' and the reader run in one make
#   -shared  the block of shared BTile cells of the CPC 6128 (#516) and of the
#            ZX 128, turned on by a game: 'make data-cpc6128' and 'make data'
#            write it, and the datasets point to it
#   -none    a game without the file leaves none, not even the one of the game
#            configured before it, and the engine's values are read
#   -error   unknown keys (top level and nested), a value of another kind, an
#            empty value, not a number, banked_functions and a file with no
#            keys: 'make config' fails, naming the key, and leaves no merged
#            file
#   -int     the ZX 128K interrupt map must be consistent (the rules of B-09,
#            tests/lib/buildcheck.pl): each wrong value stops 'make config',
#            with the right one in the message; consistent maps pass, the one
#            with exactly CRT_STACK_SIZE (zpragma-zx128.inc) bytes of stack
#            too

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Cwd qw( abs_path );
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use Test::More;
use YAML qw( LoadFile );
use BankTest qw( $ROOT run_tool write_file );
use DatagenTest qw( make_game run_datagen slurp );

my $tmp = tempdir( 'config03-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
make_path( "$tmp/tools" );
symlink( "$ROOT/$_", "$tmp/$_" ) or die "symlink $_: $!\n"
    for qw( Makefile Makefile.common Makefile-zx128 Makefile-cpc-flat Makefile-cpc-banked lib etc external tests engine games );
# tools/ is a directory of links: the tools find lib/ and build/ next to it
symlink( $_, "$tmp/tools/" . ( split( m{/}, $_ ) )[-1] ) or die "symlink $_: $!\n" for glob( "$ROOT/tools/*" );

my $merged = "$tmp/build/generated/rage1-config.yml";
my $engine = LoadFile( "$ROOT/etc/rage1-config.yml" );

# runs make in the temporary tree
sub run_make {
    return run_tool( cwd => $tmp, env => { LANG => 'C', MAKEFLAGS => '', MAKELEVEL => '' }, cmd => [ 'make', '-s', @_ ] );
}

# 'make config' for a game with the given rage1-config.yml (undef: none), and
# other make arguments
sub config {
    my ( $yml, @args ) = @_;
    my $game = tempdir( 'config03g-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    write_file( "$game/game_data/game_config/Game.gdata", "BEGIN_GAME_CONFIG\n\tNAME\tConfig\n\tPLATFORM\tzx128\nEND_GAME_CONFIG\n" );
    write_file( "$game/game_src/empty.h", "\n" );
    write_file( "$game/rage1-config.yml", $yml ) if defined $yml;
    return run_make( 'config', "target_game=$game", @args );
}

# the value of a make variable, as the sub-makes after 'config' see it
sub make_var {
    my ( $makefile, $var ) = @_;
    my $r = run_make( '-f', $makefile, '--eval', "show-var: ; \@echo '\$($var)'", 'show-var' );
    chomp( my $v = $r->{'out'} );
    return $r->{'status'} == 0 ? $v : "make failed: $r->{err}";
}

my $int_map = <<'END';
    iv_table_addr: 0x8C00
    isr_vector_byte: 0x8D
    isr_vector_address: 0x8D8D
    base_code_address: 0x8D90
END
( my $int_map_128 = $int_map ) =~ s/^  //mg;
my %int_map = ( iv_table_addr => '0x8C00', isr_vector_byte => '0x8D', isr_vector_address => '0x8D8D', base_code_address => '0x8D90' );

######## -merge

{
    my $r = config( "# only the changes\ninterrupts:\n  zx128:\n${int_map}banking:\n  zx128:\n    dataset_valid_banks: [ 1, 3 ]\n"
        . "memory_map:\n  cpc-flat:\n    crt_org_code: 0x0200\n  cpc-banked:\n    stack_size: 160\n" );
    is( $r->{'status'}, 0, 'T-config-03-merge: make config exits 0' ) or diag( $r->{'err'} );
    my $want = LoadFile( "$ROOT/etc/rage1-config.yml" );
    $want->{'interrupts'}{'zx128'} = { %int_map };
    $want->{'interrupts_128'} = { %int_map };
    $want->{'banking'}{'zx128'}{'dataset_valid_banks'} = [ 1, 3 ];
    $want->{'memory_map'}{'cpc-flat'}{'crt_org_code'} = '0x0200';
    $want->{'memory_map'}{'cpc-banked'}{'stack_size'} = 160;
    is_deeply( -e $merged ? LoadFile( $merged ) : undef, $want, 'T-config-03-merge: the changed values, and the engine\'s for the rest' );
}

######## -read, with the same file

is( make_var( 'Makefile-zx128', 'BASE_CODE_ADDRESS_128' ), '0x8D90', 'T-config-03-read: Makefile-zx128: the code origin' );
is( make_var( 'Makefile-zx128', 'ISR_VECTOR_ADDRESS_128' ), '0x8D8D', 'T-config-03-read: Makefile-zx128: the stack top' );
write_file( "$tmp/build/generated/features.h", "#define BUILD_FEATURE_CPC_MODE_1\n" );
is( make_var( 'Makefile-cpc-flat', 'MM_CRT_ORG_CODE' ), '0x0200', 'T-config-03-read: Makefile-cpc-flat: the code origin' );
is( make_var( 'Makefile-cpc-banked', 'MM_STACK_SIZE' ), '160', 'T-config-03-read: Makefile-cpc-banked: the stack size' );
{
    my $res = run_datagen( make_game( '01/banked128/overlay' ), datagen => "$tmp/tools/datagen.pl" );
    is( $res->{'status'}, 0, 'T-config-03-read: datagen exits 0' ) or diag( $res->{'err'} );
    my $h = slurp( "$res->{gen}/game_data.h" );
    like( $h, qr/^#define RAGE1_CONFIG_INT128_IV_TABLE_ADDR\s+0x8c00$/m, 'T-config-03-read: game_data.h: the vector table' );
    my %n = $h =~ /^#define\s+(BUILD_MAX_DATASET_SIZE|BUILD_MAX_HEAP_SPRITE_USAGE)\s+(\d+)\s*$/mg;
    is( ( $n{'BUILD_MAX_DATASET_SIZE'} // 0 ) + ( $n{'BUILD_MAX_HEAP_SPRITE_USAGE'} // 0 ), 0x8C00 - 0x5B00,
        'T-config-03-read: game_data.h: largest dataset + heap = 12544 bytes' );
}
foreach my $s ( glob( "$ROOT/tools/mem-summary-*.sh" ) ) {
    my $text = slurp( $s );
    next if $text !~ /LoadFile/;
    unlike( $text, qr/LoadFile\(\s*["']etc/, 'T-config-03-read: ' . ( split( m{/}, $s ) )[-1] . ' does not read the engine\'s file directly' );
}

# one make: the makefile is parsed when the merged file does not exist yet
config( undef );
{
    my $r = config( "memory_map:\n  cpc-banked:\n    banked_dataset_base: 0x0200\n",
        '--eval', "show-var: ; \@echo 'base=\$(BANKED_DATASET_BASE_CPC)'", 'show-var' );
    like( $r->{'out'}, qr/^base=0x0200$/m, 'T-config-03-read: config and data-cpc6128\'s dataset base in one make' ) or diag( $r->{'err'} );
}

######## -shared

{
    my $game = tempdir( 'config03s-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    symlink( "$ROOT/games/cpc-banked-test/$_", "$game/$_" ) or die "symlink $_: $!\n" for qw( game_data game_src );
    my $block = "$tmp/build/generated/shared_btile_cells.bin";
    foreach my $on ( 0, 1 ) {
        my $name = 'T-config-03-shared: ' . ( $on ? 'turned on by the game' : 'the engine\'s configuration' );
        write_file( "$game/rage1-config.yml", "memory_map:\n  cpc-banked:\n    banked_dataset_base: 0x0900\n    shared_btile_cells_size: 2048\n" ) if $on;
        foreach my $target ( [ 'config', "target_game=$game" ], [ 'data-cpc6128' ] ) {
            my $r = run_make( @$target, 'PLATFORM=cpc6128' );
            is( $r->{'status'}, 0, "$name: make $target->[0] exits 0" ) or diag( $r->{'err'} );
        }
        is( -s $block, $on ? 8 : undef, "$name: the block, the cell of BTile Live" );
        like( slurp( "$tmp/build/generated/datasets/dataset_$_.src/main.c" ), $on ? qr/\(uint8_t \*\) 0x0100\b/ : qr/&all_dataset_btile_data\[ 0 \]/,
            "$name: the pointer of dataset $_" ) for 0, 1;
    }
}

{
    my $game = tempdir( 'config03z-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    symlink( "$ROOT/games/default_jsp/$_", "$game/$_" ) or die "symlink $_: $!\n" for qw( game_data game_src );
    my $block = "$tmp/build/generated/shared_btile_cells.bin";
    foreach my $on ( 0, 1 ) {
        my $name = 'T-config-03-shared, zx128: ' . ( $on ? 'turned on by the game' : 'the engine\'s configuration' );
        write_file( "$game/rage1-config.yml", "memory_map:\n  zx128:\n    shared_btile_cells_base: 0xE440\n    shared_btile_cells_size: 64\n" ) if $on;
        foreach my $target ( [ 'config', "target_game=$game" ], [ 'data' ] ) {
            my $r = run_make( @$target, 'PLATFORM=zx128', 'ZX_TARGET=128' );
            is( $r->{'status'}, 0, "$name: make $target->[0] exits 0" ) or diag( $r->{'err'} );
        }
        ok( $on ? -e $block && -s $block <= 64 : !-e $block, "$name: " . ( $on ? 'the block, of 64 bytes at most' : 'no block' ) );
        my $c = slurp( "$tmp/build/generated/datasets/dataset_0.src/main.c" );
        my @p = map { hex } $c =~ /\(uint8_t \*\) 0x([0-9a-f]{4})\b/g;
        is( scalar( grep { $_ < 0xE440 or $_ > 0xE440 + 56 } @p ), 0, "$name: its pointers are to the block" );
        is( !!@p, !!$on, "$name: dataset 0 " . ( $on ? 'has some' : 'has none' ) );
    }
}

######## -merge, the legacy spelling

{
    my $r = config( "interrupts_128:\n$int_map_128" );
    is( $r->{'status'}, 0, 'T-config-03-merge: interrupts_128: make config exits 0' ) or diag( $r->{'err'} );
    is_deeply( -e $merged ? LoadFile( $merged )->{'interrupts'}{'zx128'} : undef, \%int_map, 'T-config-03-merge: interrupts_128 changes interrupts.zx128' );
}

######## -none

{
    my $r = config( undef );
    is( $r->{'status'}, 0, 'T-config-03-none: make config exits 0' ) or diag( $r->{'err'} );
    ok( !-e $merged, 'T-config-03-none: no merged file, the one of the game before is gone' );
    is( make_var( 'Makefile-zx128', 'BASE_CODE_ADDRESS_128' ), $engine->{'interrupts'}{'zx128'}{'base_code_address'},
        'T-config-03-none: the code origin is the engine\'s' );
}

######## -error

foreach my $c (
    [ 'unknown nested key', "interrupts:\n  zx128:\n    iv_table_adr: 0x8C00\n", qr/unknown key 'interrupts\.zx128\.iv_table_adr'/ ],
    [ 'unknown platform', "interrupts:\n  zx182:\n    iv_table_addr: 0x8C00\n", qr/unknown key 'interrupts\.zx182'/ ],
    [ 'unknown top level key', "interupts:\n  zx128:\n    iv_table_addr: 0x8C00\n", qr/unknown key 'interupts'/ ],
    [ 'a value for a section', "interrupts:\n  zx128: 0x8C00\n", qr/'interrupts\.zx128' must be a section, not a value/ ],
    [ 'a value for a list', "banking:\n  zx128:\n    codeset_valid_banks: 6\n", qr/'banking\.zx128\.codeset_valid_banks' must be a list, not a value/ ],
    [ 'an empty value', "interrupts:\n  zx128:\n    iv_table_addr:\n", qr/'interrupts\.zx128\.iv_table_addr' has no value/ ],
    [ 'an empty string', "interrupts:\n  zx128:\n    iv_table_addr: ''\n", qr/'interrupts\.zx128\.iv_table_addr' must be a number, 0x\.\. or decimal, not ''/ ],
    [ 'not a number', "interrupts:\n  zx128:\n    iv_table_addr: 8C00h\n", qr/'interrupts\.zx128\.iv_table_addr' must be a number, 0x\.\. or decimal, not '8C00h'/ ],
    [ 'not a number in another section', "memory_map:\n  cpc-banked:\n    stack_size: 160b\n", qr/'memory_map\.cpc-banked\.stack_size' must be a number/ ],
    [ 'not a number in a list', "banking:\n  zx128:\n    dataset_valid_banks: [ 1, x ]\n", qr/'banking\.zx128\.dataset_valid_banks' must be a list of numbers/ ],
    [ 'banked_functions', "banked_functions:\n  - name: my_function\n", qr/'banked_functions' cannot be changed by a game/ ],
    [ 'a full copy of the engine\'s file', slurp( "$ROOT/etc/rage1-config.yml" ), qr/'banked_functions' cannot be changed by a game/ ],
    [ 'no keys', "# nothing\n", qr/no 'key: value' lines/ ],
) {
    my ( $name, $yml, $msg ) = @$c;
    my $r = config( $yml );
    isnt( $r->{'status'}, 0, "T-config-03-error: $name: make config fails" );
    like( $r->{'err'}, $msg, "T-config-03-error: $name: the message" );
    ok( !-e $merged, "T-config-03-error: $name: no merged file" );
}

######## -int

# a file with these values of interrupts.zx128
sub int_yml {
    my %v = @_;
    return "interrupts:\n  zx128:\n" . join( '', map { "    $_: $v{$_}\n" } sort keys %v );
}

foreach my $c (
    [ 'only iv_table_addr', { iv_table_addr => '0x8C00' },
        qr/isr_vector_byte' is 0x81, must be 0x8D or higher with iv_table_addr 0x8C00: .* isr_vector_address 0x8D8D, base_code_address 0x8D90/ ],
    [ 'iv_table_addr not aligned', { %int_map, iv_table_addr => '0x8C10' }, qr/iv_table_addr' is 0x8C10, must be a multiple of 256: 0x8C00 or 0x8D00/ ],
    [ 'isr_vector_byte not a byte', { %int_map, isr_vector_byte => '0x18D' }, qr/isr_vector_byte' is 0x18D, must be a byte/ ],
    [ 'isr_vector_byte in the table', { %int_map, isr_vector_byte => '0x8C', isr_vector_address => '0x8C8C', base_code_address => '0x8C8F' },
        qr/isr_vector_byte' is 0x8C, must be 0x8D or higher/ ],
    [ 'isr_vector_address left', { %int_map, isr_vector_address => '0x8181' }, qr/isr_vector_address' is 0x8181, must be 0x8D8D/ ],
    [ 'base_code_address left', { %int_map, base_code_address => '0x8184' }, qr/base_code_address' is 0x8184, must be 0x8D90/ ],
    [ 'base_code_address one too high', { %int_map, base_code_address => '0x8D91' }, qr/base_code_address' is 0x8D91, must be 0x8D90/ ],
) {
    my ( $name, $v, $msg ) = @$c;
    my $r = config( int_yml( %$v ) );
    isnt( $r->{'status'}, 0, "T-config-03-int: $name: make config fails" );
    like( $r->{'err'}, qr/'interrupts\.zx128\.$msg/, "T-config-03-int: $name: the message" );
    is( scalar( () = $r->{'err'} =~ /^\*\* Error: /mg ), 1, "T-config-03-int: $name: one error" ) or diag( $r->{'err'} );
    ok( !-e $merged, "T-config-03-int: $name: no merged file" );
}

# the stack room: 0x8000 with 0x81, the engine's map, has exactly CRT_STACK_SIZE bytes
my ( $stack ) = slurp( "$ROOT/zpragma-zx128.inc" ) =~ /^#pragma output CRT_STACK_SIZE\s*=\s*(\d+)/m;
is( 0x8181 - ( 0x8000 + 257 ), $stack, 'T-config-03-int: the engine\'s map leaves CRT_STACK_SIZE bytes of stack' );
foreach my $c (
    [ 'the engine\'s map, with another key changed', "banking:\n  zx128:\n    dataset_valid_banks: [ 1, 3 ]\n" ],
    [ 'the 0x8400 map of etc/rage1-config.yml', int_yml( iv_table_addr => '0x8400', isr_vector_byte => '0x85', isr_vector_address => '0x8585', base_code_address => '0x8588' ) ],
    [ 'decimal values', int_yml( iv_table_addr => 0x8C00, isr_vector_byte => 0x8D, isr_vector_address => 0x8D8D, base_code_address => 0x8D90 ) ],
    [ 'a larger stack', int_yml( isr_vector_byte => '0x82', isr_vector_address => '0x8282', base_code_address => '0x8285' ) ],
) {
    my ( $name, $yml ) = @$c;
    my $r = config( $yml );
    is( $r->{'status'}, 0, "T-config-03-int: $name: make config exits 0" ) or diag( $r->{'err'} );
}

done_testing();

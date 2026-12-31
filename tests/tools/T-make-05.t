#!/usr/bin/env perl
# T-make-05: a ZX build fails when the main binary reaches the memory reserved
# above it (doc/testing/TEST-PLAN.md §5.3, #386).
#
# The build runs "tools/check-zx-map.pl main.map <48|128> <sp1|jsp>
# engine/src/interrupts.c" (zx-map-check, Makefile-zx48 and Makefile-zx128)
# right after linking the main binary.  The end of the binary (the highest
# __*_tail of the map) must not be above the sprite library's data (the
# lowest SP1V_* address; JSP, the lowest of its tables) nor, on 48K, above
# the stack (CRT_STACK_SIZE below REGISTER_SP) and the IM 2 vector table
# (IV_ADDR of engine/src/interrupts.c, the one whose ISR_ADDR is REGISTER_SP).
# The fixture maps are the relevant lines of the main.map of real builds:
#   48-sp1.map      minimal (48K, SP1): fits
#   48-jsp.map      minimal_jsp (48K, JSP): fits
#   128-sp1.map     default (128K, SP1): fits
#   128-jsp.map     default_jsp (128K, JSP): fits
#   48-sp1-over.map default forced to 48K (make build48, with #107): its end
#                   is past the IV table and into SP1's data
# The other cases change the end, or remove symbols, of these maps.
#
# On 128K the check also gets the address and the size of the block of BTile
# cells shared by the datasets, if the game has one (doc/design/SHARED-BTILE-CELLS.md):
# the program must end at or below it, and the block at or below the sprite
# library's data.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT run_tool slurp write_file );

my $fix = "$FindBin::Bin/fixtures/make-05";
my $tmp = tempdir( 'zxmap-XXXXXX', TMPDIR => 1, CLEANUP => 1 );

# runs the check on map text; returns exit status and stdout + stderr
my $n = 0;
sub check {
    my ( $map, @args ) = @_;
    my $file = "$tmp/main-" . $n++ . ".map";
    write_file( $file, $map );
    my ( $target, $backend, @cells ) = @args;
    my $r = run_tool( cwd => $tmp, cmd => [ $^X, "$ROOT/tools/check-zx-map.pl", $file, $target, $backend, "$ROOT/engine/src/interrupts.c", @cells ] );
    return ( $r->{'status'}, $r->{'out'} . $r->{'err'} );
}

# the map with its end (every section tail at the highest address) moved
sub set_end {
    my ( $map, $end ) = @_;
    my ( $top ) = sort { $b <=> $a } map { hex } $map =~ /^__\w+_tail\s+= \$([0-9A-F]{4}) ; const, public/mg;
    my $from = sprintf( '%04X', $top );
    my $to = sprintf( '%04X', $end );
    return $map =~ s/^(__\w+_tail\s+= \$)$from\b/$1$to/mgr;
}

my %map = map { $_ => slurp( "$fix/$_.map" ) } qw( 48-sp1 48-jsp 128-sp1 128-jsp 48-sp1-over );

# the real builds: name, target, backend, first limit above the program
for my $c ( [ '48-sp1', 48, 'sp1', 'the IM 2 vector table at \$D000' ],
            [ '48-jsp', 48, 'jsp', 'the IM 2 vector table at \$E600' ],
            [ '128-sp1', 128, 'sp1', 'SP1 data at \$D1ED' ],
            [ '128-jsp', 128, 'jsp', 'JSP data at \$E840' ] ) {
    my ( $name, $target, $backend, $limit ) = @$c;
    my ( $st, $out ) = check( $map{ $name }, $target, $backend );
    ok( $st == 0 && $out =~ /^  OK: the main binary ends at \$[0-9A-F]{4}, \d+ bytes free below $limit$/m,
        "T-make-05-$name: the real build fits, below $limit" ) or diag( $out );
}

my ( $st, $out ) = check( $map{'48-sp1-over'}, 48, 'sp1' );
ok( $st != 0 && $out =~ /^  ERROR: the main binary ends at \$[0-9A-F]{4}, \d+ bytes into the IM 2 vector table at \$D000/m
        && $out =~ /^  ERROR: .* bytes into SP1 data at \$D1ED/m && $out !~ /OK/,
    'T-make-05-48-sp1-over: a forced 48K build of default does not fit: fails, naming the IV table and SP1 data' ) or diag( $out );

# the end at each limit, and one byte above it
for my $c ( [ '48-sp1', 48, 'sp1', 0xD000, 'the IM 2 vector table' ],
            [ '48-jsp', 48, 'jsp', 0xE600, 'the IM 2 vector table' ],
            [ '128-sp1', 128, 'sp1', 0xD1ED, 'SP1 data' ],
            [ '128-jsp', 128, 'jsp', 0xE840, 'JSP data' ] ) {
    my ( $name, $target, $backend, $at, $what ) = @$c;
    my $hex = sprintf( '\$%04X', $at );
    ( $st, $out ) = check( set_end( $map{ $name }, $at ), $target, $backend );
    ok( $st == 0 && $out =~ /^  OK: the main binary ends at $hex, 0 bytes free below $what at $hex$/m,
        "T-make-05-$name-at: the end at $what passes" ) or diag( $out );
    ( $st, $out ) = check( set_end( $map{ $name }, $at + 1 ), $target, $backend );
    ok( $st != 0 && $out =~ /^  ERROR: the main binary ends at \$[0-9A-F]{4}, 1 bytes into $what at $hex: reduce the program size(?:, or try .*)?$/m,
        "T-make-05-$name-over: one byte past $what fails" ) or diag( $out );
}

# 128K: the block of shared BTile cells, between the program and the data
for my $c ( [ '128-sp1', 'sp1', 0xD1ED, 'SP1 data' ], [ '128-jsp', 'jsp', 0xE840, 'JSP data' ] ) {
    my ( $name, $backend, $data, $what ) = @$c;
    my $base = $data - 512;
    my ( $hex, $hdata ) = map { sprintf( '\$%04X', $_ ) } $base, $data;
    ( $st, $out ) = check( set_end( $map{ $name }, $base ), 128, $backend, sprintf( '0x%04X', $base ), 512 );
    ok( $st == 0 && $out =~ /^  OK: the main binary ends at $hex, 0 bytes free below the shared BTile cells at $hex$/m,
        "T-make-05-$name-cells: the program up to the block, and the block up to $what: passes" ) or diag( $out );
    ( $st, $out ) = check( set_end( $map{ $name }, $base + 1 ), 128, $backend, $base, 512 );
    ok( $st != 0 && $out =~ /^  ERROR: the main binary ends at \$[0-9A-F]{4}, 1 bytes into the shared BTile cells at $hex: reduce the program size, or lower the SIZE of SHARED_BTILE_CELLS \(doc\/manual\/16-MEMORY\.md\)$/m,
        "T-make-05-$name-cells-over: the program one byte into the block fails" ) or diag( $out );
    ( $st, $out ) = check( set_end( $map{ $name }, $base ), 128, $backend, $base, 513 );
    ok( $st != 0 && $out =~ /^  ERROR: the shared BTile cells, 513 bytes at $hex, end 1 bytes into $what at $hdata: the address of that data in lib\/RAGE\/Datagen\/Btiles\.pm is wrong$/m,
        "T-make-05-$name-cells-data: the block one byte into $what fails" ) or diag( $out );
}

# a game with cell maps (#530): the message has the other way to store the screens
( $st, $out ) = check( set_end( $map{'48-jsp'}, 0xE601 ) . "_cell_map_draw                  = \$9000 ; addr, public, , cell_map_c, code_compiler, cell_map.c:1\n", 48, 'jsp' );
ok( $st != 0 && $out =~ /: reduce the program size, or try SCREEN_STORE BTILE \(doc\/manual\/16-MEMORY\.md\)$/m, 'T-make-05-cellmaps: the message with cell maps' ) or diag( $out );

( $st, $out ) = check( set_end( $map{'48-jsp'}, 0xE601 ), 48, 'jsp' );
ok( $st != 0 && $out =~ /: reduce the program size, or try SCREEN_STORE CELLMAP \(doc\/manual\/16-MEMORY\.md\)$/m, 'T-make-05-cellmaps: the message without them, on the 48K' ) or diag( $out );

# a program past 0xFFFF: the bytes are all of them, and the code of the cell
# maps is found there too
( $st, $out ) = check( set_end( $map{'48-jsp'}, 0x10400 ) . "_cell_map_draw                  = \$10200 ; addr, public, , cell_map_c, code_compiler, cell_map.c:1\n", 48, 'jsp' );
ok( $st != 0 && $out =~ /^  ERROR: the main binary ends at \$10400, 7680 bytes into the IM 2 vector table at \$E600: .* SCREEN_STORE BTILE /m, 'T-make-05-64k: a program that ends past 0xFFFF' ) or diag( $out );

# 48K SP1: the stack, CRT_STACK_SIZE bytes below REGISTER_SP, is a limit too
( $st, $out ) = check( $map{'48-sp1'} =~ s/^(CRT_STACK_SIZE\s+= \$)[0-9A-F]{4}/${1}0200/mr, 48, 'sp1' );
ok( $st == 0 && $out =~ /^  OK: .* bytes free below the stack \(512 bytes below \$D1D1\) at \$CFD1$/m,
    'T-make-05-stack: a stack reaching below the IV table is the limit' ) or diag( $out );

# missing or inconsistent inputs fail loudly
( $st, $out ) = check( $map{'48-sp1'} =~ s/^SP1V_.*\n//mgr, 48, 'sp1' );
ok( $st != 0 && $out =~ /^  ERROR: no SP1 data symbols/m, 'T-make-05-nosp1: no SP1V_* symbols fails' ) or diag( $out );
( $st, $out ) = check( $map{'128-sp1'}, 128, 'jsp' );
ok( $st != 0 && $out =~ /^  ERROR: no JSP data symbols/m, 'T-make-05-nojsp: a JSP check of an SP1 map fails' ) or diag( $out );
( $st, $out ) = check( $map{'48-sp1'} =~ s/^(REGISTER_SP\s+= \$)D1D1/${1}D2D2/mr, 48, 'sp1' );
ok( $st != 0 && $out =~ /^  ERROR: no unique 48K IV_ADDR\/ISR_ADDR pair for the ISR at REGISTER_SP \$D2D2/m,
    'T-make-05-isr: a stack top that is no ISR address in interrupts.c fails' ) or diag( $out );
( $st, $out ) = check( $map{'48-sp1'} =~ s/^__\w+_tail\s.*\n//mgr, 48, 'sp1' );
ok( $st != 0 && $out =~ /^  ERROR: no section tails/m, 'T-make-05-notails: a map without section tails fails' ) or diag( $out );

done_testing();

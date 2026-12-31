#!/usr/bin/perl
#
# check-zx-map.pl: checks that the main binary of a ZX build ends below the
# memory that the engine and the sprite library reserve above it (#386)
#
# Usage: check-zx-map.pl <main.map> <48|128> <sp1|jsp> <interrupts.c> [<cells base> <cells size>]
#
# The end of the main binary is the highest public __<section>_tail of the
# map (code, data and bss).  It must not be above:
#   - the sprite library's data: SP1, the lowest SP1V_* data address (z88dk's
#     SP1 configuration, 0xD1ED today); JSP, the lowest of its tables
#     (_jsp_rottbl, _jsp_btt, _jsp_dtt, _jsp_ftt, _jsp_bat; 0xE840 today);
#   - 48K: the stack, CRT_STACK_SIZE bytes below REGISTER_SP (both in the map;
#     on 128K the stack is below the program);
#   - 48K: the IM 2 vector table, IV_ADDR in engine/src/interrupts.c: the one
#     whose ISR_ADDR is REGISTER_SP, the stack top the build used (0xD000 with
#     SP1, 0xE600 with JSP).
#   - the block of BTile cells shared by the datasets (128K), if its address
#     and size are given; it must end below the sprite library's data.
# The same limits as B-07 (tests/lib/buildcheck.pl), but for the block.  Exits
# 1 on any failure.

use strict;
use warnings;

( @ARGV == 4 or @ARGV == 6 ) and $ARGV[1] =~ /^(48|128)$/ and $ARGV[2] =~ /^(sp1|jsp)$/
    or die "usage: $0 <main.map> <48|128> <sp1|jsp> <interrupts.c> [<cells base> <cells size>]\n";
my ( $map_file, $target, $backend, $int_file, @cells ) = @ARGV;
my ( $cells_base, $cells_size ) = map { /^0x/i ? hex( $_ ) : $_ } @cells;

# name => [ { value, scope } ... ].  A program too big goes past $FFFF; the
# 64-bit constants (-1) are skipped
my %map;
open( my $fh, '<', $map_file ) or do { print "  ERROR: no map file $map_file\n"; exit 1 };
while ( my $line = <$fh> ) {
    next if $line !~ /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,8})\s*;\s*\w+\s*,\s*(\w*)/;
    push @{ $map{ $1 } }, { value => hex( $2 ), scope => $3 };
}
close $fh;

# value of a symbol: the public definition, else a unique local one
sub sym {
    my $name = shift;
    my @all = @{ $map{ $name } // [] };
    my @public = grep { $_->{'scope'} eq 'public' } @all;
    return $public[0]{'value'} if @public;
    my %values = map { $_->{'value'} => 1 } @all;
    return ( keys %values == 1 ) ? $all[0]{'value'} : undef;
}

# the code of the cell maps is in the program, and on the 48K the scenery is too
my $other_store = $map{'_cell_map_draw'} ? 'BTILE' : $target == 48 ? 'CELLMAP' : undef;
$other_store = $other_store ? ", or try SCREEN_STORE $other_store (doc/design/SCREEN-STORE.md)" : '';

my @errors;
my %limits;     # name => lowest address of a structure above the program

my @tails = map { $_->{'value'} } map { grep { $_->{'scope'} eq 'public' } @{ $map{ $_ } } } grep { /^__\w+_tail$/ } keys %map;
my ( $end ) = sort { $b <=> $a } @tails;
push @errors, "no section tails (__*_tail) in $map_file" if not defined $end;

my @data = $backend eq 'sp1'
    ? map { "SP1V_$_" } qw( UPDATELISTH UPDATELISTT PIXELBUFFER ATTRBUFFER UPDATEARRAY TILEARRAY ROTTBL )
    : qw( _jsp_rottbl _jsp_btt _jsp_dtt _jsp_ftt _jsp_bat );
my @found = grep { defined } map { sym( $_ ) } @data;
if ( @found ) {
    my ( $data ) = sort { $a <=> $b } @found;
    $limits{ uc( $backend ) . ' data' } = $data;
    if ( @cells ) {
        $limits{'the shared BTile cells'} = $cells_base;
        push @errors, sprintf( 'the shared BTile cells, %d bytes at $%04X, end %d bytes into %s data at $%04X: the address of that data in lib/RAGE/Datagen/Btiles.pm is wrong',
            $cells_size, $cells_base, $cells_base + $cells_size - $data, uc( $backend ), $data )
            if $cells_base + $cells_size > $data;
    }
} else {
    push @errors, "no " . uc( $backend ) . " data symbols (" . join( ' ', @data ) . ") in $map_file";
}

if ( $target == 48 ) {
    my $sp = sym( 'REGISTER_SP' );
    my $stack = sym( 'CRT_STACK_SIZE' );
    if ( not defined $sp or not defined $stack ) {
        push @errors, "no REGISTER_SP or CRT_STACK_SIZE in $map_file";
    } else {
        $limits{ sprintf( 'the stack (%d bytes below $%04X)', $stack, $sp ) } = $sp - $stack;
        my $src = '';
        if ( open( my $ih, '<', $int_file ) ) {
            local $/;
            $src = <$ih>;
            close $ih;
        }
        my $ptr = qr/\(\s*\(\s*unsigned char\s*\*\s*\)\s*(0x[0-9a-fA-F]+)\s*\)/;
        my @iv  = $src =~ /^\s*#define\s+IV_ADDR\s+$ptr/mg;
        my @isr = $src =~ /^\s*#define\s+ISR_ADDR\s+$ptr/mg;
        my @match = grep { hex( $isr[ $_ ] ) == $sp } 0 .. $#isr;
        if ( @iv != @isr or @match != 1 ) {
            push @errors, sprintf( 'no unique 48K IV_ADDR/ISR_ADDR pair for the ISR at REGISTER_SP $%04X in %s', $sp, $int_file );
        } else {
            $limits{'the IM 2 vector table'} = hex( $iv[ $match[0] ] );
        }
    }
}

if ( not @errors ) {
    foreach my $name ( sort { $limits{ $a } <=> $limits{ $b } } keys %limits ) {
        push @errors, sprintf( 'the main binary ends at $%04X, %d bytes into %s at $%04X: reduce the program size%s%s',
            $end, $end - $limits{ $name }, $name, $limits{ $name },
            $name eq 'the shared BTile cells' ? ', or lower the SIZE of SHARED_BTILE_CELLS (doc/design/SHARED-BTILE-CELLS.md)' : '', $other_store )
            if $end > $limits{ $name };
    }
}

if ( @errors ) {
    print "  ERROR: $_\n" foreach @errors;
    exit 1;
}
my ( $top ) = sort { $limits{ $a } <=> $limits{ $b } } keys %limits;
printf "  OK: the main binary ends at \$%04X, %d bytes free below %s at \$%04X\n",
    $end, $limits{ $top } - $end, $top, $limits{ $top };
exit 0;

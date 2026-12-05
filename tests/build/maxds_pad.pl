#!/usr/bin/env perl
# maxds_pad.pl <cells> - prints a .gdata file with BTILEs placed in DATASET 0
# (not used by any screen) that add <cells> distinct 8x8 cells to dataset 0.
# tests/build/run.sh uses it to grow dataset 0 of the maxds build (B-04,
# doc/testing/TEST-PLAN.md §4) up to the size datagen allows.  Every cell has
# its own bytes, so btile deduplication cannot merge them: the dataset grows
# by the same amount per cell.

use strict;
use warnings;

my $n = shift;
die "usage: $0 <cells>  (cells >= 1)\n" if @ARGV or not defined $n or $n !~ /^[1-9]\d*$/;

my $cols = 32;
my $full_rows = int( ( $n - 1 ) / $cols );    # first btile: full rows of 32 cells
my $rest = $n - $full_rows * $cols;           # second btile: 1 .. 32 cells
my $id = 0;

# the 8 pixel bytes of cell $c, line $l: distinct for every cell
sub cell_byte {
    my ( $c, $l ) = @_;
    return ( 0xA5, $c >> 8, $c & 0xFF, 0x5A, ( $c >> 8 ) ^ 0xFF, ( $c & 0xFF ) ^ 0xFF, 0x3C, 0xC3 )[ $l ];
}

sub btile {
    my ( $name, $rows, $cols ) = @_;
    my $first = $id;
    $id += $rows * $cols;
    print "BEGIN_BTILE\n\tNAME\t$name\n\tDATASET\t0\n\tROWS\t$rows\n\tCOLS\t$cols\n\n";
    foreach my $r ( 0 .. $rows - 1 ) {
        foreach my $l ( 0 .. 7 ) {
            my $bits = join( '', map { sprintf( '%08b', cell_byte( $first + $r * $cols + $_, $l ) ) } 0 .. $cols - 1 );
            print "\tPIXELS\t", $bits =~ tr/01/.#/r =~ s/(.)/$1$1/gr, "\n";
        }
    }
    print "\n";
    print "\tATTR\tINK_WHITE | PAPER_BLACK\n" for 1 .. $rows * $cols;
    print "END_BTILE\n\n";
}

btile( 'MaxdsPadA', $full_rows, $cols ) if $full_rows;
btile( 'MaxdsPadB', 1, $rest );

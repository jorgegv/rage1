#!/usr/bin/env perl
################################################################################
##
## RAGE1 - Retro Adventure Game Engine, release 1
## (c) Copyright 2020 Jorge Gonzalez Villalonga <jorgegv@daikon.es>
##
## This code is published under a GNU GPL license version 3 or later.  See
## LICENSE file in the distribution for details.
##
################################################################################

# ixcheck.pl - finds compiled C functions that use IX or IY before setting it
# (doc/testing/TEST-PLAN.md, B-24; #483)
#
# z88dk 2.5's zsdcc once compiled a function with "push ix" and no
# "ld ix,0 / add ix,sp", then called ____sdcc_2_copy_src_mhl_dst_deix, which
# reads the caller's IX: the copy went to the wrong place (#89).
#
# Reads z88dk listings of compiled C (*.c.lis, from --list) and, for every
# function ("; Function <name>" up to the next one), walks its instructions
# in listing order.  IX (or IY) is set by "ld ix,...", "pop ix" or
# "call ___sdcc_enter_ix"; it is used by any other instruction that names
# it ((ix+n), add ix, ld sp,ix, ix as a source, ixh/ixl...), or by a call or
# jump to a z88dk sdcc helper with ix (iy) in its name (____sdcc_*deix,
# ___sdcc_call_iy...), which work on the caller's register.  "push ix" saves
# the caller's register and is neither.  A use before any set is reported:
#
#   <file>: <function>: <register> used before it is set: <instruction>
#
# Exit status: 0 nothing found, 1 something found, 2 usage error or a file
# that cannot be read.

use strict;
use warnings;

if ( not @ARGV or $ARGV[0] =~ /^-/ ) {
    print STDERR "usage: $0 <listing.c.lis>...\n";
    exit 2;
}

my ( $found, $status ) = ( 0, 0 );

foreach my $file ( @ARGV ) {
    my $fh;
    if ( not open( $fh, '<', $file ) ) {
        print STDERR "$file: $!\n";
        $status = 2;
        next;
    }
    my ( $func, %set, %reported );
    while ( my $line = <$fh> ) {
        if ( $line =~ /^\s*\d+\s+; Function (\S+)/ ) {
            ( $func, %set, %reported ) = ( $1 );
            next;
        }
        next if not defined $func;
        # an instruction: line number, address, bytes, then the source text
        next if $line !~ /^\s*\d+\s+[0-9a-fA-F]{4,}\s+[0-9a-fA-F]+\s+(\S.*)$/;
        my $insn = $1;
        $insn =~ s/;.*//;
        $insn =~ s/\s+$//;
        my ( $op, $args ) = $insn =~ /^(\w+)\s*(.*)$/ or next;
        $op = lc( $op );
        foreach my $reg ( qw( ix iy ) ) {
            next if $set{ $reg };
            my $named = ( $args =~ /\b$reg[hl]?\b/i );
            my $helper = ( $op =~ /^(call|jp|jr)$/ and $args =~ /\b_{3,4}sdcc_\w*?(?:_|de|bc|hl)$reg/i );
            if ( ( $op eq 'ld' and $args =~ /^$reg[hl]?\s*,/i )
                or ( $op eq 'pop' and $named )
                or ( $op eq 'call' and $args =~ /\b___sdcc_enter_$reg\b/i ) ) {
                $set{ $reg } = 1;
            } elsif ( ( $named and $op ne 'push' ) or $helper ) {
                next if $reported{ $reg }++;
                print "$file: $func: $reg used before it is set: $insn\n";
                $found++;
            }
        }
    }
    close $fh;
}

exit( $status ? $status : $found ? 1 : 0 );

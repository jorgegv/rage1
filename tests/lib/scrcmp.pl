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

# scrcmp.pl - compares the screen captures of one test case with their
# references, masking what moves on its own clock (TEST-PLAN.md 3.8)
#
# usage: scrcmp.pl --case ID --run-dir DIR --ref-dir DIR [--variant V] [--target T]
#
# Prints one line, "CASE <ID>.scr PASS" or "CASE <ID>.scr FAIL <details>",
# and exits 0 (the verdict is the CASE line; exit 1 only on usage errors).
#
# Captures are <run-dir>/<ID>.scr, or <ID>.<n>.scr for a case with several
# (raw ULA dumps, 6912 bytes). The reference of capture <name> is the first
# that exists of <ref-dir>/<name>@<V>@<T>.scr, <name>@<V>.scr, <name>@<T>.scr,
# <name>.scr (T written 48-sp1; --target accepts 48:sp1 too). Every capture
# needs a reference and every reference a capture; a case with neither fails.
#
# Two screens match when every 8x8 cell (its 8 pixel bytes and its attribute)
# is equal, except the masked cells: those covered by the positions in the
# capture's <name>.pos and in the reference's .pos (the same name as the
# reference .scr with .pos instead), the union of both. A capture with no .pos
# on either side is compared unmasked. A .pos file holds the lines a script
# logs between "POS <name> BEGIN" and "POS END" (tests/lib/capture.jds):
#
#   ENGINE sp1|jsp           sprite backend of the SPR lines that follow
#   SPR b0 b1 b2 b3 b4       first bytes of the backend's sprite struct (decimal)
#                            sp1 (struct sp1_ss): row col width height -; the
#                              sprite covers height x width cells from (row,col)
#                              (RAGE1 creates SP1 sprites with one extra row and
#                              column: rows+1 x cols+1 from (y/8, x/8))
#                            jsp (struct jsp_sprite_s): rows cols xpos ypos flags;
#                              only an initialized and active sprite (flags bits 0
#                              and 1) is drawn; from ypos/8 it covers rows+1 rows
#                              when ypos is not a multiple of 8, else rows, and
#                              from xpos/8 cols+1 columns when xpos is not a
#                              multiple of 8, else cols (jsp_redraw_begin, JSP
#                              v0.2.0; before it, rows+1 rows always: D-134)
#   SPR NULL                 a sprite slot whose sprite pointer is NULL
#   BTILE row col rows cols  an animated btile: rows x cols cells from (row,col)
#
# Cells outside the 32x24 screen are ignored. A sprite is drawn when its
# footprint has a cell on the screen (jsp: and it is initialized and active).
#
# When both the capture and the reference have a .pos, their SPR lines are
# sprite slots in a fixed order (capture.jds: the hero, the enemies of the
# screen, the bullets) and are paired by index (counted from 0): the capture
# fails when the two have a different number of slots (another screen or
# another bullet count: not paired), or when slot i is NULL on one side only,
# or drawn on one side only (the message names the slot and the cells it is
# drawn in). A sprite missing from the screen is masked by the other side's
# footprint, so the pairing is what makes it fail. Masking is unchanged.

use strict;
use warnings;

use Getopt::Long;

my ( $case, $run_dir, $ref_dir, $variant, $target );
GetOptions(
    'case=s'    => \$case,
    'run-dir=s' => \$run_dir,
    'ref-dir=s' => \$ref_dir,
    'variant=s' => \$variant,
    'target=s'  => \$target,
) or usage();
usage() if ( @ARGV or not( defined( $case ) and defined( $run_dir ) and defined( $ref_dir ) ) );
$target =~ s/:/-/g if defined $target;

sub usage {
    print STDERR "usage: scrcmp.pl --case ID --run-dir DIR --ref-dir DIR [--variant V] [--target T]\n";
    exit 1;
}

sub slurp {
    my $f = shift;
    open( my $fh, '<:raw', $f ) or return undef;
    local $/;
    my $c = <$fh>;
    close $fh;
    return $c;
}

# the reference file of capture <name>, without the .scr extension
sub ref_base {
    my $name = shift;
    my @try;
    push @try, "$name\@$variant\@$target" if ( defined( $variant ) and defined( $target ) );
    push @try, "$name\@$variant" if defined $variant;
    push @try, "$name\@$target" if defined $target;
    push @try, $name;
    foreach my $b ( @try ) {
        return "$ref_dir/$b" if -f "$ref_dir/$b.scr";
    }
    return undef;
}

# capture and reference names of the case: <ID> or <ID>.<n>
my %names;
my $name_re = qr/^(\Q$case\E(?:\.\d+)?)(?:\@[^\/]*)?\.scr$/;
foreach my $dir ( $run_dir, $ref_dir ) {
    opendir( my $dh, $dir ) or next;
    foreach my $f ( readdir $dh ) {
        next unless $f =~ $name_re;
        my $n = $1;
        next if ( $dir eq $ref_dir and not defined ref_base( $n ) );    # another variant's or target's
        next if ( $dir eq $run_dir and $f ne "$n.scr" );
        $names{ $n } = 1;
    }
    closedir $dh;
}

# masked cells of a .pos file, as "row,col" keys, and its sprite slots in
# order, pushed onto @$sprites: undef for a NULL slot, else the on-screen
# cells the sprite is drawn in, "r<row>c<col>..r<row>c<col>" ('' when it is
# not drawn); returns an error string on a malformed file
sub read_pos {
    my ( $file, $mask, $sprites ) = @_;
    open( my $fh, '<', $file ) or return "cannot read $file";
    my $engine;
    # marks the on-screen cells of a footprint; returns them as a range, or ''
    my $mark = sub {
        my ( $r0, $c0, $nr, $nc ) = @_;
        my ( $r1, $c1 ) = ( $r0 + $nr - 1, $c0 + $nc - 1 );
        $r1 = 23 if ( $r1 > 23 );
        $c1 = 31 if ( $c1 > 31 );
        return '' if ( $r0 > $r1 or $c0 > $c1 );
        for my $r ( $r0 .. $r1 ) {
            for my $c ( $c0 .. $c1 ) {
                $mask->{"$r,$c"} = 1;
            }
        }
        return "r${r0}c$c0..r${r1}c$c1";
    };
    while ( my $line = <$fh> ) {
        $line =~ s/\s+$//;
        next if ( $line eq '' );
        if ( $line =~ /^ENGINE (sp1|jsp)$/ ) {
            $engine = $1;
        } elsif ( $line =~ /^SPR (?:NULL|(\d+) (\d+) (\d+) (\d+) (\d+))$/ ) {
            my @b = ( $1, $2, $3, $4, $5 );
            if ( not defined $engine ) {
                close $fh;
                return "$file: SPR line before ENGINE";
            } elsif ( not defined $b[0] ) {
                push @$sprites, undef;
            } elsif ( $engine eq 'sp1' ) {
                push @$sprites, $mark->( $b[0], $b[1], $b[3], $b[2] );
            } elsif ( ( $b[4] & 3 ) == 3 ) {
                push @$sprites, $mark->( $b[3] >> 3, $b[2] >> 3, ( $b[3] & 7 ) ? $b[0] + 1 : $b[0], ( $b[2] & 7 ) ? $b[1] + 1 : $b[1] );
            } else {
                push @$sprites, '';
            }
        } elsif ( $line =~ /^BTILE (\d+) (\d+) (\d+) (\d+)$/ ) {
            $mark->( $1, $2, $3, $4 );
        } else {
            close $fh;
            return "$file: bad line '$line'";
        }
    }
    close $fh;
    return undef;
}

# sprite pairing of a capture with its reference (both .pos present): slot i
# of one with slot i of the other; returns the failures
sub pair_sprites {
    my ( $cap, $ref ) = @_;
    return ( sprintf( '%d sprites in the capture, %d in the reference', scalar( @$cap ), scalar( @$ref ) ) )
        if ( @$cap != @$ref );
    my @f;
    for my $i ( 0 .. $#$cap ) {
        my ( $c, $r ) = ( $cap->[ $i ], $ref->[ $i ] );
        if ( defined( $c ) != defined( $r ) ) {
            push @f, "sprite $i NULL in the " . ( defined( $c ) ? 'reference' : 'capture' ) . ' only';
        } elsif ( defined( $c ) and ( $c ne '' ) != ( $r ne '' ) ) {
            push @f, ( $c ne '' ) ? "sprite $i drawn in the capture only, at $c" : "sprite $i drawn in the reference only, at $r";
        }
    }
    return @f;
}

# differing cells of two screens outside the mask, "r<row>c<col>" in screen order
sub diff_cells {
    my ( $a, $b, $mask ) = @_;
    my @d;
    for my $r ( 0 .. 23 ) {
        for my $c ( 0 .. 31 ) {
            next if $mask->{"$r,$c"};
            my $differs = ( substr( $a, 6144 + $r * 32 + $c, 1 ) ne substr( $b, 6144 + $r * 32 + $c, 1 ) );
            for my $l ( 0 .. 7 ) {
                last if $differs;
                my $o = ( ( $r & 0x18 ) << 8 ) | ( ( $r & 7 ) << 5 ) | ( $l << 8 ) | $c;
                $differs = ( substr( $a, $o, 1 ) ne substr( $b, $o, 1 ) );
            }
            push @d, "r${r}c$c" if $differs;
        }
    }
    return @d;
}

my @fails;
my $compared = 0;
foreach my $n ( sort keys %names ) {
    my $label = ( $n eq $case ) ? 'capture' : 'capture ' . substr( $n, length( $case ) + 1 );
    my $cap = slurp( "$run_dir/$n.scr" );
    my $base = ref_base( $n );
    if ( not defined $cap ) {
        push @fails, "$label: missing capture";
        next;
    }
    if ( not defined $base ) {
        push @fails, "$label: no reference";
        next;
    }
    my $ref = slurp( "$base.scr" );
    if ( length( $cap ) != 6912 or not defined( $ref ) or length( $ref ) != 6912 ) {
        push @fails, "$label: not a 6912-byte .scr";
        next;
    }
    my %mask;
    my $err;
    my @spr;
    foreach my $p ( "$run_dir/$n.pos", "$base.pos" ) {
        push @spr, undef;
        next unless -e $p;
        $spr[ -1 ] = [];
        $err //= read_pos( $p, \%mask, $spr[ -1 ] );
    }
    if ( defined $err ) {
        push @fails, "$label: $err";
        next;
    }
    push @fails, map { "$label: $_" } pair_sprites( @spr ) if ( defined( $spr[ 0 ] ) and defined( $spr[ 1 ] ) );
    my @d = diff_cells( $cap, $ref, \%mask );
    push @fails, "$label: " . scalar( @d ) . " cells differ, first $d[0]" if @d;
    $compared++;
}

if ( not %names ) {
    print "CASE $case.scr FAIL no capture and no reference\n";
} elsif ( @fails ) {
    print "CASE $case.scr FAIL " . join( '; ', @fails ) . "\n";
} else {
    print "CASE $case.scr PASS $compared compared\n";
}
exit 0;

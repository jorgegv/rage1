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

# POSTCHECK of the tier U program "banking" (doc/testing/TEST-PLAN.md 6.15):
# postcheck.pl <variant> <target> <run dir>
#
# Variant base only (maxds reports nothing here). From the script's log
# (run.log: DUMP <tag> blocks of dump_mem 0x5B00, BK02, BK05, BK06 lines) and
# the build (bank_bins.cfg, dataset_info.asm, dataset_N.bin.save,
# bank_N.bin, banked_function_defs.h) and the snapshot end.szx taken at
# rt_done, prints:
#
#   U-banking-02-init  0x5B00 at USER_INIT entry holds dataset 0 (D-85, #209)
#   U-banking-02       every dataset of bank_bins.cfg, once activated, is at
#                      0x5B00 byte for byte as dataset_N.bin.save; the
#                      guest's checks and its five 0x7FFD windows passed
#   U-banking-05       the 11 trampolines were called and reached, the
#                      guest's checks passed, and they are every banked
#                      function of banked_function_defs.h but the tracker's
#   U-banking-06       the guest's checks passed, at least MIN_INTS
#                      interrupts were taken with a dataset bank and with the
#                      banked code bank paged in, AY windows A and B match,
#                      and every dataset's bytes in its bank in end.szx are
#                      those of bank_N.bin

use strict;
use warnings;
use Compress::Zlib;

my $MIN_INTS = 10;
my @BANKED = sort qw( init_main_shared_data beeper_request_fx beeper_play_pending_fx init_beeper
    beeper_play_fx animation_reset_state animation_sequence_tick hero_animate_and_move
    enemy_animate_and_move_all bullet_animate_and_move_all bullet_add );

die "usage: $0 <variant> <target> <run dir>\n" if @ARGV != 3;
my ( $variant, $target, $dir ) = @ARGV;
exit 0 if $variant ne 'base';
my $gen = "$dir/build/generated";

sub slurp {
    my ( $f ) = @_;
    open my $fh, '<:raw', $f or return undef;
    local $/;
    return scalar <$fh>;
}

sub report {
    my ( $id, @fails ) = @_;
    print @fails ? "CASE $id FAIL " . join( '; ', @fails ) . "\n" : "CASE $id PASS\n";
}

# script log, without JNEXT's prefix and suffix
my ( %dump, %bk, $cur );
open my $log, '<', "$dir/run.log" or die "$dir/run.log: $!\n";
while ( my $l = <$log> ) {
    $l =~ s/\r?\n$//;
    $l =~ s/^.*\[jds F:\d+ C:\d+\] //;
    $l =~ s/ \[client \d+\]$//;
    if ( $l =~ /^DUMP (\w+)$/ ) {
        $cur = $1;
        $dump{ $cur } = '';
    } elsif ( defined $cur and $l =~ /^[0-9A-F]{4}: ((?:[0-9A-F]{2} ?)+)$/ ) {
        $dump{ $cur } .= pack( 'C*', map { hex } split( ' ', $1 ) );
    } else {
        undef $cur;
        $bk{ $1 } = { map { split /=/, $_, 2 } split( ' ', $2 ) } if $l =~ /^(BK\d\d) (.*)$/;
    }
}
close $log;

# datasets: bank_bins.cfg (bank, bank binary), dataset_info.asm (offset and
# compressed size in the bank)
my ( %ds_bank, %bank_bin );
foreach ( split /\n/, slurp( "$gen/bank_bins.cfg" ) // '' ) {
    next unless /^dataset\s+(\d+)\s+(\S+)\s+(.*)$/;
    $bank_bin{ $1 } = "$dir/$2";
    $ds_bank{ $_ } = $1 for split ' ', $3;
}
my @info = ( slurp( "$gen/dataset_info.asm" ) // '' ) =~ /db\s+(\d+)\s+;; bank number\s+dw\s+(\d+)\s+;; size\s+dw\s+(\d+)\s+;; offset/g;
my @datasets = sort { $a <=> $b } keys %ds_bank;

# bkline <tag> <key=want>...: mismatches of a BKnn line
sub bkline {
    my ( $tag, %want ) = @_;
    return ( "no $tag line" ) if not $bk{ $tag };
    return map { "$tag $_=" . ( $bk{ $tag }{ $_ } // 'none' ) . " want $want{ $_ }" }
        grep { ( $bk{ $tag }{ $_ } // '' ) ne $want{ $_ } } sort keys %want;
}

# dumpcmp <tag> <dataset>: mismatch of a dump with dataset_N.bin.save
sub dumpcmp {
    my ( $tag, $n ) = @_;
    my $save = slurp( "$gen/datasets/dataset_$n.bin.save" );
    return "missing dataset_$n.bin.save" if not defined $save;
    return "no dump $tag" if not defined $dump{ $tag };
    return "dataset_$n is " . length( $save ) . " bytes, more than the dump" if length( $save ) > length( $dump{ $tag } );
    my $got = substr( $dump{ $tag }, 0, length( $save ) );
    return () if $got eq $save;
    my $i = 0;
    $i++ while substr( $got, $i, 1 ) eq substr( $save, $i, 1 );
    return sprintf( "dump %s differs from dataset_%d.bin.save at 0x%04X: got %02X want %02X",
        $tag, $n, 0x5B00 + $i, ord( substr( $got, $i, 1 ) ), ord( substr( $save, $i, 1 ) ) );
}

# U-banking-02-init
report( 'U-banking-02-init', dumpcmp( 'init', 0 ) );

# U-banking-02
{
    my @f = bkline( 'BK02', windows => 5, windows_failed => 0, guest_fails => 0 );
    push @f, "no datasets in $gen/bank_bins.cfg" if not @datasets;
    push @f, dumpcmp( "ds$_", $_ ) for @datasets;
    report( 'U-banking-02', @f );
}

# U-banking-05
{
    my @f = bkline( 'BK05', calls => scalar( @BANKED ), missed => '0000', guest_fails => 0 );
    my $defs = slurp( "$gen/banked_function_defs.h" ) // '';
    my @gen = sort grep { !/tracker/ } $defs =~ /^#define\s+([a-z]\w*)\(/mg;
    push @f, "banked functions of this build (but the tracker's): @gen; tested: @BANKED"
        if "@gen" ne "@BANKED";
    report( 'U-banking-05', @f );
}

# U-banking-06
{
    my @f = bkline( 'BK06', guest_fails => 0, ay_open => 0 );
    if ( my $b = $bk{'BK06'} ) {
        foreach my $k ( qw( ints_dataset ints_banked ) ) {
            push @f, "$k=$b->{$k} want >= $MIN_INTS" if ( $b->{ $k } // 0 ) < $MIN_INTS;
        }
        push @f, "AY window A: $b->{ay_writes_a} writes, hash $b->{ay_a}; B: $b->{ay_writes_b}, $b->{ay_b}"
            if not $b->{'ay_writes_a'} or $b->{'ay_writes_a'} ne $b->{'ay_writes_b'} or $b->{'ay_a'} ne $b->{'ay_b'};
    }
    # banks in the snapshot: RAMP blocks (page = bank), maybe zlib-compressed
    my $szx = slurp( "$dir/end.szx" );
    my %ram;
    if ( not defined $szx or substr( $szx, 0, 4 ) ne 'ZXST' ) {
        push @f, "no snapshot $dir/end.szx";
    } else {
        my $p = 8;
        while ( $p + 8 <= length $szx ) {
            my ( $id, $size ) = unpack( 'a4 V', substr( $szx, $p, 8 ) );
            if ( $id eq 'RAMP' ) {
                my ( $flags, $page ) = unpack( 'v C', substr( $szx, $p + 8, 3 ) );
                my $data = substr( $szx, $p + 11, $size - 3 );
                $ram{ $page } = ( $flags & 1 ) ? uncompress( $data ) : $data;
            }
            $p += 8 + $size;
        }
    }
    push @f, "dataset_info.asm lists " . ( @info / 3 ) . " datasets, bank_bins.cfg " . scalar( @datasets )
        if @info / 3 != @datasets;
    foreach my $n ( @datasets ) {
        last if not %ram;
        my ( $bank, $size, $off ) = @info[ 3 * $n .. 3 * $n + 2 ];
        my $bin = slurp( $bank_bin{ $ds_bank{ $n } } // '' );
        if ( not defined $bank or $bank != $ds_bank{ $n } or not defined $bin or not defined $ram{ $bank } ) {
            push @f, "dataset_$n: bank " . ( $bank // '?' ) . " (bank_bins.cfg: $ds_bank{ $n }) not found";
            next;
        }
        push @f, sprintf( "dataset_%d: bank %d bytes 0x%04X-0x%04X differ from %s", $n, $bank,
            0xC000 + $off, 0xC000 + $off + $size - 1, $bank_bin{ $bank } )
            if substr( $ram{ $bank }, $off, $size ) ne substr( $bin, $off, $size );
    }
    report( 'U-banking-06', @f );
}

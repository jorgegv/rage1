#!/usr/bin/perl

use strict;
use warnings;
use utf8;

use Getopt::Std;

our ( $opt_h, $opt_v, $opt_W, $opt_H );
getopts('hvW:H:');

( ( defined( $opt_h ) or defined( $opt_v ) ) and defined( $opt_W ) and defined( $opt_H ) ) or
    die "usage: $0 <-h|-v> -W <width> -H <height>\n  -h: mirror tiledef horizontally\n  -v: mirror tiledef vertically\n";

while (my $line = <>) {
    if ( $line =~ m/^\s*([\w_]+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)(.*)/ ) {
        my ( $id, $r, $c, $w, $h, $rest ) = ( $1, $2, $3, $4, $5, $6 );
        if ( $opt_h ) {
            # for horizontal mirror, top-right corner becomes top-left, and
            # (r,c) becomes (r,W-c).  Height and width are maintained. Names is suffixed with _h_mirror
            printf "%-40s %d %d %d %d%s\n", $id.'_h_mirror', $r, $opt_W - $c - $w, $w, $h, $rest;
        } else {
            # for vertical mirror, bottom-left corner becomes top-left, and
            # (r,c) becomes (H-r,c).  Height and width are maintained. Name is suffixed with _v_mirror
            printf "%-40s %d %d %d %d%s\n", $id.'_v_mirror', $opt_H - $r - $h, $c, $w, $h, $rest;
        }
    } else {
        print $line;
    }
}

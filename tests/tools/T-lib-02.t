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

# T-lib-02 (TEST-PLAN.md 5.6): tests/lib/scrcmp.pl masking and pairing (of
# captures with references, and of their sprite slots, #306), and the .pos
# extraction of tests/lib/testlib.sh (tl_pos_extract).
#
# Synthetic screens are made here; fixtures/lib-02/<target>/ holds real
# captures made with tests/lib/capture.jds (two paused captures of the first
# screen of default (128-sp1) and default_jsp (128-jsp), hero, enemies and
# bullets moved between them, with their .pos files) and the run.log they came
# from. They are scrcmp fixtures, not references (§3.8): built with the host
# toolchain.

use strict;
use warnings;

use Test::More;
use File::Temp qw( tempdir );
use File::Path qw( make_path remove_tree );
use File::Copy qw( copy );
use FindBin;

my $scrcmp  = "$FindBin::Bin/../lib/scrcmp.pl";
my $testlib = "$FindBin::Bin/../lib/testlib.sh";
my $fix     = "$FindBin::Bin/fixtures/lib-02";
my $tmp     = tempdir( CLEANUP => 1 );

sub write_file {
    my ( $f, $c ) = @_;
    open( my $fh, '>:raw', $f ) or die "$f: $!";
    print $fh $c;
    close $fh;
}

sub read_file {
    my $f = shift;
    open( my $fh, '<:raw', $f ) or die "$f: $!";
    local $/;
    my $c = <$fh>;
    close $fh;
    return $c;
}

# a screen: every pixel byte 0x55, every attribute 0x38
sub screen { return ( "\x55" x 6144 ) . ( "\x38" x 768 ) }

# change one pixel line of cell (r,c), or its attribute
sub poke_pixel {
    my ( $s, $r, $c, $line ) = @_;
    my $o = ( ( $r & 0x18 ) << 8 ) | ( ( $r & 7 ) << 5 ) | ( ( $line // 0 ) << 8 ) | $c;
    substr( $$s, $o, 1 ) = "\xAA";
}
sub poke_attr { my ( $s, $r, $c ) = @_; substr( $$s, 6144 + $r * 32 + $c, 1 ) = "\x07" }

my $nscn = 0;

# a scenario: files => { 'run/x.scr' => content, 'ref/x.pos' => ... }; returns the CASE line
sub scrcmp {
    my ( $files, @args ) = @_;
    my $d = "$tmp/s" . ( ++$nscn );
    make_path( "$d/run", "$d/ref" );
    write_file( "$d/$_", $files->{ $_ } ) foreach keys %$files;
    my $out = `$^X $scrcmp --case U-x-01 --run-dir $d/run --ref-dir $d/ref @args`;
    is( $? >> 8, 0, "scenario $nscn: scrcmp exits 0" );
    chomp $out;
    return $out;
}

my $base = screen();
my $diff = screen();
poke_pixel( \$diff, 5, 10, 3 );    # cell r5c10 differs (pixel line 3)

######################################################################
# identical, mismatch outside and inside a mask
######################################################################

is( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base } ),
    'CASE U-x-01.scr PASS 1 compared', 'identical screens pass' );
is( scrcmp( { 'run/U-x-01.scr' => $diff, 'ref/U-x-01.scr' => $base } ),
    'CASE U-x-01.scr FAIL capture: 1 cells differ, first r5c10', 'mismatch outside a mask fails' );
{
    my $a = screen();
    poke_attr( \$a, 23, 31 );
    is( scrcmp( { 'run/U-x-01.scr' => $a, 'ref/U-x-01.scr' => $base } ),
        'CASE U-x-01.scr FAIL capture: 1 cells differ, first r23c31', 'attribute-only mismatch fails' );
    is( scrcmp( { 'run/U-x-01.scr' => $a, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "BTILE 23 31 1 1\n" } ),
        'CASE U-x-01.scr PASS 1 compared', 'attribute mismatch inside a mask passes' );
}

######################################################################
# SP1 footprint from .pos: struct sp1_ss row col width height
# (width/height already include RAGE1's extra column and row)
######################################################################

# a 2x2-cell sprite created by RAGE1: width 3, height 3, at row 5, col 10
my $sp1_pos = "ENGINE sp1\nSPR 5 10 3 3 0\n";
foreach my $t ( [ 5, 10, 1 ], [ 7, 12, 1 ], [ 7, 10, 1 ], [ 8, 10, 0 ], [ 5, 13, 0 ], [ 4, 11, 0 ], [ 6, 9, 0 ] ) {
    my ( $r, $c, $masked ) = @$t;
    my $s = screen();
    poke_pixel( \$s, $r, $c, 7 );
    my $got = scrcmp( { 'run/U-x-01.scr' => $s, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => $sp1_pos } );
    if ( $masked ) {
        like( $got, qr/ PASS /, "SP1 footprint: r${r}c$c masked" );
    } else {
        is( $got, "CASE U-x-01.scr FAIL capture: 1 cells differ, first r${r}c$c", "SP1 footprint: r${r}c$c not masked" );
    }
}

######################################################################
# JSP footprint: struct jsp_sprite_s rows cols xpos ypos flags; rows+1 rows
# when ypos is not a multiple of 8, else rows (JSP v0.2.0, D-134), cols+1
# columns when xpos is not a multiple of 8, else cols
######################################################################

{
    # 2x2 sprite at x=80 (col 10, aligned), y=43 (row 5, shifted): rows 5-7, cols 10-11
    my $aligned = "ENGINE jsp\nSPR 2 2 80 43 3\n";
    # same at x=83: cols 10-12
    my $shifted = "ENGINE jsp\nSPR 2 2 83 43 3\n";
    foreach my $t ( [ 7, 11, $aligned, 1 ], [ 5, 12, $aligned, 0 ], [ 8, 10, $aligned, 0 ], [ 4, 10, $aligned, 0 ],
                    [ 5, 12, $shifted, 1 ], [ 7, 12, $shifted, 1 ], [ 5, 13, $shifted, 0 ] ) {
        my ( $r, $c, $pos, $masked ) = @$t;
        my $s = screen();
        poke_pixel( \$s, $r, $c );
        my $got = scrcmp( { 'run/U-x-01.scr' => $s, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => $pos } );
        my $what = ( $pos eq $aligned ? 'x aligned' : 'x shifted' ) . ": r${r}c$c";
        if ( $masked ) {
            like( $got, qr/ PASS /, "JSP footprint, $what masked" );
        } else {
            like( $got, qr/ FAIL capture: 1 cells differ, first r${r}c$c$/, "JSP footprint, $what not masked" );
        }
    }

    # y aligned: at y=40 (row 5) the same sprite covers rows 5-6 only, at
    # y=43 rows 5-7 (D-134: JSP before v0.2.0 inked row 7 at y=40 too)
    my $yaligned = "ENGINE jsp\nSPR 2 2 80 40 3\n";
    foreach my $t ( [ 6, 11, $yaligned, 1 ], [ 5, 10, $yaligned, 1 ], [ 7, 10, $yaligned, 0 ], [ 7, 11, $yaligned, 0 ],
                    [ 4, 10, $yaligned, 0 ], [ 7, 10, $aligned, 1 ] ) {
        my ( $r, $c, $pos, $masked ) = @$t;
        my $s = screen();
        poke_pixel( \$s, $r, $c );
        my $got = scrcmp( { 'run/U-x-01.scr' => $s, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => $pos } );
        my $what = ( $pos eq $yaligned ? 'y aligned' : 'y shifted' ) . ": r${r}c$c";
        if ( $masked ) {
            like( $got, qr/ PASS /, "JSP footprint, $what masked" );
        } else {
            like( $got, qr/ FAIL capture: 1 cells differ, first r${r}c$c$/, "JSP footprint, $what not masked" );
        }
    }
    # an inactive (parked) or uninitialized sprite is not drawn: no mask
    my $s = screen();
    poke_pixel( \$s, 5, 10 );
    like( scrcmp( { 'run/U-x-01.scr' => $s, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "ENGINE jsp\nSPR 2 2 80 43 1\n" } ),
        qr/ FAIL /, 'JSP inactive sprite masks nothing' );
    like( scrcmp( { 'run/U-x-01.scr' => $s, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "ENGINE jsp\nSPR 2 2 80 43 2\n" } ),
        qr/ FAIL /, 'JSP uninitialized sprite masks nothing' );
}

######################################################################
# union of reference and current positions; animated btiles; off-screen
######################################################################

{
    # the sprite was at r5c10 in the reference run and at r15c20 in this one
    my ( $ref, $cap ) = ( screen(), screen() );
    poke_pixel( \$ref, 5, 10 );
    poke_pixel( \$cap, 15, 20 );
    my %f = ( 'run/U-x-01.scr' => $cap, 'ref/U-x-01.scr' => $ref );
    my $refpos = "ENGINE sp1\nSPR 5 10 1 1 0\n";
    my $cappos = "ENGINE sp1\nSPR 15 20 1 1 0\n";
    like( scrcmp( { %f, 'ref/U-x-01.pos' => $refpos, 'run/U-x-01.pos' => $cappos } ), qr/ PASS /, 'union of both positions masks both cells' );
    like( scrcmp( { %f, 'run/U-x-01.pos' => $cappos } ), qr/FAIL capture: 1 cells differ, first r5c10$/, 'capture positions only: the reference cell is not masked' );
    like( scrcmp( { %f, 'ref/U-x-01.pos' => $refpos } ), qr/FAIL capture: 1 cells differ, first r15c20$/, 'reference positions only: the capture cell is not masked' );
    # the reference .pos follows the reference file found by the lookup
    like( scrcmp( { 'run/U-x-01.scr' => $cap, 'ref/U-x-01@48-sp1.scr' => $ref, 'ref/U-x-01@48-sp1.pos' => $refpos,
                    'ref/U-x-01.pos' => "ENGINE sp1\n", 'run/U-x-01.pos' => $cappos }, '--target', '48:sp1' ),
        qr/ PASS /, 'reference .pos taken next to the reference found' );

    my $bt = screen();
    poke_pixel( \$bt, 10, 4 );
    poke_pixel( \$bt, 11, 5 );
    like( scrcmp( { 'run/U-x-01.scr' => $bt, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "BTILE 10 4 2 2\n" } ), qr/ PASS /, 'animated btile cells masked' );
    like( scrcmp( { 'run/U-x-01.scr' => $bt, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "BTILE 10 4 1 2\n" } ),
        qr/FAIL capture: 1 cells differ, first r11c5$/, 'animated btile: only its own cells' );

    like( scrcmp( { 'run/U-x-01.scr' => $diff, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 30 40 3 3 0\nSPR 23 31 3 3 0\n" } ),
        qr/FAIL capture: 1 cells differ, first r5c10$/, 'off-screen sprite cells ignored' );
}

######################################################################
# sprite slots paired by index when both sides have a .pos (#306)
######################################################################

{
    # slots: hero (SP1, r5c10), enemy (r12c3), bullet (off-screen: not drawn)
    my $ref = screen();
    poke_pixel( \$ref, 12, 3 );    # the enemy, in the reference only
    my $refpos = "ENGINE sp1\nSPR 5 10 3 3 0\nSPR 12 3 3 3 0\nSPR 24 0 2 2 0\n";
    my %f = ( 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $ref, 'ref/U-x-01.pos' => $refpos );
    like( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 12 4 3 3 0\nSPR 24 0 2 2 0\n" } ),
        qr/ PASS /, 'pairing: same slots drawn, sprites moved: pass' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 24 0 3 3 0\nSPR 24 0 2 2 0\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 1 drawn in the reference only, at r12c3..r14c5',
        'pairing: a sprite missing from the capture fails, though its cells are masked' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 12 4 3 3 0\nSPR 22 30 2 2 0\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 2 drawn in the capture only, at r22c30..r23c31',
        'pairing: a sprite missing from the reference fails (footprint clipped to the screen)' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR NULL\nSPR 24 0 2 2 0\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 1 NULL in the capture only',
        'pairing: a NULL slot in the capture fails' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 12 4 3 3 0\nSPR NULL\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 2 NULL in the capture only',
        'pairing: a NULL slot fails even against a sprite not drawn' );
    is( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'ref/U-x-01.pos' => "ENGINE jsp\nSPR NULL\nSPR 2 2 80 43 3\n",
                  'run/U-x-01.pos' => "ENGINE jsp\nSPR 2 2 80 43 3\nSPR 2 2 80 43 3\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 0 NULL in the reference only',
        'pairing: a NULL slot in the reference fails' );
    like( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'ref/U-x-01.pos' => "ENGINE jsp\nSPR NULL\n",
                    'run/U-x-01.pos' => "ENGINE jsp\nSPR NULL\n" } ),
        qr/ PASS /, 'pairing: NULL on both sides passes' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 12 4 3 3 0\n" } ),
        'CASE U-x-01.scr FAIL capture: 2 sprites in the capture, 3 in the reference',
        'pairing: different slot counts fail, unpaired' );
    my $off = screen();
    poke_pixel( \$off, 20, 20 );
    is( scrcmp( { %f, 'run/U-x-01.scr' => $off, 'run/U-x-01.pos' => "ENGINE sp1\nSPR 24 0 3 3 0\nSPR 24 0 3 3 0\nSPR 24 0 2 2 0\nSPR 24 0 2 2 0\n" } ),
        'CASE U-x-01.scr FAIL capture: 4 sprites in the capture, 3 in the reference; capture: 1 cells differ, first r20c20',
        'pairing: a count mismatch and differing cells are both reported' );
    # JSP: drawn means initialized and active; SP1 reference against a JSP capture
    like( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE jsp\nSPR 2 2 80 43 3\nSPR 2 2 24 96 7\nSPR 1 1 0 0 1\n" } ),
        qr/ PASS /, 'pairing: a JSP capture against an SP1 reference, parked bullet not drawn' );
    is( scrcmp( { %f, 'run/U-x-01.pos' => "ENGINE jsp\nSPR 2 2 80 43 3\nSPR 2 2 24 96 5\nSPR 1 1 0 0 1\n" } ),
        'CASE U-x-01.scr FAIL capture: sprite 1 drawn in the reference only, at r12c3..r14c5',
        'pairing: a JSP sprite not active is not drawn' );
    # only one side with a .pos: no pairing (as before)
    like( scrcmp( { %f } ), qr/ PASS /, 'pairing: reference .pos only, not paired' );
    like( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "ENGINE sp1\nSPR NULL\n" } ),
        qr/ PASS /, 'pairing: capture .pos only, not paired' );
    like( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "SPR NULL\n" } ),
        qr/FAIL capture: .*SPR line before ENGINE/, 'SPR NULL before ENGINE fails' );
    # several captures: failures named per capture
    is( scrcmp( { 'run/U-x-01.1.scr' => $base, 'ref/U-x-01.1.scr' => $ref, 'ref/U-x-01.1.pos' => $refpos,
                  'run/U-x-01.1.pos' => "ENGINE sp1\nSPR 6 11 3 3 0\nSPR 12 4 3 3 0\nSPR 24 0 2 2 0\n",
                  'run/U-x-01.2.scr' => $base, 'ref/U-x-01.2.scr' => $ref, 'ref/U-x-01.2.pos' => $refpos,
                  'run/U-x-01.2.pos' => "ENGINE sp1\nSPR 24 0 3 3 0\nSPR 12 4 3 3 0\nSPR 24 0 2 2 0\n" } ),
        'CASE U-x-01.scr FAIL capture 2: sprite 0 drawn in the reference only, at r5c10..r7c12',
        'pairing: several captures, the failing one named' );
}

######################################################################
# capture without .pos is unmasked; pairing failures
######################################################################

like( scrcmp( { 'run/U-x-01.scr' => $diff, 'ref/U-x-01.scr' => $base, 'run/U-x-02.pos' => $sp1_pos } ),
    qr/FAIL capture: 1 cells differ/, 'capture without .pos compared unmasked' );
is( scrcmp( { 'ref/U-x-01.scr' => $base } ), 'CASE U-x-01.scr FAIL capture: missing capture', 'reference without capture fails' );
is( scrcmp( { 'run/U-x-01.scr' => $base } ), 'CASE U-x-01.scr FAIL capture: no reference', 'capture without reference fails' );
is( scrcmp( {} ), 'CASE U-x-01.scr FAIL no capture and no reference', 'case with neither fails' );
is( scrcmp( { 'run/U-x-011.scr' => $base, 'ref/U-x-01x.scr' => $base } ), 'CASE U-x-01.scr FAIL no capture and no reference',
    'files of other cases are not taken' );

# several captures: <id>.<n>
is( scrcmp( { 'run/U-x-01.1.scr' => $base, 'ref/U-x-01.1.scr' => $base, 'run/U-x-01.2.scr' => $diff, 'ref/U-x-01.2.scr' => $base,
              'run/U-x-01.3.scr' => $base } ),
    'CASE U-x-01.scr FAIL capture 2: 1 cells differ, first r5c10; capture 3: no reference', 'several captures: failing ones named' );
is( scrcmp( { 'run/U-x-01.1.scr' => $base, 'ref/U-x-01.1.scr' => $base, 'run/U-x-01.2.scr' => $base, 'ref/U-x-01.2.scr' => $base } ),
    'CASE U-x-01.scr PASS 2 compared', 'several captures: all pass' );

# malformed inputs
like( scrcmp( { 'run/U-x-01.scr' => substr( $base, 1 ), 'ref/U-x-01.scr' => $base } ), qr/FAIL capture: not a 6912-byte \.scr/, 'short capture fails' );
like( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "SPR 1 2 3 4 5\n" } ), qr/FAIL capture: .*SPR line before ENGINE/, 'SPR before ENGINE fails' );
like( scrcmp( { 'run/U-x-01.scr' => $base, 'ref/U-x-01.scr' => $base, 'run/U-x-01.pos' => "ENGINE sp1\nHERO 1 2\n" } ), qr/FAIL capture: .*bad line 'HERO 1 2'/, 'unknown .pos line fails' );
{
    my $rc = system( "$^X $scrcmp --case X 2>/dev/null" ) >> 8;
    is( $rc, 1, 'missing arguments: exit 1' );
}

######################################################################
# reference lookup (§3.2): @variant@target, @variant, @target, plain
######################################################################

{
    my %refs = ( 'ref/U-x-01@v1@48-jsp.scr' => $diff, 'ref/U-x-01@v1.scr' => $base, 'ref/U-x-01@48-jsp.scr' => $base,
                 'ref/U-x-01.scr' => $base );
    like( scrcmp( { 'run/U-x-01.scr' => $base, %refs }, '--variant', 'v1', '--target', '48:jsp' ), qr/ FAIL /, 'lookup: @variant@target first' );
    like( scrcmp( { 'run/U-x-01.scr' => $diff, %refs }, '--variant', 'v1', '--target', '48-jsp' ), qr/ PASS /, 'lookup: target written 48-jsp' );
    delete $refs{'ref/U-x-01@v1@48-jsp.scr'};
    $refs{'ref/U-x-01@v1.scr'} = $diff;
    like( scrcmp( { 'run/U-x-01.scr' => $diff, %refs }, '--variant', 'v1', '--target', '48:jsp' ), qr/ PASS /, 'lookup: then @variant' );
    like( scrcmp( { 'run/U-x-01.scr' => $diff, %refs }, '--variant', 'v2', '--target', '48:jsp' ), qr/ FAIL /, 'lookup: another variant\'s file not taken' );
    $refs{'ref/U-x-01@48-jsp.scr'} = $diff;
    like( scrcmp( { 'run/U-x-01.scr' => $diff, %refs }, '--variant', 'v2', '--target', '48:jsp' ), qr/ PASS /, 'lookup: then @target' );
    like( scrcmp( { 'run/U-x-01.scr' => $base, %refs }, '--variant', 'v2', '--target', '128:sp1' ), qr/ PASS /, 'lookup: then the shared file' );
    is( scrcmp( { 'ref/U-x-01@v1.scr' => $base }, '--variant', 'v2', '--target', '48:sp1' ), 'CASE U-x-01.scr FAIL no capture and no reference',
        'lookup: a reference of another variant only is not this run\'s' );
}

######################################################################
# real captures (tests/lib/capture.jds on default and default_jsp)
######################################################################

foreach my $t ( '128-sp1', '128-jsp' ) {
    my $d = "$tmp/real-$t";
    make_path( "$d/run", "$d/ref" );
    # capture 2 against capture 1 as its reference: only sprites moved
    copy( "$fix/$t/cap.2.scr", "$d/run/cap.scr" ) or die;
    copy( "$fix/$t/cap.2.pos", "$d/run/cap.pos" ) or die;
    copy( "$fix/$t/cap.1.scr", "$d/ref/cap.scr" ) or die;
    copy( "$fix/$t/cap.1.pos", "$d/ref/cap.pos" ) or die;
    # two bullets in flight in capture 1 have ended in capture 2: their cells
    # are masked, the pairing fails on them
    my $out = `$^X $scrcmp --case cap --run-dir $d/run --ref-dir $d/ref`;
    # (on 128-sp1 the bullets cover 2x2 cells, SP1's extra row and column; on
    # 128-jsp, at y 24, one row: JSP v0.2.0, D-134)
    my $r1 = ( $t eq '128-sp1' ? 4 : 3 );
    is( $out, "CASE cap.scr FAIL capture: sprite 2 drawn in the reference only, at r3c16..r${r1}c17; capture: sprite 3 drawn in the reference only, at r3c17..r${r1}c18\n",
        "$t real captures: sprites moved, masked by both .pos; the two ended bullets fail the pairing" );
    # the same with capture 2 against itself as reference: pass
    copy( "$fix/$t/cap.2.scr", "$d/ref/cap.scr" ) or die;
    copy( "$fix/$t/cap.2.pos", "$d/ref/cap.pos" ) or die;
    $out = `$^X $scrcmp --case cap --run-dir $d/run --ref-dir $d/ref`;
    like( $out, qr/^CASE cap\.scr PASS 1 compared$/, "$t real captures: a capture against itself passes" );
    copy( "$fix/$t/cap.1.scr", "$d/ref/cap.scr" ) or die;
    isnt( read_file( "$fix/$t/cap.1.scr" ), read_file( "$fix/$t/cap.2.scr" ), "$t real captures differ" );
    unlink( "$d/run/cap.pos", "$d/ref/cap.pos" );
    $out = `$^X $scrcmp --case cap --run-dir $d/run --ref-dir $d/ref`;
    like( $out, qr/^CASE cap\.scr FAIL capture: \d+ cells differ/, "$t real captures: unmasked they differ" );
    # a second screenshot taken during the same pause is identical
    is( read_file( "$fix/$t/late.1.scr" ), read_file( "$fix/$t/cap.1.scr" ), "$t: the screen stays frozen while paused" );
}

######################################################################
# tl_pos_extract
######################################################################

sub pos_extract {
    my ( $log, $dir ) = @_;
    my $err = "$tmp/pos-err";
    system( 'bash', '-c', 'set -euo pipefail; . "$1"; tl_pos_extract "$2" "$3" 2>"$4"', '_', $testlib, $log, $dir, $err );
    return ( $? >> 8, read_file( $err ) );
}

foreach my $t ( '128-sp1', '128-jsp' ) {
    my $d = "$tmp/extract-$t";
    make_path( $d );
    my ( $rc ) = pos_extract( "$fix/$t/run.log", $d );
    is( $rc, 0, "$t: tl_pos_extract exit 0" );
    foreach my $n ( 'cap.1', 'cap.2' ) {
        is( read_file( "$d/$n.pos" ), read_file( "$fix/$t/$n.pos" ), "$t: $n.pos extracted from run.log" );
    }
}
{
    my $d = "$tmp/extract-synthetic";
    make_path( $d );
    write_file( "$tmp/pos.log", join( '', map { "$_\n" }
        '[12:00:00.000] [debugger] [info] [jds F:100 C:5] POS a.1 BEGIN [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:101 C:6] ENGINE jsp [client 2]',
        '[12:00:00.000] [debugger] [info] MUTATE key matrix [1,2] down',
        '[12:00:00.000] [debugger] [info] [jds F:101 C:7] something else [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:102 C:8] SPR 2 2 80 43 3 [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:102 C:8] SPR NULL [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:102 C:8] BTILE 1 2 3 4 [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:103 C:9] POS END [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:104 C:9] SPR 9 9 9 9 9 [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:200 C:9] POS b BEGIN [client 2]',
        '[12:00:00.000] [debugger] [info] [jds F:201 C:9] POS END [client 2]' ) );
    my ( $rc ) = pos_extract( "$tmp/pos.log", $d );
    is( $rc, 0, 'synthetic log: exit 0' );
    is( read_file( "$d/a.1.pos" ), "ENGINE jsp\nSPR 2 2 80 43 3\nSPR NULL\nBTILE 1 2 3 4\n", 'only ENGINE/SPR/BTILE lines inside the block, prefix stripped' );
    is( read_file( "$d/b.pos" ), '', 'empty block: empty .pos' );

    write_file( "$tmp/pos-bad.log", "[jds F:1 C:1] POS a BEGIN\n[jds F:1 C:1] SPR 1 1 1 1 1\n" );
    my $err;
    ( $rc, $err ) = pos_extract( "$tmp/pos-bad.log", $d );
    is( $rc, 1, 'unclosed block: exit 1' );
    like( $err, qr/POS block a not closed/, 'unclosed block: message' );
    write_file( "$tmp/pos-bad.log", "[jds F:1 C:1] POS END\n" );
    ( $rc, $err ) = pos_extract( "$tmp/pos-bad.log", $d );
    is( $rc, 1, 'stray POS END: exit 1' );
    like( $err, qr/POS END without POS BEGIN/, 'stray POS END: message' );
}

done_testing();

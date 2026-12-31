#!/usr/bin/env perl
# T-mapgen-01: tools/mapgen.pl golden on games/mapgen (doc/testing/TEST-PLAN.md
# §5.4).
#
# btilegen.pl and mapgen.pl run as the Makefile's build-mapgen target does,
# in a temporary game_data that holds only the inputs (png/: test-tiles.png +
# .tiledef, demo-map-3x2-screens-24x16.png + .mapdef).  Every file they write
# must equal the checked-in file of games/mapgen/game_data at the same path,
# and they must write exactly: map/ and flow/ for the 6 screens, the
# checked-in btiles/auto_*.gdata, btiles/autobtiles.gdata (btilegen) and the
# check-map PNG.
#
# The golden is not taken on trust: the properties below are checked on the
# output with GD and the documented formats only (doc/design/MAPGEN.md,
# doc/design/MAPGEN-DESIGN.md, doc/design/DATAGEN.md), never with mapgen's code:
#  - render: drawing each screen's BTILE placements (ROW/COL minus the game
#    area origin) from the PNG regions of their BTILE definitions rebuilds
#    the map PNG's screen; no two placements share a cell; every cell left
#    over is background (black) or the hotzone colour (green);
#  - BTILE definitions: the tiledef comment, ROWS/COLS and PNG_DATA region
#    agree (cell coords x 8 = pixel coords); tiledef-named BTILEs keep the
#    position, size and type of their .tiledef line; the map directive is the
#    BTILE's type (a CRUMB names the type=... of its crumb BTILE's tiledef
#    line, not the BTILE); the decorations, items and crumbs of the tiledef
#    are placed with their type, whole, though smaller than 6 cells (#498);
#  - MAPDEF metadata: names (AutoScreen_RRR_CCC when unnamed), DATASET, HERO
#    startup position and TITLE (underscores as spaces);
#  - hotzones: the green rectangle of the map is a hotzone of its screen with
#    no rule; the others come in pairs on the two sides of a border between
#    adjacent screens, auto-hotzone-width (8) thick on each side, same extent;
#    each has one WARP_TO_SCREEN rule to the other screen that puts the hero
#    just outside the linked hotzone, inside the game area;
#  - check map: same size as the map; screen borders white, BTILE outlines red
#    (obstacles, decorations), blue (items) and yellow (crumbs), hotzone outlines green
#    (drawn last), black elsewhere
#    (doc/design/MAPGEN.md "--generate-check-map").
#  - auto hotzones only over holes: 12 border hotzones, on the 6 holes of
#    the 7 shared borders (the StartScreen-AutoScreen_001_000 and
#    Dungeon-AutoScreen_001_002 borders are walled end to end and get none;
#    Corridor-Stairs has two holes).  That they cover only background is
#    checked in T-mapgen-02.
#
# Updating the golden: UPDATE_REFS=1 (make test-update-refs) does not apply
# to this test.  The golden is games/mapgen/game_data itself: `make
# build-mapgen` (also run by `make all-test-builds`) regenerates it in place
# with these same command lines; review the diff and commit it.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Copy qw( copy );
use File::Find qw( find );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use GD;
use Test::More;
use BankTest qw( $ROOT run_tool slurp );

my $game = "$ROOT/games/mapgen";
my $tmp  = tempdir( CLEANUP => 1 );
my ( $COLS, $ROWS, $TOP, $LEFT, $HERO_W, $HERO_H, $HZ_W ) = ( 24, 16, 1, 1, 16, 16, 8 );
my ( $SW, $SH ) = ( 8 * $COLS, 8 * $ROWS );
my $map_png = 'game_data/png/demo-map-3x2-screens-24x16.png';

######## run the tools like build-mapgen

make_path( "$tmp/game_data/png", "$tmp/game_data/btiles" );
copy( "$game/game_data/png/$_", "$tmp/game_data/png/$_" ) or die "$_: $!"
    for qw( test-tiles.png test-tiles.tiledef demo-map-3x2-screens-24x16.png demo-map-3x2-screens-24x16.mapdef );

my $res = run_tool( cwd => $tmp, timeout => 30, cmd => [ $^X, "$ROOT/tools/btilegen.pl", 'game_data/png/test-tiles.png' ] );
is( $res->{'status'}, 0, 'btilegen: exit 0' ) or diag( $res->{'err'} );
open( my $fh, '>', "$tmp/game_data/btiles/autobtiles.gdata" ) or die $!;
print $fh $res->{'out'};
close( $fh );

$res = run_tool( cwd => $tmp, timeout => 60, cmd => [ $^X, "$ROOT/tools/mapgen.pl",
    '--screen-cols', $COLS, '--screen-rows', $ROWS, '--game-data-dir', 'game_data',
    '--game-area-top', $TOP, '--game-area-left', $LEFT, '--hero-sprite-width', $HERO_W,
    '--hero-sprite-height', $HERO_H, '--auto-hotzones', '--generate-check-map',
    'game_data/png/test-tiles.png', $map_png ] );
is( $res->{'status'}, 0, 'mapgen: exit 0' ) or diag( $res->{'err'} );

######## golden: the outputs equal the checked-in files

sub files_under {
    my $dir = shift;
    my @f;
    find( { no_chdir => 1, wanted => sub { push @f, substr( $_, length( $dir ) + 1 ) if -f } }, $dir );
    return sort @f;
}
my @inputs = map { "png/$_" } qw( test-tiles.png test-tiles.tiledef demo-map-3x2-screens-24x16.png demo-map-3x2-screens-24x16.mapdef );
my %is_input = map { $_ => 1 } @inputs;
my @out = grep { !$is_input{ $_ } } files_under( "$tmp/game_data" );
my @screens = qw( AutoScreen_001_000 AutoScreen_001_002 Corridor Dungeon Stairs StartScreen );
my @expected = sort( ( map { ( "map/$_.gdata", "flow/$_.gdata" ) } @screens ),
    'btiles/autobtiles.gdata', 'check/demo-map-3x2-screens-24x16-check-map.png',
    grep { m{^btiles/auto_} } files_under( "$game/game_data" ) );
is_deeply( \@out, \@expected, 'mapgen + btilegen write exactly the checked-in generated files' );
my @differ = grep { !-f "$game/game_data/$_" or slurp( "$tmp/game_data/$_" ) ne slurp( "$game/game_data/$_" ) } @out;
is( "@differ", '', 'every output equals its checked-in golden' );

######## helpers

# PNG as [ y ][ x ] of 'RRGGBB' (GD, independent of lib/RAGE)
sub read_png {
    my $file = shift;
    my $img = GD::Image->newFromPng( $file, 1 ) or die "GD: $file";
    my @px;
    for my $y ( 0 .. $img->height - 1 ) {
        push @px, [ map { sprintf( '%02X%02X%02X', $img->rgb( $img->getPixel( $_, $y ) ) ) } 0 .. $img->width - 1 ];
    }
    return \@px;
}
sub kv { my %h = ( $_[0] =~ /(\w+)=(\S+)/g ); return \%h }

my $map = read_png( "$tmp/$map_png" );
my $tiles_png = read_png( "$tmp/game_data/png/test-tiles.png" );

# BTILE definitions: name => { rows, cols, comment fields, png => kv of PNG_DATA }
my %btile;
for my $f ( grep { m{^btiles/auto_} } @out ) {
    my $text = slurp( "$tmp/game_data/$f" );
    my ( $comment ) = $text =~ m{^// tiledef line: '([^']*)'}m;
    my ( $name ) = $text =~ /^\s*NAME\s+(\S+)/m;
    my ( $rows ) = $text =~ /^\s*ROWS\s+(\d+)/m;
    my ( $cols ) = $text =~ /^\s*COLS\s+(\d+)/m;
    my ( $png ) = $text =~ /^\s*PNG_DATA\s+(.*)$/m;
    $btile{ $name } = { rows => $rows, cols => $cols, comment => [ split( ' ', $comment // '' ) ], png => kv( $png // '' ), file => $f };
}

# the .tiledef, parsed here: name row col width height [type [meta]]; a
# crumb's type=... meta names the BTILE that its CRUMB placements show
my ( %tiledef, %crumb_btile );
open( $fh, '<', "$tmp/game_data/png/test-tiles.tiledef" ) or die $!;
while ( <$fh> ) {
    s/#.*//;
    my ( $n, $r, $c, $w, $h, $t, @meta ) = split;
    $tiledef{ $n } = { row => $r, col => $c, w => $w, h => $h, type => $t // 'obstacle' } if defined $h;
    $crumb_btile{ $_ } = "test_tiles_r0_$n" for map { /^type=(.*)$/ ? $1 : () } @meta;
}
close( $fh );

# the .mapdef, parsed here: row col key=value...
my ( %meta, %pos_of );
open( $fh, '<', "$tmp/game_data/png/demo-map-3x2-screens-24x16.mapdef" ) or die $!;
while ( <$fh> ) {
    s/#.*//;
    my ( $r, $c, @kv ) = split;
    next if not defined $c;
    $meta{"$r,$c"}{ lc $_->[0] } = $_->[1] for map { /^([^=]+)=(.*)$/ ? [ $1, $2 ] : () } @kv;
}
close( $fh );
for my $r ( 0 .. 1 ) {
    for my $c ( 0 .. 2 ) {
        $pos_of{ $meta{"$r,$c"}{'name'} // sprintf( 'AutoScreen_%03d_%03d', $r, $c ) } = [ $r, $c ];
    }
}
is_deeply( [ sort keys %pos_of ], \@screens, 'screen names: MAPDEF names, AutoScreen_RRR_CCC for the unnamed' );

# screens: name => { lines of the map gdata, placements, hotzones, rules }
my %scr;
for my $s ( @screens ) {
    my $text = slurp( "$tmp/game_data/map/$s.gdata" );
    my %d = ( text => $text, placements => [], hotzones => [] );
    for my $line ( split( /\n/, $text ) ) {
        if ( $line =~ /^\s*(OBSTACLE|DECORATION|ITEM)\s+(.*)$/ ) {
            push @{ $d{'placements'} }, { type => lc $1, %{ kv( $2 ) } };
        } elsif ( $line =~ /^\s*CRUMB\s+(.*)$/ ) {
            my $p = { type => 'crumb', %{ kv( $1 ) } };
            $p->{'BTILE'} = $crumb_btile{ $p->{'TYPE'} // '' } // 'no crumb BTILE of type ' . ( $p->{'TYPE'} // '?' );
            push @{ $d{'placements'} }, $p;
        } elsif ( $line =~ /^\s*HOTZONE\s+(.*)$/ ) {
            push @{ $d{'hotzones'} }, kv( $1 );
        } elsif ( $line !~ /^\s*(BEGIN_SCREEN|END_SCREEN|NAME|DATASET|HERO|TITLE)\b/ ) {
            push @{ $d{'unexpected'} }, $line;
        }
    }
    my $flow = slurp( "$tmp/game_data/flow/$s.gdata" );
    while ( $flow =~ /BEGIN_RULE(.*?)END_RULE/gs ) {
        my $rule = $1;
        my ( $hz ) = $rule =~ /CHECK\s+HERO_OVER_HOTZONE\s+(\S+)/;
        my ( $do ) = $rule =~ /DO\s+WARP_TO_SCREEN\s+(.*)/;
        push @{ $d{'rules'}{ $hz // '?' } }, kv( $do // '' );
    }
    $scr{ $s } = \%d;
}
is_deeply( [ map { @{ $scr{ $_ }{'unexpected'} || [] } } @screens ], [], 'map gdata: only the expected directives' );

######## BTILE definitions

{
    my @bad;
    for my $n ( sort keys %btile ) {
        my $b = $btile{ $n };
        my ( $cn, $r, $c, $w, $h, $t ) = @{ $b->{'comment'} };
        my $p = $b->{'png'};
        push @bad, "$n: file name" if $b->{'file'} ne "btiles/auto_$n.gdata";
        push @bad, "$n: comment" if ( $cn // '' ) ne $n or ( $b->{'rows'} // -1 ) != ( $h // -2 ) or ( $b->{'cols'} // -1 ) != ( $w // -2 );
        push @bad, "$n: PNG_DATA" if ( $p->{'FILE'} // '' ) ne 'game_data/png/test-tiles.png'
            or ( $p->{'XPOS'} // -1 ) != 8 * $c or ( $p->{'YPOS'} // -1 ) != 8 * $r
            or ( $p->{'WIDTH'} // -1 ) != 8 * $w or ( $p->{'HEIGHT'} // -1 ) != 8 * $h
            or grep { !/^(FILE|XPOS|YPOS|WIDTH|HEIGHT)$/ } keys %$p;
        if ( $n =~ /^test_tiles_r0_cell_r(\d+)c(\d+)$/ ) {
            push @bad, "$n: cell btile" if $1 != $r or $2 != $c or $w != 1 or $h != 1 or $t ne 'obstacle';
        } elsif ( $n =~ /^test_tiles_r0_(\w+)$/ and $tiledef{ $1 } ) {
            my $td = $tiledef{ $1 };
            push @bad, "$n: not its tiledef line" if "$r $c $w $h $t" ne "$td->{row} $td->{col} $td->{w} $td->{h} $td->{type}";
        } else {
            push @bad, "$n: unexpected name";
        }
    }
    is( join( '; ', @bad ), '', 'BTILE definitions agree with their tiledef line and the .tiledef' );
}

######## render each screen from its placements

my %covered;	# "screen row,screen col" => { "cell row,cell col" => count }
{
    my ( @bad, %used_type );
    for my $s ( @screens ) {
        my ( $sr, $sc ) = @{ $pos_of{ $s } };
        my ( $x0, $y0 ) = ( $sc * $SW, $sr * $SH );
        my $owner = $covered{"$sr,$sc"} = {};
        for my $p ( @{ $scr{ $s }{'placements'} } ) {
            my $b = $btile{ $p->{'BTILE'} } or do { push @bad, "$s: unknown BTILE $p->{BTILE}"; next };
            push @bad, "$s: $p->{NAME} is $p->{type}, its BTILE is $b->{comment}[5]" if $p->{'type'} ne $b->{'comment'}[5];
            $used_type{ $p->{'type'} }++;
            my ( $r0, $c0 ) = ( $p->{'ROW'} - $TOP, $p->{'COL'} - $LEFT );
            if ( $r0 < 0 or $c0 < 0 or $r0 + $b->{'rows'} > $ROWS or $c0 + $b->{'cols'} > $COLS ) {
                push @bad, "$s: $p->{NAME} outside the screen";
                next;
            }
            for my $r ( 0 .. $b->{'rows'} - 1 ) {
                for my $c ( 0 .. $b->{'cols'} - 1 ) {
                    push @bad, "$s: cell " . ( $r0 + $r ) . ',' . ( $c0 + $c ) . " placed twice" if $owner->{ ( $r0 + $r ) . ',' . ( $c0 + $c ) }++;
                    for my $y ( 0 .. 7 ) {
                        for my $x ( 0 .. 7 ) {
                            my $want = $tiles_png->[ $b->{'png'}{'YPOS'} + 8 * $r + $y ][ $b->{'png'}{'XPOS'} + 8 * $c + $x ];
                            my $got  = $map->[ $y0 + 8 * ( $r0 + $r ) + $y ][ $x0 + 8 * ( $c0 + $c ) + $x ];
                            if ( $want ne $got ) {
                                push @bad, "$s: $p->{NAME} differs from the map at cell " . ( $r0 + $r ) . ',' . ( $c0 + $c );
                                last;
                            }
                        }
                    }
                }
            }
        }
        for my $r ( 0 .. $ROWS - 1 ) {
            for my $c ( 0 .. $COLS - 1 ) {
                next if $owner->{"$r,$c"};
                my %col = map { $_ => 1 } map { @{ $map->[ $y0 + 8 * $r + $_ ] }[ $x0 + 8 * $c .. $x0 + 8 * $c + 7 ] } 0 .. 7;
                push @bad, "$s: cell $r,$c has no BTILE but is not background" if grep { $_ ne '000000' and $_ ne '00FF00' } keys %col;
            }
        }
    }
    is( join( "\n", @bad ), '', 'every screen rebuilt from its BTILE placements equals the map; the rest is background' );
    # candy, shovel and truck (2x2 items), candy_holder, shovel_holder,
    # spot_1 and truck_holder (2x2 decorations) and redpill (1x1 crumb) are
    # on the map: under 6 cells, they are placed whole with their type (#498)
    is_deeply( [ sort keys %used_type ], [ 'crumb', 'decoration', 'item', 'obstacle' ],
        'the demo map holds obstacles, decorations, items and crumbs (#498)' );
}

######## MAPDEF metadata

for my $s ( @screens ) {
    my $m = $meta{ join( ',', @{ $pos_of{ $s } } ) } || {};
    my $t = $scr{ $s }{'text'};
    like( $t, qr/^\s*NAME\s+\Q$s\E\s*$/m, "$s: NAME" );
    like( $t, qr/^\s*DATASET\s+\Q$m->{dataset}\E\s*$/m, "$s: DATASET from MAPDEF" ) if defined $m->{'dataset'};
    like( $t, qr/^\s*HERO\s+STARTUP_XPOS=\Q$m->{'hero.startup_xpos'}\E\s+STARTUP_YPOS=\Q$m->{'hero.startup_ypos'}\E\s*$/m, "$s: HERO from MAPDEF" );
    if ( defined $m->{'title'} ) {
        ( my $title = $m->{'title'} ) =~ s/_/ /g;
        like( $t, qr/^\s*TITLE\s+"\Q$title\E"\s*$/m, "$s: TITLE from MAPDEF, '_' as spaces" );
    } else {
        unlike( $t, qr/^\s*TITLE/m, "$s: no TITLE" );
    }
}

######## hotzones and warp rules

# the green rectangle(s) of the map, as global pixel boxes, per screen (green
# pixels of the BTILE art, in cells with a placement, do not count)
my %green;
for my $y ( 0 .. $#$map ) {
    for my $x ( 0 .. $#{ $map->[0] } ) {
        next if $map->[ $y ][ $x ] ne '00FF00';
        my $s = int( $y / $SH ) . ',' . int( $x / $SW );
        next if $covered{ $s }{ int( ( $y % $SH ) / 8 ) . ',' . int( ( $x % $SW ) / 8 ) };
        my $g = $green{ $s } //= [ $x, $y, $x, $y ];
        $g->[0] = $x if $x < $g->[0];
        $g->[2] = $x if $x > $g->[2];
        $g->[3] = $y;
    }
}
is( scalar( keys %green ), 1, 'the map has one green rectangle (a user hotzone)' );

{
    my ( @bad, @pairs, %hz_box );
    # local box of each hotzone (game-area origin removed)
    for my $s ( @screens ) {
        for my $h ( @{ $scr{ $s }{'hotzones'} } ) {
            my ( $x, $y ) = ( $h->{'X'} - 8 * $LEFT, $h->{'Y'} - 8 * $TOP );
            $hz_box{"$s/$h->{NAME}"} = [ $x, $y, $x + $h->{'PIX_WIDTH'} - 1, $y + $h->{'PIX_HEIGHT'} - 1 ];
        }
    }
    for my $s ( @screens ) {
        my ( $sr, $sc ) = @{ $pos_of{ $s } };
        for my $h ( @{ $scr{ $s }{'hotzones'} } ) {
            my $id = "$s/$h->{NAME}";
            my ( $x1, $y1, $x2, $y2 ) = @{ $hz_box{ $id } };
            my $rules = $scr{ $s }{'rules'}{ $h->{'NAME'} } || [];
            my $g = $green{"$sr,$sc"};
            if ( $g and "$x1 $y1 $x2 $y2" eq join( ' ', $g->[0] - $sc * $SW, $g->[1] - $sr * $SH, $g->[2] - $sc * $SW, $g->[3] - $sr * $SH ) ) {
                push @bad, "$id: the user hotzone has a rule" if @$rules;
                delete $green{"$sr,$sc"};
                next;
            }
            # a border hotzone: which edge, and the neighbour across it
            my ( $dr, $dc, $axis );
            if    ( $x2 == $SW - 1 and $x1 == $SW - $HZ_W ) { ( $dr, $dc, $axis ) = ( 0, 1, 'X' ) }
            elsif ( $x1 == 0 and $x2 == $HZ_W - 1 )         { ( $dr, $dc, $axis ) = ( 0, -1, 'X' ) }
            elsif ( $y2 == $SH - 1 and $y1 == $SH - $HZ_W ) { ( $dr, $dc, $axis ) = ( 1, 0, 'Y' ) }
            elsif ( $y1 == 0 and $y2 == $HZ_W - 1 )         { ( $dr, $dc, $axis ) = ( -1, 0, 'Y' ) }
            else { push @bad, "$id: not on a screen border, $HZ_W pixels thick"; next }
            my ( $n ) = grep { "@{ $pos_of{ $_ } }" eq ( $sr + $dr ) . ' ' . ( $sc + $dc ) } @screens;
            if ( not $n ) { push @bad, "$id: no screen across the border"; next }
            # the linked hotzone: the mirror box in the neighbour
            my @mirror = $axis eq 'X'
                ? ( $SW - 1 - $x2, $y1, $SW - 1 - $x1, $y2 )
                : ( $x1, $SH - 1 - $y2, $x2, $SH - 1 - $y1 );
            my ( $link ) = grep { $_ =~ m{^\Q$n\E/} and "@{ $hz_box{ $_ } }" eq "@mirror" } sort keys %hz_box;
            push @bad, "$id: no matching hotzone in $n" if not $link;
            push @pairs, $id;
            # one rule: warp to the neighbour, hero just outside the linked hotzone, inside the game area
            if ( @$rules != 1 ) { push @bad, "$id: " . scalar( @$rules ) . " rules"; next }
            my $r = $rules->[0];
            push @bad, "$id: warps to " . ( $r->{'DEST_SCREEN'} // '?' ) . ", not $n" if ( $r->{'DEST_SCREEN'} // '' ) ne $n;
            my $other = $axis eq 'X' ? 'Y' : 'X';
            push @bad, "$id: rule sets DEST_HERO_$other" if exists $r->{"DEST_HERO_$other"};
            my $v = $r->{"DEST_HERO_$axis"} // -999;
            my ( $origin, $size, $hero ) = $axis eq 'X' ? ( 8 * $LEFT, $SW, $HERO_W ) : ( 8 * $TOP, $SH, $HERO_H );
            my $want = ( $dr + $dc ) > 0
                ? $origin + $HZ_W                            # entering from the left/top: just after the linked hotzone
                : $origin + $size - $HZ_W - $hero;           # entering from the right/bottom: hero ends just before it
            push @bad, "$id: DEST_HERO_$axis=$v, expected $want" if $v != $want;
        }
    }
    is( join( "\n", @bad ), '', 'hotzones: user hotzone without rule; border hotzones paired, with a warp just outside the linked one' );
    is( scalar( keys %green ), 0, 'the green rectangle is a hotzone with its exact box' );
    # 7 borders between the 2x3 screens: 2 walled end to end
    # (StartScreen-AutoScreen_001_000, Dungeon-AutoScreen_001_002) with no
    # hotzone, Corridor-Stairs with 2 holes, the other 4 with 1 hole; one
    # hotzone on each side of each hole
    is( scalar( @pairs ), 12, '12 border hotzones (6 holes in the shared borders x 2 sides)' );
}

######## check map

{
    my $check = read_png( "$tmp/game_data/check/demo-map-3x2-screens-24x16-check-map.png" );
    is( scalar( @$check ) . 'x' . scalar( @{ $check->[0] } ), scalar( @$map ) . 'x' . scalar( @{ $map->[0] } ), 'check map: same size as the map' );
    my @want = map { [ ('000000') x scalar( @{ $map->[0] } ) ] } 0 .. $#$map;
    my $rect = sub {
        my ( $x1, $y1, $x2, $y2, $col ) = @_;
        for my $x ( $x1 .. $x2 ) { $want[ $y1 ][ $x ] = $want[ $y2 ][ $x ] = $col }
        for my $y ( $y1 .. $y2 ) { $want[ $y ][ $x1 ] = $want[ $y ][ $x2 ] = $col }
    };
    for my $r ( 0 .. 1 ) { for my $c ( 0 .. 2 ) { $rect->( $c * $SW, $r * $SH, ( $c + 1 ) * $SW - 1, ( $r + 1 ) * $SH - 1, 'FFFFFF' ) } }
    for my $s ( @screens ) {
        my ( $sr, $sc ) = @{ $pos_of{ $s } };
        for my $p ( @{ $scr{ $s }{'placements'} } ) {
            my $b = $btile{ $p->{'BTILE'} } or next;
            my ( $x, $y ) = ( $sc * $SW + 8 * ( $p->{'COL'} - $LEFT ), $sr * $SH + 8 * ( $p->{'ROW'} - $TOP ) );
            my $colour = { item => '0000FF', crumb => 'FFFF00' }->{ $p->{'type'} } // 'FF0000';
            $rect->( $x, $y, $x + 8 * $b->{'cols'} - 1, $y + 8 * $b->{'rows'} - 1, $colour );
        }
    }
    for my $s ( @screens ) {
        my ( $sr, $sc ) = @{ $pos_of{ $s } };
        for my $h ( @{ $scr{ $s }{'hotzones'} } ) {
            my ( $x, $y ) = ( $sc * $SW + $h->{'X'} - 8 * $LEFT, $sr * $SH + $h->{'Y'} - 8 * $TOP );
            $rect->( $x, $y, $x + $h->{'PIX_WIDTH'} - 1, $y + $h->{'PIX_HEIGHT'} - 1, '00FF00' );
        }
    }
    my $wrong = 0;
    for my $y ( 0 .. $#want ) {
        $wrong += grep { $want[ $y ][ $_ ] ne ( $check->[ $y ][ $_ ] // '' ) } 0 .. $#{ $want[ $y ] };
    }
    is( $wrong, 0, 'check map: outlines recomputed from the gdata (screens white, BTILEs red, items blue, crumbs yellow, hotzones green)' );
}

done_testing();

#!/usr/bin/env perl
# T-datagen-01: golden output per directive family (doc/testing/TEST-PLAN.md §5.1)
#
# Each family is a small game: the shared base fixture
# (tests/tools/fixtures/datagen/base) with the family's overlay
# (fixtures/datagen/01/<family>/overlay) copied on top.  datagen's whole
# output tree (features.h, game_data.h, game_data.c, asm_game_data.asm, and
# for 128K the dataset/codeset sources, banked/128/game_data_128.c and the
# tracker files datagen moves there) must equal fixtures/datagen/01/<family>/golden
# file by file.
#
#   base       minimal 48K game: one btile, sprite, hero, screen, GAME_CONFIG
#   gfx        BTILE/SPRITE: frames, sequences, multi-cell, PNG_DATA, PNG_MASK,
#              animated btile, enemies using the sprites
#   hero       HERO: sequences, STEADY_FRAMES, fractional steps, DAMAGE_MODE,
#              BULLET with weapon item and autofire
#   screen     SCREEN: TITLE, DEFINE + SCREEN_DATA, OBSTACLE/DECORATION/HARMFUL
#              with state, ENEMY, ITEM, CRUMB, HOTZONE (cells and pixels), BACKGROUND
#   flow       RULE: the three WHENs, __EVENTS__, rule deduplication, custom
#              check/action functions, flow vars, name resolution (hotzone, screen, btile)
#   config     GAME_CONFIG: SPRITE_ENGINE JSP, areas, SOUND, COLOR MONO,
#              CUSTOM_CHARSET, CUSTOM_STATE_DATA, LOADING_SCREEN, BINARY_DATA
#              (plain and ZX0, needs z88dk-zx0), SINGLE_USE_BLOB, CRUMB_TYPE with
#              action, every GAME_FUNCTION type
#   banked128  128K: two datasets, btile DATASET home, codeset function with its
#              source file, BINARY_DATA in a codeset, arkos2 TRACKER (.asm songs
#              and effects), dataset and events rules
#
# The goldens were checked by hand against the fixtures when first made:
#   base       Block bytes and attr, hero sprite column format, asset tables, heap
#   gfx        btile arena dedupe and overlap offsets, btile ids sorted by name,
#              animation record, Ghost frame bytes and offsets, sequences, PNG
#              btile pixels and attr, PNG sprite mask and pixels, enemy data
#   hero       sequence indexes, steady frames, fractional and diagonal steps,
#              XMAX/YMAX, damage mode, bullet thresholds, item/weapon macros
#   screen     SCREEN_DATA positions offset by the game area, state indexes,
#              hotzone pixel boxes, crumb, background
#   flow       rule dedupe, hotzone/screen/btile indexes, warp flags, custom
#              tables, flow var count, events table
#   config     charset bytes, BINARY_DATA slice, ZX0 data (round trip with
#              z88dk-dzx0), mono attrs, JSP constants, game functions
#   banked128  dataset/codeset split, codeset bank, tracker defines and songs,
#              screen-to-dataset map
# The BUILD_MAX_DATASET_SIZE value is masked in
# the comparison: it is D-01's subject (T-datagen-08).  Enemies set
# SEQUENCE_DELAY and CUSTOM_CHARSET's range starts at 32, so D-10 and D-25 are
# not recorded.  Outputs are identical for PERL_HASH_SEED 0..9 (D-02, fixed in
# #217: the per-dataset sections of banked128's game_data.h followed hash order).
#
# Regenerate (then review every change before committing):
#   make test-update-refs ONLY=T-datagen-01
# which runs this file with UPDATE_REFS=1; without it the goldens are never written.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use DatagenTest qw( $FIXDIR make_game run_datagen slurp gen_files );
use Test::More;

my @families = qw( base gfx hero screen flow config banked128 );
my $update = ( $ENV{'UPDATE_REFS'} // '' ) eq '1';

sub masked {
    my $text = shift;
    $text =~ s/^(#define\tBUILD_MAX_DATASET_SIZE\t+)\d+$/${1}<masked: D-01>/mg;
    return $text;
}

for my $fam ( @families ) {
    my $dir = "$FIXDIR/01/$fam";
    my $tmp = make_game( -d "$dir/overlay" ? "$dir/overlay" : () );
    my $res = run_datagen( $tmp );
    is( $res->{status}, 0, "$fam: datagen exits 0" ) or diag( $res->{err} );

    if ( $update ) {
        system( 'rm', '-rf', "$dir/golden" ) == 0 or die "rm $dir/golden failed\n";
        system( 'cp', '-r', $res->{gen}, "$dir/golden" ) == 0 or die "cp to $dir/golden failed\n";
        note( "$fam: golden rewritten in $dir/golden: review it before committing" );
        next;
    }

    my $got  = gen_files( $res->{gen} );
    my $want = -d "$dir/golden" ? gen_files( "$dir/golden" ) : [];
    is_deeply( $got, $want, "$fam: same file list as the golden" );
    for my $f ( @$want ) {
        next unless -f "$res->{gen}/$f";
        my @g = split( /\n/, masked( slurp( "$res->{gen}/$f" ) ), -1 );
        my @w = split( /\n/, masked( slurp( "$dir/golden/$f" ) ), -1 );
        my ( $i ) = grep { ( $g[ $_ ] // '<EOF>' ) ne ( $w[ $_ ] // '<EOF>' ) } 0 .. ( @g > @w ? $#g : $#w );
        ok( !defined $i, "$fam: $f equals the golden" )
            or diag( sprintf( "first difference at line %d:\n  got:  %s\n  want: %s",
                $i + 1, $g[ $i ] // '<EOF>', $w[ $i ] // '<EOF>' ) );
    }
}

done_testing();

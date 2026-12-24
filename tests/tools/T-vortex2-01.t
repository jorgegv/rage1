#!/usr/bin/env perl
# T-vortex2-01: the Vortex2 player on the CPC plays at the ZX pitch (#385, #513)
#
# The CPC PSG runs at 1 MHz and the ZX AY at 1.7734 MHz, so the CPC build of
# the player (engine/banked_code/128/vortex2-player_asm.inc) must scale the
# periods of the song: the note table in INIT and the hardware envelope period
# in PLAY. One harness per machine plays 500 frames of music1.pt3 of
# games/minimal_vortex2_cpc under z88dk-ticks, with an envelope slide set by
# hand after INIT (the song has no envelopes; the player writes R11-R12 every
# frame anyway): 20, 27, 34... up to 3513. After each frame it keeps a copy
# of the 14 registers the player sends (AYREGS), read from the final RAM.
#
#   -notes     each of the 96 CPC notes is round( ZX note / 1.7734 )
#   -slide     the ZX envelope period is the slide set by the harness
#   -envelope  in every frame the CPC one is round( ZX one / 1.7734 )
#   -others    R6-R10 and R13 are the same on both (R0-R5, the tones, also
#              carry pitch offsets, which are not scaled)
#
# Needs z88dk-z80asm and z88dk-ticks; skipped without them.

use strict;
use warnings;
use FindBin;
use Cwd qw( realpath );
use File::Temp qw( tempdir );
use Test::More;

my $root = realpath( "$FindBin::Bin/../.." );
my @missing = grep { system( "command -v $_ >/dev/null 2>&1" ) != 0 } qw( z88dk-z80asm z88dk-ticks );
plan( skip_all => "no @missing" ) if @missing;

my $frames = 500;
my ( $base, $step ) = ( 20, 7 );
my $tmp = tempdir( CLEANUP => 1 );

# play( 'zx' | 'cpc' ): the 96 note periods and, per frame, [ R0 .. R13 ]
sub play {
    my $hw = shift;
    open( my $fh, '>', "$tmp/$hw.asm" ) or die $!;
    print $fh "defc VT2_HARDWARE_CPC = " . ( $hw eq 'cpc' ? 1 : 0 ) . "\n", <<"EOF_ASM";
section code_psg
org 0x4000
    ld sp,0x3ff0
    ld hl,song
    call ay_vt2_init
    ld hl,$base
    ld (EnvBase),hl
    ld hl,$step
    ld (ESldAdd),hl
    ld a,1
    ld (Env_Del),a
    ld (CurEDel),a
    ld bc,$frames
    ld de,0x8000
frame:
    push bc
    push de
    call ay_vt2_play
    pop de
    ld hl,asm_VT_AYREGS
    ld bc,14
    ldir
    pop bc
    dec bc
    ld a,b
    or c
    jr nz,frame
done:
    jr done
include "$root/engine/banked_code/128/vortex2-player_asm.inc"
section data_psg
song:
BINARY "$root/games/minimal_vortex2_cpc/game_data/music/music1.pt3"
EOF_ASM
    close( $fh );
    my $out = `cd '$tmp' && z88dk-z80asm -b -m -o=$hw.bin $hw.asm 2>&1`;
    is( $? >> 8, 0, "T-vortex2-01 ($hw): the harness builds" ) or BAIL_OUT( $out );
    my %sym;
    open( $fh, '<', "$tmp/$hw.map" ) or die "$tmp/$hw.map: $!";
    while ( <$fh> ) {
        $sym{ $1 } = $2 if /^(\w+)\s+=\s+\$([0-9A-F]{4})\s*;\s*addr\b/;
    }
    close( $fh );
    for my $s ( qw( done NT_ ) ) {
        defined( $sym{ $s } ) or BAIL_OUT( "$hw: no $s in the map" );
    }
    my ( $bin ) = grep { -s } glob( "$tmp/$hw*.bin" );
    $out = `z88dk-ticks -l 0x4000 -pc 0x4000 -end $sym{done} -output '$tmp/$hw.ram' '$bin' 2>&1`;
    open( $fh, '<:raw', "$tmp/$hw.ram" ) or BAIL_OUT( "$hw: no RAM dump: $out" );
    my $ram = do { local $/; <$fh> };
    close( $fh );
    return [ unpack( 'v96', substr( $ram, hex( $sym{NT_} ) ) ) ],
        [ map { [ unpack( 'C14', substr( $ram, 0x8000 + 14 * $_ ) ) ] } 0 .. $frames - 1 ];
}

sub scaled { return map { int( $_ / 1.7734 + 0.5 ) } @_; }
sub envelope { return map { $_->[ 11 ] + 256 * $_->[ 12 ] } @_; }
sub others { return map { join( ' ', @{ $_ }[ 6 .. 10, 13 ] ) } @_; }

my ( $zx_notes, $zx ) = play( 'zx' );
my ( $cpc_notes, $cpc ) = play( 'cpc' );

is_deeply( $cpc_notes, [ scaled( @$zx_notes ) ], 'T-vortex2-01-notes: the 96 CPC notes are at the ZX pitch' );
my @env = envelope( @$zx );
is_deeply( \@env, [ map { $base + $step * $_ } 0 .. $frames - 1 ], 'T-vortex2-01-slide: the ZX envelope slides as set' );
is_deeply( [ envelope( @$cpc ) ], [ scaled( @env ) ], 'T-vortex2-01-envelope: the CPC envelope is at the ZX pitch' );
is_deeply( [ others( @$cpc ) ], [ others( @$zx ) ], 'T-vortex2-01-others: R6-R10 and R13 as on the ZX' );

done_testing();

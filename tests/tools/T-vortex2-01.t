#!/usr/bin/env perl
# T-vortex2-01: the Vortex2 player on the CPC plays at the ZX pitch (#385, #513)
#
# The CPC PSG runs at 1 MHz and the ZX AY at 1.7734 MHz. The player
# (engine/banked_code/128/vortex2-player_asm.inc) works with the ZX periods on
# both machines and leaves them in its register image, asm_VT_AYREGS; the CPC
# output routine, asm_vt_hardware_out, sends them to the PSG divided by
# 1.7734. Harnesses under z88dk-ticks:
#
#   -song    500 frames of music1.pt3 of games/minimal_vortex2_cpc, with an
#            envelope slide set by hand after INIT (the song has no
#            envelopes): the register image of every frame is the same on both
#            machines
#   -tone, -envelope, -noise, -rest
#            the CPC output routine alone, on register images made here:
#            tone periods from 0 to 4095 (also with the top 4 bits set, which
#            the ZX AY ignores), envelope periods from 0 to 65535 and all the
#            noise values. tools/aytrace.pl decodes what the PSG gets: tone
#            and envelope periods at most 3 cents worse than the nearest one
#            to ZX / 1.7734 (above 4095: at most 5 cents off), the nearest
#            noise period, and R7-R10 and R13 as they are (R13 not written
#            when bit 7 is set)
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

my $clocks = 1773400 / 1000000;
my $tmp = tempdir( CLEANUP => 1 );

# build( name, cpc?, harness code, data ): the binary and its symbols
sub build {
    my ( $name, $cpc, $code, $data ) = @_;
    open( my $fh, '>', "$tmp/$name.asm" ) or die $!;
    print $fh "defc VT2_HARDWARE_CPC = $cpc\nsection code_psg\norg 0x4000\n    ld sp,0x3ff0\n${code}done:\n    jr done\n",
        "include \"$root/engine/banked_code/128/vortex2-player_asm.inc\"\nsection data_psg\n$data";
    close( $fh );
    my $out = `cd '$tmp' && z88dk-z80asm -b -m -o=$name.bin $name.asm 2>&1`;
    is( $? >> 8, 0, "T-vortex2-01 ($name): the harness builds" ) or BAIL_OUT( $out );
    my %sym;
    open( $fh, '<', "$tmp/$name.map" ) or die "$tmp/$name.map: $!";
    while ( <$fh> ) {
        $sym{ $1 } = $2 if /^(\w+)\s+=\s+\$([0-9A-F]{4})\s*;\s*addr\b/;
    }
    close( $fh );
    my ( $bin ) = grep { -s } glob( "$tmp/$name*.bin" );
    return $bin, \%sym;
}

# song( name, cpc? ): the register image of each frame, as text
my $frames = 500;
sub song {
    my ( $name, $cpc ) = @_;
    my ( $bin, $sym ) = build( $name, $cpc, <<"EOF_ASM", "song:\nBINARY \"$root/games/minimal_vortex2_cpc/game_data/music/music1.pt3\"\n" );
    ld hl,song
    call ay_vt2_init
    ld hl,20
    ld (EnvBase),hl
    ld hl,7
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
EOF_ASM
    my $out = `z88dk-ticks -l 0x4000 -pc 0x4000 -end $sym->{done} -output '$tmp/$name.ram' '$bin' 2>&1`;
    open( my $fh, '<:raw', "$tmp/$name.ram" ) or BAIL_OUT( "$name: no RAM dump: $out" );
    my $ram = do { local $/; <$fh> };
    close( $fh );
    return map { join( ' ', unpack( 'C14', substr( $ram, 0x8000 + 14 * $_ ) ) ) } 0 .. $frames - 1;
}

my @zx = song( 'zx', 0 );
is( ( split( ' ', $zx[ -1 ] ) )[ 11 ] + 256 * ( split( ' ', $zx[ -1 ] ) )[ 12 ], 20 + 7 * ( $frames - 1 ),
    'T-vortex2-01-song: the envelope slides as set' );
is_deeply( [ song( 'cpc', 1 ) ], \@zx, 'T-vortex2-01-song: the same register image on the CPC' );

# register images: [ R0 .. R13 ] from tone, tone + 0xF000, 4095 - tone, noise, envelope
my @tone = ( 0 .. 299, map { 300 + 19 * $_ } 0 .. 199 );
my @in = map {
    my ( $n, $t ) = ( $_, $tone[ $_ ] );
    [ unpack( 'C6', pack( 'v3', $t, 0xF000 | $t, 4095 - $t ) ), $n & 255, 64 + $n % 64, $n % 32, 5, 16,
        unpack( 'C2', pack( 'v', $n < 300 ? $n : 65535 - 327 * ( 499 - $n ) ) ), $n % 3 ? 255 : $n % 16 ]
} 0 .. $#tone;
my ( $bin, $sym ) = build( 'out', 1, <<"EOF_ASM", "images:\n" . join( '', map { 'defb ' . join( ',', @$_ ) . "\n" } @in ) );
    ld hl,images
    ld bc,@{[ scalar( @in ) ]}
frame:
    push bc
    ld de,asm_VT_AYREGS
    ld bc,14
    ldir
    push hl
    call asm_vt_hardware_out
    pop hl
    pop bc
    dec bc
    ld a,b
    or c
    jr nz,frame
EOF_ASM
my @out = map { { map { /^(\d+)=(\w+)$/ ? ( $1 => hex( $2 ) ) : () } split } }
    `z88dk-ticks -trace -l 0x4000 -pc 0x4000 -end $sym->{done} '$bin' | '$root/tools/aytrace.pl' -h cpc -f $sym->{frame} -m ff`;
is( scalar( @out ), scalar( @in ), 'T-vortex2-01: a frame of PSG writes for each register image' ) or BAIL_OUT( "no trace" );

# cents( ZX period, PSG period ): how far the PSG one is from the ZX pitch
sub cents { my ( $zx, $cpc ) = @_; return abs( 1200 * log( $zx / $clocks / $cpc ) / log( 2 ) ); }
sub nearest { return int( $_[ 0 ] / $clocks + 0.5 ); }
# off( ZX period, PSG period ): not a right one
sub off {
    my ( $zx, $cpc ) = @_;
    return $cpc != nearest( $zx ) if $zx == 0 or $cpc <= 0;
    return cents( $zx, $cpc ) > ( $zx < 4096 ? 3 + cents( $zx, nearest( $zx ) ) : 5 );
}
sub period { my ( $r, $n ) = @_; return $r->[ $n ] + 256 * $r->[ $n + 1 ]; }
my ( @tone_off, @envelope_off, @noise_off, @rest_off );
for my $n ( 0 .. $#in ) {
    my ( $in, $out ) = ( $in[ $n ], [ map { $out[ $n ]{ $_ } // -1 } 0 .. 13 ] );
    for my $c ( 0, 2, 4 ) {
        push @tone_off, period( $in, $c ) . ' -> ' . period( $out, $c ) if off( period( $in, $c ) & 4095, period( $out, $c ) );
    }
    push @envelope_off, period( $in, 11 ) . ' -> ' . period( $out, 11 ) if off( period( $in, 11 ), period( $out, 11 ) );
    push @noise_off, "$in->[6] -> $out->[6]" if $out->[6] != nearest( $in->[6] & 31 );
    push @rest_off, $n if "@$out[ 7 .. 10, 13 ]" ne "@$in[ 7 .. 10 ] " . ( $in->[13] & 128 ? -1 : $in->[13] );
}
is_deeply( \@tone_off, [], 'T-vortex2-01-tone: tone periods at the ZX pitch' );
is_deeply( \@envelope_off, [], 'T-vortex2-01-envelope: envelope periods at the ZX pitch' );
is_deeply( \@noise_off, [], 'T-vortex2-01-noise: noise periods at the ZX pitch' );
is_deeply( \@rest_off, [], 'T-vortex2-01-rest: R7-R10 and R13 as they are' );

done_testing();

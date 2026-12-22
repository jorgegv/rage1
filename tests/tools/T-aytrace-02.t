#!/usr/bin/env perl
# T-aytrace-02: the CPC AY effects of the SOUND events
# (engine/src/audio_cpc_ay_sfx.c, #358), register by register under z88dk-ticks
#
# A harness built for +cpc (with the firmware-free tests/lib/cpc/ticks_crt0.asm)
# plays each built-in effect with audio_cpc_sfx_play() and calls
# audio_cpc_sfx_tick() once per frame, as the 50 Hz ISR does, without tracker
# music; tools/aytrace.pl decodes the PPI writes. Each effect's 8 bytes are
# read from the binary and the writes must be the ones they describe:
#
#   -frames   each frame of the effect writes R6 (noise period, only with
#             noise), R4-R5 (tone period, 12 bits), R7 (mixer: channels A and
#             B off, channel C tone/noise as the effect says) and R10 (volume)
#   -sweep    the period changes by the effect's change every frame, and the
#             volume drops one step every <decay> frames
#   -end      after its last frame the effect writes R10 = 0 once, then
#             nothing
#   -replace  a new effect started while one plays replaces it at once
#
# Needs zcc and z88dk-ticks; skipped without them. With tracker music the
# mixer of channels A and B is read back from the PSG: z88dk-ticks has no
# PSG, so that path is not covered here.

use strict;
use warnings;
use FindBin;
use Cwd qw( realpath );
use File::Basename qw( dirname );
use File::Temp qw( tempdir );
use Test::More;

my $root = "$FindBin::Bin/../..";
my $crt0 = "$root/tests/lib/cpc/ticks_crt0.asm";
my @missing = grep { system( "command -v $_ >/dev/null 2>&1" ) != 0 } qw( zcc z88dk-ticks );
push @missing, $crt0 if not -f $crt0;
plan( skip_all => "no @missing" ) if @missing;

# z88dk 2.2/2.3 (the CI image) name the classic CRT pieces .asm, 2.4 .inc:
# as the ticks rule of Makefile-cpc-flat, tell the startup which (#411)
my $zcc = `command -v zcc`;
chomp( $zcc );
my $z88dk = ( $ENV{ZCCCFG} || dirname( realpath( $zcc ) ) . '/../lib/config/' ) . '/../..';
my $ticks_cflags = -f "$z88dk/lib/crt/classic/crt_section.asm" ? '-pragma-define:TICKS_CRT_CLASSIC_ASM=1' : '';

my $tmp = tempdir( CLEANUP => 1 );
my @effects = qw( shot hit boom jump item beep nope alarm );
my $EXTRA = 3;		# ticks after each effect's own frames

open( my $fh, '>', "$tmp/features.h" ) or die $!;
print $fh "#define BUILD_FEATURE_PLATFORM_CPC464\n#define BUILD_FEATURE_AUDIO_SFX_BACKEND_CPC_SOUND\n";
close( $fh );
open( $fh, '>', "$tmp/harness.c" ) or die $!;
print $fh <<EOF;
#include <stdint.h>
#include "features.h"
#include "rage1/audio_cpc_psg.h"
void audio_cpc_sfx_play( void *sfx ) __z88dk_fastcall;
void audio_cpc_sfx_tick( void );
@{[ join( "\n", map { "extern const uint8_t audio_cpc_sfx_$_\[\];" } @effects ) ]}
const uint8_t *effects[] = { @{[ join( ', ', map { "audio_cpc_sfx_$_" } @effects ) ]} };
// the frame mark of aytrace.pl: called before each tick.  Not empty: z88dk
// 2.5's zsdcc compiles an empty function as an alias of the library's l_ret,
// which other code also reaches (#271)
volatile uint8_t frames;
void frame( void ) { frames++; }
void main( void ) {
    uint8_t i, n;
    for ( i = 0; i < sizeof( effects ) / sizeof( effects[0] ); i++ ) {
        audio_cpc_sfx_play( (void *) effects[ i ] );
        for ( n = effects[ i ][7] + $EXTRA; n; n-- ) {
            frame();
            audio_cpc_sfx_tick();
        }
    }
    // -replace: jump, then hit after 2 frames
    audio_cpc_sfx_play( (void *) audio_cpc_sfx_jump );
    frame(); audio_cpc_sfx_tick();
    frame(); audio_cpc_sfx_tick();
    audio_cpc_sfx_play( (void *) audio_cpc_sfx_hit );
    frame(); audio_cpc_sfx_tick();
}
EOF
close( $fh );

my $out = `cd '$tmp' && zcc +cpc -compiler=sdcc -crt0='$crt0' $ticks_cflags -I'$tmp' -I'$root/engine/include' harness.c '$root/engine/src/audio_cpc_ay_sfx.c' '$root/engine/src/audio_cpc_psg.c' -o h.bin -m 2>&1`;
is( $? >> 8, 0, 'T-aytrace-02: the harness builds' ) or BAIL_OUT( $out );

# the symbols of the map, name => address
my %sym;
open( $fh, '<', "$tmp/h.map" ) or die "$tmp/h.map: $!";
while ( <$fh> ) {
    $sym{ $1 } = hex( $2 ) if /^(\w+)\s+=\s+\$([0-9A-F]{4})\s*;\s*addr\b/;
}
close( $fh );
for my $s ( qw( _frame ticks_exit ), map { "_audio_cpc_sfx_$_" } @effects ) {
    defined( $sym{ $s } ) or BAIL_OUT( "no $s in the map" );
}
open( $fh, '<:raw', "$tmp/h.bin" ) or die $!;
my $bin = do { local $/; <$fh> };
close( $fh );
my $org = 0x1200;

my @frames = map { chomp; [ split( / /, $_ ) ] }
    `z88dk-ticks -trace -l $org -end @{[ sprintf( '%04X', $sym{ticks_exit} ) ]} '$tmp/h.bin' | '$root/tools/aytrace.pl' -h cpc -f @{[ sprintf( '%04X', $sym{_frame} ) ]}`;
shift( @$_ ) for @frames;	# the F<n> label

# the writes of one frame of effect bytes @b at frame $k (undef: the end)
sub expected_frame {
    my ( $k, @b ) = @_;
    my ( $period, $change, $noise, $tone, $vol, $decay, $len ) =
        ( $b[0] | $b[1] << 8, unpack( 's', pack( 'S', $b[2] | $b[3] << 8 ) ), $b[4], $b[5], $b[6] & 15, $b[6] >> 4, $b[7] );
    return [ '10=00' ] if $k == $len;
    return [] if $k > $len;
    my $p = ( $period + $k * $change ) & 0xffff;
    my $v = $decay ? $vol - int( $k / $decay ) : $vol;
    $v = 0 if $v < 0;
    my $mixer = 0x1b | ( $tone ? 0 : 0x04 ) | ( $noise ? 0 : 0x20 );
    return [ ( $noise ? sprintf( '6=%02X', $noise ) : () ),
             sprintf( '4=%02X', $p & 0xff ), sprintf( '5=%02X', ( $p >> 8 ) & 0x0f ),
             sprintf( '7=%02X', $mixer ), sprintf( '10=%02X', $v ) ];
}

my $f = 0;
for my $e ( @effects ) {
    my @b = unpack( 'C8', substr( $bin, $sym{ "_audio_cpc_sfx_$e" } - $org, 8 ) );
    my ( @got, @want );
    for my $k ( 0 .. $b[7] + $EXTRA - 1 ) {
        push @got, join( ' ', @{ $frames[ $f++ ] // [ 'MISSING' ] } );
        push @want, join( ' ', @{ expected_frame( $k, @b ) } );
    }
    is_deeply( \@got, \@want, "T-aytrace-02-frames/sweep/end: $e (@b)" );
}
is_deeply( [ map { join( ' ', @{ $frames[ $f + $_ ] // [ 'MISSING' ] } ) } 0 .. 2 ],
    [ map { join( ' ', @$_ ) } expected_frame( 0, unpack( 'C8', substr( $bin, $sym{_audio_cpc_sfx_jump} - $org, 8 ) ) ),
        expected_frame( 1, unpack( 'C8', substr( $bin, $sym{_audio_cpc_sfx_jump} - $org, 8 ) ) ),
        expected_frame( 0, unpack( 'C8', substr( $bin, $sym{_audio_cpc_sfx_hit} - $org, 8 ) ) ) ],
    'T-aytrace-02-replace: hit replaces jump at once' );
is( scalar( @frames ), $f + 3, 'T-aytrace-02: no other frames' );

done_testing();

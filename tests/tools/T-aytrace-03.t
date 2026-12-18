#!/usr/bin/env perl
# T-aytrace-03: on the CPC, the PSG is written from main context only with
# interrupts disabled (#358)
#
# The 50 Hz ISR writes the PSG (the SOUND effects, audio_cpc_ay_sfx.c, after
# the music tick). A PSG register write is a sequence of PPI writes (select,
# inactive, value, write); an interrupt inside a main-context sequence leaves
# another register selected, and the rest of the sequence goes to the wrong
# registers (a tone sticks after the music stops). So every main-context PSG
# sequence of the CPC music backends must run with interrupts disabled:
#
#   arkos2   engine/src/audio_cpc_ay_arkos2.c: tracker_specific_init (R7-R13)
#            and ply_akg_stop in tracker_specific_stop
#   vortex2  engine/banked_code/audio/audio_zx_ay_vortex2.c (#360): ay_vt2_init
#            in tracker_specific_select_song and _rewind, ay_vt2_stop in
#            tracker_specific_stop (both end in a register send)
#
# For each, a harness built for +cpc (the firmware-free
# tests/lib/cpc/ticks_crt0.asm) enables interrupts as a running game has
# them, then calls the tracker API (init_tracker, tracker_start,
# tracker_rewind, tracker_stop) from main context; the music tick runs
# between DI and EI, as in the ISR. The z88dk-ticks trace is scanned for DI
# and EI: every OUT to the PPI (0xF4xx port A, 0xF6xx port C, 0xF7xx
# control) must come while interrupts are disabled.
#
#   -di       no PPI write with interrupts enabled
#   -covered  the main-context calls ran (stop 4 times, and init or song
#             select/rewind), and the trace has PPI writes
#   -nesting  interrupts are enabled again after each call (the engine's
#             intrinsic_di_if_needed / intrinsic_ei_if_needed nesting)
#
# Needs zcc, z88dk-ticks and external/jsp's headers; skipped without them.

use strict;
use warnings;
use FindBin;
use Cwd qw( realpath );
use File::Basename qw( dirname );
use File::Temp qw( tempdir );
use Test::More;

my $root = "$FindBin::Bin/../..";
my $crt0 = "$root/tests/lib/cpc/ticks_crt0.asm";
my $jsp = "$root/external/jsp/include";
my @missing = grep { system( "command -v $_ >/dev/null 2>&1" ) != 0 } qw( zcc z88dk-ticks );
push @missing, $jsp if not -d $jsp;
plan( skip_all => "no @missing" ) if @missing;

# z88dk 2.2/2.3 (the CI image) name the classic CRT pieces .asm, 2.4 .inc:
# as the ticks rule of Makefile-cpc-flat, tell the startup which (#411)
my $zcc = `command -v zcc`;
chomp( $zcc );
my $z88dk = ( $ENV{ZCCCFG} || dirname( realpath( $zcc ) ) . '/../lib/config/' ) . '/../..';
my $ticks_cflags = -f "$z88dk/lib/crt/classic/crt_section.asm" ? '-pragma-define:TICKS_CRT_CLASSIC_ASM=1' : '';

my %backend = (
    arkos2 => {
        features => [ qw( AUDIO_MUSIC_ARKOS2 TRACKER_ARKOS2 ) ],
        sources  => [ 'engine/src/audio_cpc_ay_arkos2.c', 'engine/src/audio_cpc_psg.c', 'games/default/game_data/music/music1.asm' ],
        calls    => [ qw( _tracker_specific_init _tracker_specific_stop ) ],
    },
    vortex2 => {
        features => [ qw( AUDIO_MUSIC_VORTEX2 TRACKER_VORTEX2 ) ],
        sources  => [ 'engine/src/audio_cpc_ay_arkos2.c', 'engine/banked_code/audio/audio_zx_ay_vortex2.c', 'SONG_SHIM' ],
        calls    => [ qw( _tracker_specific_select_song _tracker_specific_rewind _tracker_specific_stop ) ],
    },
);

for my $name ( sort keys %backend ) {
    my $b = $backend{ $name };
    my $tmp = tempdir( CLEANUP => 1 );
    open( my $fh, '>', "$tmp/features.h" ) or die $!;
    # (game_state.h, which the backend includes, needs the gfx backend: JSP)
    print $fh map { "#define BUILD_FEATURE_$_\n" } qw( PLATFORM_CPC464 PLATFORM_CPC_FLAT AUDIO_MUSIC_BACKEND_CPC_AY
        GFX_BACKEND_JSP CPC_MODE_1_MONO AUDIO_MUSIC TRACKER ), @{ $b->{features} };
    print $fh "#define CPC_SCREEN_POSITION_TOP 0\n#define CPC_SCREEN_POSITION_LEFT 0\n";
    close( $fh );
    open( $fh, '>', "$tmp/game_data.h" ) or die $!;
    print $fh "#include <stdint.h>\n";
    close( $fh );
    # the Vortex2 song, as datagen ships a .pt3: its bytes under the song label
    open( $fh, '>', "$tmp/song.asm" ) or die $!;
    print $fh "SECTION data_compiler\nPUBLIC _tracker_song_game_song\n_tracker_song_game_song:\n"
        . "BINARY \"$root/games/minimal_vortex2_cpc/game_data/music/music1.pt3\"\n";
    close( $fh );
    open( $fh, '>', "$tmp/harness.c" ) or die $!;
    print $fh <<'EOF';
#include <stdint.h>
#include <intrinsic.h>
#include "features.h"
#include "rage1/tracker.h"

uint8_t interrupt_nesting_level;
extern uint8_t tracker_song_game_song[];
void *all_songs[ 1 ] = { tracker_song_game_song };

// the music tick, as the ISR runs it: no main-context code in between
void tick( void ) {
    intrinsic_di();
    tracker_do_periodic_tasks();
    intrinsic_ei();
}
void ticks( uint8_t n ) {
    while ( n-- ) tick();
}
void main( void ) {
    intrinsic_ei();		// a running game: interrupts enabled
    init_tracker();		// tracker_specific_init + select song (stop)
    tracker_start();
    ticks( 20 );
    tracker_rewind();		// stop + rewind
    ticks( 20 );
    tracker_stop();
    ticks( 5 );
    tracker_start();
    ticks( 5 );
    tracker_stop();
}
EOF
    close( $fh );

    my $src = join( ' ', map { $_ eq 'SONG_SHIM' ? "'$tmp/song.asm'" : "'$root/$_'" } @{ $b->{sources} } );
    my $out = `cd '$root' && zcc +cpc -compiler=sdcc -crt0='$crt0' $ticks_cflags -I'$tmp' -I'$root/engine/include' -I'$root/external/jsp/include' -DJSP_TARGET_CPC -DCPC_MODE1_MONO -DJSP_CELL_MODEL_PIXEL '$tmp/harness.c' $src -o '$tmp/h.bin' -m 2>&1`;
    is( $? >> 8, 0, "T-aytrace-03 ($name): the harness builds" ) or BAIL_OUT( $out );

    my %sym;
    open( $fh, '<', "$tmp/h.map" ) or die "$tmp/h.map: $!";
    while ( <$fh> ) {
        $sym{ $1 } = hex( $2 ) if /^(\w+)\s+=\s+\$([0-9A-F]{4})\s*;\s*addr\b/;
    }
    close( $fh );
    for my $s ( 'ticks_exit', @{ $b->{calls} } ) {
        defined( $sym{ $s } ) or BAIL_OUT( "$name: no $s in the map" );
    }
    my %entry = map { $sym{ $_ } => $_ } @{ $b->{calls} };

    # scan the trace: interrupt state from DI/EI, every OUT to the PPI
    my ( $ie, $bc, $pc, $out_ie, $out_di ) = ( 0, 0, 0, 0, 0 );
    my ( %calls, @bad );
    open( my $tr, '-|', sprintf( "z88dk-ticks -trace -l 0x1200 -end %04X '%s/h.bin'", $sym{ticks_exit}, $tmp ) ) or die $!;
    while ( my $l = <$tr> ) {
        if ( $l =~ /^pc=([0-9A-F]{4}),.*\bbc=([0-9A-F]{4})/ ) {
            ( $pc, $bc ) = ( hex( $1 ), hex( $2 ) );
            $calls{ $entry{ $pc } }++ if exists( $entry{ $pc } );
            next;
        }
        next if $l !~ /^\s+(di|ei|out)\b\s*(\S*)/;
        my ( $op, $args ) = ( $1, $2 );
        if    ( $op eq 'di' ) { $ie = 0; }
        elsif ( $op eq 'ei' ) { $ie = 1; }
        elsif ( $args =~ /^\(c\)/ and ( $bc >> 8 ) =~ /^(244|246|247)$/ ) {
            if ( $ie ) { $out_ie++; push @bad, sprintf( '%04X', $pc ) if @bad < 10; } else { $out_di++; }
        }
    }
    close( $tr );

    is( $out_ie, 0, "T-aytrace-03-di ($name): no PPI write with interrupts enabled" ) or diag( "at pc @bad" );
    my $c = join( ', ', map { "$_ x" . ( $calls{ $_ } // 0 ) } @{ $b->{calls} } );
    ok( ( $calls{_tracker_specific_stop} // 0 ) >= 4 && !grep( { !$calls{ $_ } } @{ $b->{calls} } ),
        "T-aytrace-03-covered ($name): $c" );
    ok( $out_di > 1000, "T-aytrace-03-covered ($name): $out_di PPI writes with interrupts disabled" );
    ok( $ie == 1, "T-aytrace-03-nesting ($name): interrupts enabled at the end" );
}

done_testing();

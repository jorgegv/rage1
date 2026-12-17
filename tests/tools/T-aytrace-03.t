#!/usr/bin/env perl
# T-aytrace-03: on the CPC, the PSG is written from main context only with
# interrupts disabled (#358)
#
# The 50 Hz ISR writes the PSG (the SOUND effects, audio_cpc_ay_sfx.c, after
# the Arkos2 music tick). A PSG register write is a sequence of PPI writes
# (select, inactive, value, write); an interrupt inside a main-context
# sequence leaves another register selected, and the rest of the sequence
# goes to the wrong registers (a tone sticks after the music stops). So
# every main-context PSG sequence of the CPC music backend
# (engine/src/audio_cpc_ay_arkos2.c: tracker_specific_init, and
# ply_akg_stop in tracker_specific_stop, reached from init_tracker,
# tracker_stop, tracker_select_song and tracker_rewind) must run with
# interrupts disabled.
#
# A harness built for +cpc (JSP's firmware-free tests/cpc/ticks_crt0.asm)
# enables interrupts as a running game has them, then calls the tracker API
# from main context; the music tick runs between DI and EI, as in the ISR.
# The z88dk-ticks trace is scanned for DI and EI: every OUT to the PPI
# (0xF4xx port A, 0xF6xx port C, 0xF7xx control) must come while interrupts
# are disabled.
#
#   -di       no PPI write with interrupts enabled
#   -covered  the trace has the main-context writes: init (R7-R13) and stop
#             (all the registers), several times
#   -nesting  interrupts are enabled again after each call (the engine's
#             intrinsic_di_if_needed / intrinsic_ei_if_needed nesting)
#
# Needs zcc, z88dk-ticks and external/jsp's ticks_crt0.asm; skipped without
# them.

use strict;
use warnings;
use FindBin;
use File::Temp qw( tempdir );
use Test::More;

my $root = "$FindBin::Bin/../..";
my $crt0 = "$root/external/jsp/tests/cpc/ticks_crt0.asm";
my @missing = grep { system( "command -v $_ >/dev/null 2>&1" ) != 0 } qw( zcc z88dk-ticks );
push @missing, $crt0 if not -f $crt0;
plan( skip_all => "no @missing" ) if @missing;

my $tmp = tempdir( CLEANUP => 1 );
open( my $fh, '>', "$tmp/features.h" ) or die $!;
# (game_state.h, which the backend includes, needs the gfx backend: JSP)
print $fh "#define BUILD_FEATURE_PLATFORM_CPC464\n#define BUILD_FEATURE_PLATFORM_CPC_FLAT\n#define BUILD_FEATURE_AUDIO_MUSIC_BACKEND_CPC_AY\n"
    . "#define BUILD_FEATURE_GFX_BACKEND_JSP\n#define BUILD_FEATURE_CPC_MODE_1_MONO\n#define CPC_SCREEN_POSITION_TOP 0\n#define CPC_SCREEN_POSITION_LEFT 0\n"
    . "#define BUILD_FEATURE_AUDIO_MUSIC\n#define BUILD_FEATURE_TRACKER\n#define BUILD_FEATURE_TRACKER_ARKOS2\n";
close( $fh );
open( $fh, '>', "$tmp/game_data.h" ) or die $!;
print $fh "#include <stdint.h>\n";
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
    tracker_rewind();		// stop + init
    ticks( 20 );
    tracker_stop();
    ticks( 5 );
    tracker_start();
    ticks( 5 );
    tracker_stop();
}
EOF
close( $fh );

my $out = `cd '$root' && zcc +cpc -compiler=sdcc -crt0='$crt0' -I'$tmp' -I'$root/engine/include' -I'$root/external/jsp/include' -DJSP_TARGET_CPC -DCPC_MODE1_MONO -DJSP_CELL_MODEL_PIXEL '$tmp/harness.c' '$root/engine/src/audio_cpc_ay_arkos2.c' '$root/engine/src/audio_cpc_psg.c' '$root/games/default/game_data/music/music1.asm' -o '$tmp/h.bin' -m 2>&1`;
is( $? >> 8, 0, 'T-aytrace-03: the harness builds' ) or BAIL_OUT( $out );

my %sym;
open( $fh, '<', "$tmp/h.map" ) or die "$tmp/h.map: $!";
while ( <$fh> ) {
    $sym{ $1 } = hex( $2 ) if /^(\w+)\s+=\s+\$([0-9A-F]{4})\s*;\s*addr\b/;
}
close( $fh );
for my $s ( qw( ticks_exit _tick _tracker_specific_init _tracker_specific_stop ) ) {
    defined( $sym{ $s } ) or BAIL_OUT( "no $s in the map" );
}

# scan the trace: interrupt state from DI/EI, every OUT to the PPI
my ( $ie, $bc, $pc ) = ( 0, 0, 0 );
my ( $out_ie, $out_di, $ei_count, $stops, $inits ) = ( 0, 0, 0, 0, 0 );
my @bad;
open( my $tr, '-|', sprintf( "z88dk-ticks -trace -l 0x1200 -end %04X '%s/h.bin'", $sym{ticks_exit}, $tmp ) ) or die $!;
while ( my $l = <$tr> ) {
    if ( $l =~ /^pc=([0-9A-F]{4}),.*\bbc=([0-9A-F]{4})/ ) {
        ( $pc, $bc ) = ( hex( $1 ), hex( $2 ) );
        $stops++ if $pc == $sym{_tracker_specific_stop};
        $inits++ if $pc == $sym{_tracker_specific_init};
        next;
    }
    next if $l !~ /^\s+(di|ei|out)\b\s*(\S*)/;
    my ( $op, $args ) = ( $1, $2 );
    if    ( $op eq 'di' ) { $ie = 0; }
    elsif ( $op eq 'ei' ) { $ie = 1; $ei_count++; }
    elsif ( $args =~ /^\(c\)/ and ( $bc >> 8 ) =~ /^(244|246|247)$/ ) {
        if ( $ie ) { $out_ie++; push @bad, sprintf( '%04X', $pc ) if @bad < 10; } else { $out_di++; }
    }
}
close( $tr );

is( $out_ie, 0, 'T-aytrace-03-di: no PPI write with interrupts enabled' ) or diag( "at pc @bad" );
ok( $inits >= 1 && $stops >= 4, "T-aytrace-03-covered: tracker_specific_init x$inits, tracker_specific_stop x$stops" );
ok( $out_di > 1000, "T-aytrace-03-covered: $out_di PPI writes with interrupts disabled" );
ok( $ie == 1, 'T-aytrace-03-nesting: interrupts enabled at the end' );

done_testing();

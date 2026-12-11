#!/usr/bin/env perl
# T-arkos-01: lib/RAGE/Arkos2.pm (doc/testing/TEST-PLAN.md §5.2).
#
#  - arkos2_count_sound_effects on the converted songs of games/default:
#    soundfx.asm lists 5 effects ("dw SoundEffects_Sound1" ... 5), the two
#    songs none; and on a synthetic file.
#  - .aks conversion with the Arkos Tracker tools at tools.arkos.dir of
#    etc/rage1-config.yml: the converted songs of games/default were made
#    from the .aks files next to them, so converting those must give the same
#    files.  Each conversion is SKIPped when its Arkos tool is absent.
#
# The conversion functions write into the output directory they are given
# (datagen passes build/generated/, #277, #280): the converted file is there,
# no temporary file is left there, and nothing is written to
# /tmp/song-<pid>.asm, the temporary name they used before (checked before
# and after; the other fixed /tmp names, /tmp/song_<symbol>.asm and
# /tmp/fxtable_<symbol>.asm, are shared with other processes and are not
# checked: the returned paths show the outputs are no longer there).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use File::Compare qw( compare );
use Time::HiRes qw( stat );
use Test::More;

my $root = "$FindBin::Bin/../..";
{
    local $FindBin::Bin = "$root/tools";
    require RAGE::Arkos2;
}
my $music = "$root/games/default/game_data/music";
my $tmp   = tempdir( CLEANUP => 1 );
my $out   = "$tmp/out";
mkdir( $out ) or die "$out: $!";

# the temporary file the conversions wrote in /tmp before #277/#280 (this
# process's own name)
my $tmp_own        = "/tmp/song-$$.asm";
my $tmp_own_before = -e $tmp_own ? ( stat( $tmp_own ) )[9] : undef;

is( arkos2_count_sound_effects( "$music/soundfx.asm" ), 5, 'games/default soundfx.asm: 5 sound effects' );
is( arkos2_count_sound_effects( "$music/music1.asm" ), 0, 'games/default music1.asm: no sound effects' );
is( arkos2_count_sound_effects( "$music/music2.asm" ), 0, 'games/default music2.asm: no sound effects' );

open( my $fh, '>', "$tmp/fx.asm" ) or die "$tmp/fx.asm: $!";
print $fh <<'EOF';
SoundEffects:
	dw SoundEffects_Sound1	; Sound effect 1.
    dw  SoundEffects_Sound2 ; spaces instead of tabs
	dw SoundEffects_Sound10	; Sound effect 10.
; dw SoundEffects_Sound3	; a comment, not an entry
SoundEffects_Sound1:
	db 0	; Speed
SoundEffects_Sound1_Loop:	db 189
	dw SoundEffects_Sound1_Loop	; Loop to the start.
EOF
close( $fh );
is( arkos2_count_sound_effects( "$tmp/fx.asm" ), 3, 'synthetic: the 3 table entries, not labels, comments or loop pointers' );

ok( !eval { arkos2_count_sound_effects( "$tmp/missing.asm" ); 1 }, 'missing file: dies' );
like( $@, qr/Could not open .*missing\.asm/, 'missing file: message names it' );

my $arkos = rage1_get_config()->{'tools'}{'arkos'}{'dir'} . '/tools';

SKIP: {
    skip( "Arkos Tracker SongToAkg not found in $arkos", 6 ) unless -x "$arkos/SongToAkg";
    foreach my $song ( [ 'music1', 'tracker_song_game_song' ], [ 'music2', 'tracker_song_menu_song' ] ) {
        my ( $name, $symbol ) = @$song;
        my $asm = eval { arkos2_convert_song_to_asm( "$music/$name.aks", $symbol, $out ) };
        is( $asm, "$out/song_$symbol.asm", "$name.aks: converted to <out>/song_$symbol.asm" ) or diag( $@ );
        is( ( defined( $asm ) ? compare( $asm, "$music/$name.asm" ) : -1 ), 0, "$name.aks: conversion equals games/default $name.asm" );
        ok( !-e "$out/song-$$.asm", "$name.aks: temporary file removed" );
    }
}

SKIP: {
    skip( "Arkos Tracker SongToSoundEffects not found in $arkos", 4 ) unless -x "$arkos/SongToSoundEffects";
    my $asm = eval { arkos2_convert_effects_to_asm( "$music/soundfx.aks", 'all_sound_effects', $out ) };
    is( $asm, "$out/fxtable_all_sound_effects.asm", 'soundfx.aks: converted to <out>/fxtable_all_sound_effects.asm' ) or diag( $@ );
    is( ( defined( $asm ) ? compare( $asm, "$music/soundfx.asm" ) : -1 ), 0, 'soundfx.aks: conversion equals games/default soundfx.asm' );
    is( ( defined( $asm ) ? arkos2_count_sound_effects( $asm ) : -1 ), 5, 'soundfx.aks: 5 sound effects' );
    ok( !-e "$out/song-$$.asm", 'soundfx.aks: temporary file removed' );
}

# a failing conversion dies: a song file that does not exist
SKIP: {
    skip( "Arkos Tracker SongToAkg not found in $arkos", 3 ) unless -x "$arkos/SongToAkg";
    ok( !eval { arkos2_convert_song_to_asm( "$tmp/missing.aks", 'x', $out ); 1 }, 'missing .aks: dies' );
    like( $@, qr/Error running command: .*SongToAkg/, 'missing .aks: message names the command' );
    ok( !-e "$out/song-$$.asm", 'missing .aks: no temporary file left' );
}

# nothing written to /tmp/song-<pid>.asm (#277, #280); removed if the test made it
my $tmp_own_now = -e $tmp_own ? ( stat( $tmp_own ) )[9] : undef;
ok( !defined( $tmp_own_now ) || ( defined( $tmp_own_before ) && $tmp_own_now == $tmp_own_before ), "nothing written to $tmp_own" );
unlink( $tmp_own ) if defined( $tmp_own_now ) && !defined( $tmp_own_before );

done_testing();

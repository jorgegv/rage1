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
# The conversion functions write fixed names under /tmp (the module's
# behaviour); the test removes them afterwards.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/../../lib";
use File::Temp qw( tempdir );
use File::Compare qw( compare );
use Test::More;

my $root = "$FindBin::Bin/../..";
{
    local $FindBin::Bin = "$root/tools";
    require RAGE::Arkos2;
}
my $music = "$root/games/default/game_data/music";
my $tmp   = tempdir( CLEANUP => 1 );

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
    skip( "Arkos Tracker SongToAkg not found in $arkos", 4 ) unless -x "$arkos/SongToAkg";
    foreach my $song ( [ 'music1', 'tracker_song_game_song' ], [ 'music2', 'tracker_song_menu_song' ] ) {
        my ( $name, $symbol ) = @$song;
        my $asm = eval { arkos2_convert_song_to_asm( "$music/$name.aks", $symbol ) };
        unlink( "/tmp/song-$$.asm" );
        is( $asm, "/tmp/song_$symbol.asm", "$name.aks: converted to /tmp/song_$symbol.asm" ) or diag( $@ );
        is( ( defined( $asm ) ? compare( $asm, "$music/$name.asm" ) : -1 ), 0, "$name.aks: conversion equals games/default $name.asm" );
        unlink( $asm ) if defined( $asm );
    }
}

SKIP: {
    skip( "Arkos Tracker SongToSoundEffects not found in $arkos", 3 ) unless -x "$arkos/SongToSoundEffects";
    my $asm = eval { arkos2_convert_effects_to_asm( "$music/soundfx.aks", 'all_sound_effects' ) };
    unlink( "/tmp/song-$$.asm" );
    is( $asm, '/tmp/fxtable_all_sound_effects.asm', 'soundfx.aks: converted to /tmp/fxtable_all_sound_effects.asm' ) or diag( $@ );
    is( ( defined( $asm ) ? compare( $asm, "$music/soundfx.asm" ) : -1 ), 0, 'soundfx.aks: conversion equals games/default soundfx.asm' );
    is( ( defined( $asm ) ? arkos2_count_sound_effects( $asm ) : -1 ), 5, 'soundfx.aks: 5 sound effects' );
    unlink( $asm ) if defined( $asm );
}

# a failing conversion dies: a song file that does not exist
SKIP: {
    skip( "Arkos Tracker SongToAkg not found in $arkos", 2 ) unless -x "$arkos/SongToAkg";
    ok( !eval { arkos2_convert_song_to_asm( "$tmp/missing.aks", 'x' ); 1 }, 'missing .aks: dies' );
    like( $@, qr/Error running command: .*SongToAkg/, 'missing .aks: message names the command' );
    unlink( "/tmp/song-$$.asm", '/tmp/song_x.asm' );
}

done_testing();

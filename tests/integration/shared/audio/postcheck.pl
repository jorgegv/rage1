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

# POSTCHECK of I-default-audio and I-vortex2-audio (TEST-PLAN.md 3.8, 7):
#
#   postcheck.pl <run dir>      (the test ID is the run directory's name)
#
# Compares the AY writes of the menu song section (run.log AUD lines,
# audio.csv; audio.jds) with the reference of the same song in the sound
# program's references (tests/units/sound/ref/, made by its reference
# generators: the player and the song alone, without RAGE1, TEST-PLAN.md
# 6.14), tick by tick with tests/lib/audiocmp.pl, and prints the CASE line.
#
# - I-default-audio: games/default plays game_song (music1.asm, Arkos2) at
#   its menu, from the player's initialization: section 1 of arkos2.ref
#   (game_song from its start), ticks 1..SONG_TICKS (2497, the first pass
#   and one repetition, tests/units/sound/game_src/sound_ref.h).
# - I-vortex2-audio: games/vortex2 plays menu_song (music2.pt3, Vortex2) at
#   its menu: section 3 of vortex2.ref (menu_song from its start),
#   ticks 1..SECT_TICKS (100, the length of that section).
#
# The reference applies only if the game's song file is the one the
# generator played: a different file is a FAIL. The references are the sound
# program's, remade with "make test-update-refs ONLY=U-sound-04,U-sound-05";
# this script never writes one.

use strict;
use warnings;

use File::Basename;
use File::Compare;
use FindBin;

my $dir = shift // die "usage: postcheck.pl <run dir>\n";
my $id = basename( $dir );
my $root = "$FindBin::Bin/../../../..";
require "$root/tests/lib/audiocmp.pl";

my %conf = (
    'I-default-audio' => {
        ref   => 'tests/units/sound/ref/arkos2.ref', tag => 1, ticks => 2497,
        song  => 'games/default/game_data/music/music1.asm',
        gen   => 'tests/units/sound/variants/arkos2/game_data/music/music1.asm',
    },
    'I-vortex2-audio' => {
        ref   => 'tests/units/sound/ref/vortex2.ref', tag => 3, ticks => 100,
        song  => 'games/vortex2/game_data/music/music2.pt3',
        gen   => 'tests/units/sound/variants/vortex2/game_data/music/music2.pt3',
    },
);
my $c = $conf{ $id } // die "postcheck.pl: unknown test $id\n";

sub verdict {
    my $why = shift;
    print defined( $why ) ? "CASE $id FAIL $why\n" : "CASE $id PASS\n";
    exit 0;
}

compare( "$root/$c->{song}", "$root/$c->{gen}" ) == 0
    or verdict( "$c->{song} is not $c->{gen}: the reference does not apply" );
-s "$dir/run.log" && -s "$dir/audio.csv" or verdict( "no run.log or audio.csv in $dir" );

my ( $log, $csv, $ref );
eval {
    $log = AudioCmp::read_log( "$dir/run.log" );
    $csv = AudioCmp::read_csv( "$dir/audio.csv" );
    $ref = AudioCmp::read_ref( "$root/$c->{ref}" );
    1;
} or verdict( "unreadable input: $@" =~ s/\n/ /gr );

my @s = grep { $_->{ tag } eq 'menu' } @{ $log->{ sections } };
@s == 1 or verdict( scalar( @s ) . " sections 'menu', want 1" );
my $r = $ref->{ ay }{ $c->{ tag } } // verdict( "no section $c->{tag} in $c->{ref}" );
my $d = AudioCmp::cmp_ticks( $r, AudioCmp::ay_section( $csv, $log, $s[ 0 ] ), 1, $c->{ ticks } );
verdict( defined( $d ) ? "$d (reference $c->{ref} section $c->{tag})" : undef );

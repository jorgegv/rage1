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

use strict;
use warnings;
use utf8;

require RAGE::Config;

# arkos2_tool: returns the path of one of the command line tools of Arkos
# Tracker 2, which is where the configuration says (tools.arkos.dir)
sub arkos2_tool {
    my $tool = shift;
    my $dir = rage1_get_config()->{'tools'}{'arkos'}{'dir'} // '';
    return "$dir/tools/$tool" if $dir ne '' and -x "$dir/tools/$tool";
    die "** Error: a game with .aks files needs Arkos Tracker 2, but " .
        ( $dir eq '' ? "tools.arkos.dir has no value" : "there is no program '$dir/tools/$tool' (tools.arkos.dir is '$dir')" ) .
        ": write the directory where you have it in 'tools: arkos: dir:', in the game's rage1-config.yml or in RAGE1's etc/rage1-config.yml\n";
}

# arkos2_convert_song_to_asm: receives a file name (an song in AKS format),
# a C symbol name which will be the name of the song during the game, and
# an output directory (in the build tree).  Returns a file name under the
# output directory which is the AKS song exported in ASM format.
sub arkos2_convert_song_to_asm {
    my ( $song_file, $song_symbol, $out_dir ) = @_;

    my $tmp_file = "$out_dir/song-$$.asm";

    my $command = sprintf( '"%s" "%s" "%s" "%s" "%s" >/dev/null 2>&1',
        arkos2_tool( 'SongToAkg' ),
        '-sppostlbl',
        ':',
        $song_file,
        $tmp_file,
    );
    if ( system( $command ) != 0 ) {
        unlink( $tmp_file );
        die "Error running command: $command\n";
    }
    open TMPIN, $tmp_file or
        die "Could not open file $tmp_file for reading\n";

    my $asm_file = sprintf( "%s/song_%s.asm", $out_dir, $song_symbol );
    open ASMOUT, ">$asm_file" or
        die "Could not open file $asm_file for writing\n";

    print ASMOUT "section data_compiler\n";
    printf ASMOUT "public _%s\n", $song_symbol;
    printf ASMOUT "_%s:\n", $song_symbol;

    while (<TMPIN>) {
        chomp;
        s/\r//g;
        print ASMOUT $_,"\n";
    };

    close TMPIN;
    close ASMOUT;
    unlink( $tmp_file );

    return $asm_file;
}

# arkos2_convert_effects_to_asm: receives a file name (an song with effects
# in AKS format), a C symbol name which will be the name of the effects
# table during the game, and an output directory (in the build tree).
# Returns a file name under the output directory which is the AKS effects
# table exported in ASM format.

sub arkos2_convert_effects_to_asm {
    my ( $song_file, $song_symbol, $out_dir ) = @_;

    my $tmp_file = "$out_dir/song-$$.asm";

    my $command = sprintf( '"%s" "%s" "%s" "%s" "%s" >/dev/null 2>&1',
        arkos2_tool( 'SongToSoundEffects' ),
        '-sppostlbl',
        ':',
        $song_file,
        $tmp_file,
    );
    if ( system( $command ) != 0 ) {
        unlink( $tmp_file );
        die "Error running command: $command\n";
    }
    open TMPIN, $tmp_file or
        die "Could not open file $tmp_file for reading\n";

    my $asm_file = sprintf( "%s/fxtable_%s.asm", $out_dir, $song_symbol );
    open ASMOUT, ">$asm_file" or
        die "Could not open file $asm_file for writing\n";

    print ASMOUT "section data_compiler\n";
    printf ASMOUT "public _%s\n", $song_symbol;
    printf ASMOUT "_%s:\n", $song_symbol;

    while (<TMPIN>) {
        chomp;
        s/\r//g;
        print ASMOUT $_,"\n";
    };

    close TMPIN;
    close ASMOUT;
    unlink( $tmp_file );

    return $asm_file;
}

sub arkos2_count_sound_effects {
    my $asm_file = shift;
    open ASM, $asm_file or
        die "Could not open $asm_file for reading...\n";

    my $count = 0;
    while ( my $line = <ASM> ) {
        chomp( $line );
        if ( $line =~ /^\s+dw\s+SoundEffects_Sound\d+\s+/ ) {
            $count++;
        }
    }
    close ASM;
    return $count;
}

1;

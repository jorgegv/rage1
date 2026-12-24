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

# merge-config.pl: merges a game's rage1-config.yml, which has only the keys
# it changes, over the engine's etc/rage1-config.yml ('make config', see
# doc/USAGE-OVERVIEW.md)
#
# Usage: merge-config.pl <engine.yml> <game.yml> <output.yml>
#
# Sections merge key by key; values and lists replace the engine's.  A key
# that the engine's file does not have, or of another kind there (section,
# list, value), is an error, and no output is written.  banked_functions
# describes the engine's own code: a game cannot change it.

use strict;
use warnings;
use utf8;

use YAML qw( LoadFile DumpFile );

@ARGV == 3 or die "usage: $0 <engine.yml> <game.yml> <output.yml>\n";
my ( $engine_file, $game_file, $output_file ) = @ARGV;

my @errors;

sub kind {
    my $v = shift;
    return ref( $v ) eq 'HASH' ? 'a section' : ref( $v ) eq 'ARRAY' ? 'a list' : 'a value';
}

# merges %$game into %$engine in place: interrupts.zx128 and its alias
# interrupts_128 are the same hash, so a change to one is a change to both
sub merge {
    my ( $engine, $game, $path ) = @_;
    foreach my $k ( sort keys %$game ) {
        my ( $e, $g ) = ( $engine->{ $k }, $game->{ $k } );
        if ( not exists( $engine->{ $k } ) ) {
            push @errors, "unknown key '$path$k'";
        } elsif ( "$path$k" eq 'banked_functions' ) {
            push @errors, "'$k' cannot be changed by a game (is this file a full copy of the engine's? leave only the keys to change)";
        } elsif ( defined( $e ) and not defined( $g ) ) {
            push @errors, "'$path$k' has no value";
        } elsif ( defined( $e ) and kind( $e ) ne kind( $g ) ) {
            push @errors, "'$path$k' must be " . kind( $e ) . ", not " . kind( $g );
        } elsif ( ref( $e ) eq 'HASH' ) {
            merge( $e, $g, "$path$k." );
        } else {
            $engine->{ $k } = $g;
        }
    }
}

my $config = LoadFile( $engine_file );
my $game = LoadFile( $game_file );
if ( ref( $game ) eq 'HASH' ) {
    merge( $config, $game, '' );
} else {
    push @errors, "no 'key: value' lines";
}
die map { "** Error: $game_file: $_\n" } @errors if @errors;

DumpFile( $output_file, $config );
print "Engine configuration changed by $game_file\n";

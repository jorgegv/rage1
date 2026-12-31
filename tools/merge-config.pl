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
# doc/design/USAGE-OVERVIEW.md)
#
# Usage: merge-config.pl <engine.yml> <game.yml> <output.yml>
#
# Sections merge key by key; values and lists replace the engine's.  A key
# that the engine's file does not have, or of another kind there (section,
# list, number), is an error, and no output is written.  banked_functions
# describes the engine's own code: a game cannot change it.  The keys of 0.7.1
# and 0.7.2 that are now SHARED_BTILE_CELLS in the GAME_CONFIG are errors that
# say what to write there (moved_keys below).  The merged ZX
# 128K interrupt map must be consistent (check_interrupts below).

use strict;
use warnings;
use utf8;

use YAML qw( LoadFile DumpFile );

@ARGV == 3 or die "usage: $0 <engine.yml> <game.yml> <output.yml>\n";
my ( $engine_file, $game_file, $output_file ) = @ARGV;

my @errors;

# numbers as every reader of the file takes them: 0x.. or decimal
my $number = qr/^(?:0x[0-9a-fA-F]+|0|[1-9][0-9]*)\z/;

sub kind {
    my $v = shift;
    return ref( $v ) eq 'HASH' ? 'a section' : ref( $v ) eq 'ARRAY' ? 'a list' : 'a value';
}

# true if the engine has a number (or a list of them) there and the game not
sub not_number {
    my ( $e, $g ) = @_;
    return 0 if ref( $e ) eq 'HASH' or not defined( $e );
    my @e = ref( $e ) ? @$e : $e;
    return 0 if grep { ref( $_ ) or $_ !~ $number } @e;
    return grep { not defined( $_ ) or ref( $_ ) or $_ !~ $number } ( ref( $g ) ? @$g : $g );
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
        } elsif ( not_number( $e, $g ) ) {
            push @errors, "'$path$k' must be " . ( ref( $e ) ? 'a list of numbers' : "a number, 0x.. or decimal, not '$g'" );
        } elsif ( ref( $e ) eq 'HASH' ) {
            merge( $e, $g, "$path$k." );
        } else {
            $engine->{ $k } = $g;
        }
    }
}

# takes out of the game's keys those of the block of BTile cells shared by the
# datasets
sub moved_keys {
    my $game = shift;
    foreach my $c ( [ 'cpc-banked', 'cpc6128' ], [ 'zx128', 'zx128' ] ) {
        my ( $section, $platform ) = @$c;
        my $keys = ref( $game->{'memory_map'} ) eq 'HASH' ? $game->{'memory_map'}{ $section } : undef;
        next if ref( $keys ) ne 'HASH';
        foreach my $k ( grep { exists( $keys->{ $_ } ) } qw( shared_btile_cells_base shared_btile_cells_size ) ) {
            my $value = delete( $keys->{ $k } ) // '';
            push @errors, "'memory_map.$section.$k' is not in this file any more: take it out"
                . ( $k =~ /base/ ? ', the build works out the address' :
                    $value =~ /^0(?:x0+)?\z/ ? ', there is no block without SHARED_BTILE_CELLS in the GAME_CONFIG' :
                    ", and write in the GAME_CONFIG for $platform: SHARED_BTILE_CELLS ENABLED=1 SIZE=$value" )
                . ' (doc/design/SHARED-BTILE-CELLS.md)';
        }
        delete( $game->{'memory_map'}{ $section } ) if not %$keys;
    }
}

# interrupts.zx128 of the merged configuration, the rules of B-09
# (tests/lib/buildcheck.pl).  init_interrupts() (engine/src/interrupts.c)
# fills 257 bytes at iv_table_addr with isr_vector_byte, loads I with the high
# byte of that address, and writes a 3-byte jump at isr_vector_byte * 0x101.
# The build starts the stack at isr_vector_address, which must be that same
# address, and the program at base_code_address, just above the jump.
sub check_interrupts {
    my $int = shift;
    my $stack_size = 128;       # CRT_STACK_SIZE, zpragma-zx128.inc
    my ( $table, $byte, $isr, $base ) = map { $int->{ $_ } =~ /^0x/ ? hex( $int->{ $_ } ) : $int->{ $_ } }
        qw( iv_table_addr isr_vector_byte isr_vector_address base_code_address );
    my $error = sub { push @errors, sprintf( "'interrupts.zx128.$_[0]' " . $_[1], @_[ 2 .. $#_ ] ) };

    if ( $table % 256 ) {
        $error->( 'iv_table_addr', 'is 0x%04X, must be a multiple of 256: 0x%04X or 0x%04X', $table, $table - $table % 256, $table - $table % 256 + 256 );
        return;
    }
    if ( $byte > 0xFF ) {
        $error->( 'isr_vector_byte', 'is 0x%X, must be a byte', $byte );
        return;
    }
    my $stack_end = $table + 257;
    if ( $byte * 0x101 < $stack_end + $stack_size ) {
        my $min = int( ( $stack_end + $stack_size + 0x100 ) / 0x101 );
        $error->( 'isr_vector_byte', 'is 0x%02X, must be 0x%02X or higher with iv_table_addr 0x%04X: the stack needs %d bytes between the end of the table (0x%04X) and isr_vector_address'
            . ' (for 0x%02X: isr_vector_address 0x%04X, base_code_address 0x%04X)',
            $byte, $min, $table, $stack_size, $stack_end, $min, $min * 0x101, $min * 0x101 + 3 );
        return;
    }
    $error->( 'isr_vector_address', 'is 0x%04X, must be 0x%04X (isr_vector_byte twice)', $isr, $byte * 0x101 )
        if $isr != $byte * 0x101;
    $error->( 'base_code_address', 'is 0x%04X, must be 0x%04X (isr_vector_byte twice, plus 3)', $base, $byte * 0x101 + 3 )
        if $base != $byte * 0x101 + 3;
}

my $config = LoadFile( $engine_file );
my $game = LoadFile( $game_file );
if ( ref( $game ) eq 'HASH' ) {
    moved_keys( $game );
    merge( $config, $game, '' );
    check_interrupts( $config->{'interrupts'}{'zx128'} ) if not @errors;
} else {
    push @errors, "no 'key: value' lines";
}
die map { "** Error: $game_file: $_\n" } @errors if @errors;

DumpFile( $output_file, $config );
print "Engine configuration changed by $game_file\n";

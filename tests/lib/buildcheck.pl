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

# buildcheck.pl - tier B build invariant checks (doc/testing/TEST-PLAN.md, §4)
#
# Reads the outputs of a finished build and prints one line per check:
#   CASE B-nn[@tag] PASS
#   CASE B-nn[@tag] FAIL <details>
# Exit status: 0 all checks passed, 1 some check failed, 2 usage error.
#
# Checks: B-04 .. B-13, B-17 (128K only: B-04, B-05, B-08, B-09, B-12,
# B-13), B-22 (-u, 128K only), B-02 and B-16a/b (-l; B-16a 128K only),
# B-20 (-m, the output of `make mem`), B-24.  A cpc-flat build (CPC 464,
# BUILD_FEATURE_PLATFORM_CPC_FLAT) gets B-02 (-l), B-20 (-m), B-23 (its
# link map against its memory map, F3 since #382) and B-24 only; so does a
# cpc-banked build (CPC 6128, BUILD_FEATURE_PLATFORM_CPC_BANKED, map S, #426).
# B-24 runs tests/lib/ixcheck.pl on the build's C listings (*.c.lis).
# Addresses and limits come from the map files, the generated files, the TAP
# and etc/rage1-config.yml.  The only constants are the hardware ones: the 16K
# bank size, the 0xC000 paging window and the 257-byte IM2 vector table.
# B-12 runs z88dk-dzx0 (from PATH).
#
# The build directory (-d) is laid out like the repository after a build:
#   main.map, game-zx<48|128>.tap, build/generated/...,
#   engine/banked_code/banked_code.{bin,map}, engine/src/memory.c.lis

use strict;
use warnings;
use FindBin;
use File::Find;
use File::Glob qw( :bsd_glob );    # glob() does not split paths on spaces
use File::Temp;
use Getopt::Std;
use YAML;

my $bank_size     = 16384;     # 16K memory bank (hardware)
my $bank_window   = 0xC000;    # paging window for banks 0-7 (hardware)
my $iv_table_size = 257;       # IM2 vector table: 256 + 1 bytes (hardware)

sub usage {
    print STDERR <<EOF;
usage: $0 [-d build_dir] [-c rage1-config.yml] [-e engine_dir] [-u] [-t tag]
          [-l build.log] [-a warnings.allow] [-m mem.log] [-i listings_dir]
  -d  build output directory (default: .)
  -c  RAGE1 config (default: <repo>/etc/rage1-config.yml)
  -e  engine source directory (default: <repo>/engine)
  -u  tier U build: also run B-22 (test code below 0xC000, 128K)
      (B-04 .. B-13 and B-17 always run, those that apply to the target)
  -t  append \@<tag> to every case ID (e.g. the game name)
  -l  also run B-02 and B-16a/b on this build log
  -a  B-02 allowlist (default: <repo>/tests/build/warnings.allow)
  -m  also run B-20 on this output (stdout) of `make mem`
  -i  B-24: the tree whose engine/, build/ and external/ hold the build's
      *.c.lis listings (default: the build directory)
EOF
    exit 2;
}

my %opt;
getopts( 'd:c:e:ut:l:a:m:i:', \%opt ) or usage();
usage() if @ARGV;

my $repo      = "$FindBin::Bin/../..";
my $dir       = $opt{'d'} // '.';
my $config    = $opt{'c'} // "$repo/etc/rage1-config.yml";
my $engine    = $opt{'e'} // "$repo/engine";
my $allowlist = $opt{'a'} // "$repo/tests/build/warnings.allow";
my $gen       = "$dir/build/generated";

my $failed = 0;

# print the result line of a check
sub report {
    my ( $id, @fails ) = @_;
    $id .= "\@$opt{'t'}" if defined $opt{'t'};
    if ( @fails ) {
        print "CASE $id FAIL " . join( '; ', @fails ) . "\n";
        $failed++;
    } else {
        print "CASE $id PASS\n";
    }
}

sub hex4 { sprintf( '0x%04X', $_[0] ) }

sub slurp {
    my $file = shift;
    open( my $fh, '<', $file ) or return undef;
    local $/;
    my $text = <$fh>;
    close $fh;
    return $text;
}

# parse a z88dk map file: list of { name, value, kind, scope, module, section, file }
sub read_map {
    my $file = shift;
    open( my $fh, '<', $file ) or return undef;
    my @syms;
    while ( my $line = <$fh> ) {
        # addresses are 16 bit: longer values (32-bit constants) are skipped
        next if $line !~ /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,4})\s*;\s*(.*)$/;
        my ( $name, $value, $rest ) = ( $1, hex( $2 ), $3 );
        my ( $kind, $scope, undef, $module, $section, $src ) = split( /\s*,\s*/, $rest, 6 );
        push @syms, { name => $name, value => $value, kind => $kind, scope => $scope,
            module => $module // '', section => $section // '', file => $src // '' };
    }
    close $fh;
    return \@syms;
}

# value of a symbol: the public definition, else a unique local one
sub sym {
    my ( $map, $name ) = @_;
    my @all = grep { $_->{'name'} eq $name } @$map;
    my @public = grep { $_->{'scope'} eq 'public' } @all;
    return $public[0]{'value'} if @public;
    my %values = map { $_->{'value'} => 1 } @all;
    return ( keys %values == 1 ) ? $all[0]{'value'} : undef;
}

# end of a binary, BSS included: the highest section tail
sub main_end {
    my $map = shift;
    my $end;
    foreach my $s ( @$map ) {
        next if $s->{'name'} !~ /^__\w+_tail$/ or $s->{'scope'} ne 'public';
        $end = $s->{'value'} if not defined $end or $s->{'value'} > $end;
    }
    return $end;
}

##
## Inputs
##

my $features = slurp( "$gen/features.h" );
my $target = ( defined $features and $features =~ /^\s*#define\s+BUILD_FEATURE_ZX_TARGET_(48|128)\b/m ) ? $1 : undef;
my @engines = defined $features ? ( $features =~ /^\s*#define\s+BUILD_FEATURE_SPRITE_ENGINE_(SP1|JSP)\b/mg ) : ();
my $sprite_engine = ( @engines == 1 ) ? $engines[0] : undef;
my $main_map = read_map( "$dir/main.map" );
my $cfg = eval { YAML::LoadFile( $config ) };

# a cpc-flat build (CPC 464, #348): its own checks, then nothing else applies
if ( defined $features and $features =~ /^\s*#define\s+BUILD_FEATURE_PLATFORM_CPC_FLAT\b/m ) {
    cpc_flat_checks();
    exit( $failed ? 1 : 0 );
}
# a cpc-banked build (CPC 6128, map S, #426): the same, with its own checks
if ( defined $features and $features =~ /^\s*#define\s+BUILD_FEATURE_PLATFORM_CPC_BANKED\b/m ) {
    cpc_banked_checks();
    exit( $failed ? 1 : 0 );
}

if ( not defined $target or not defined $main_map or not defined $cfg ) {
    my $why = join( ', ',
        ( defined $target ? () : "no ZX target in $gen/features.h" ),
        ( defined $main_map ? () : "cannot read $dir/main.map" ),
        ( defined $cfg ? () : "cannot read $config" ) );
    report( $_, $why ) for qw( B-06 B-07 B-10 B-11 B-17 );
    b02() if defined $opt{'l'};
    b24();
    report( 'B-20', $why ) if defined $opt{'m'};
    exit 1;
}

# 128K: datasets and codesets placed in banks, from bank_bins.cfg
# ("<type> <bank_num> <path> <ids...>"): { id => bank }, undef if it cannot
# be read
sub bank_of {
    my $type = shift;
    open( my $fh, '<', "$gen/bank_bins.cfg" ) or return undef;
    my %bank;
    while ( my $line = <$fh> ) {
        next if $line =~ /^\s*(#|$)/;
        my ( $t, $b, undef, @n ) = split( ' ', $line );
        if ( $t eq $type ) { $bank{ $_ } = $b for @n }
    }
    close $fh;
    return \%bank;
}
my ( $ds_bank, $cs_bank ) = $target == 128 ? ( bank_of( 'dataset' ), bank_of( 'codeset' ) ) : ( {}, {} );
my ( $datasets, $codesets ) = map { defined $_ ? [ sort { $a <=> $b } keys %$_ ] : undef } $ds_bank, $cs_bank;

my $int128 = $cfg->{'interrupts_128'};
# config values may be written in hex (0x...) or decimal, as loadertool.pl accepts
sub cfg_num { my $v = shift // 0; return $v =~ /^0x/i ? hex( $v ) : $v }
my $iv_table_128  = cfg_num( $int128->{'iv_table_addr'} );
my $base_code_128 = cfg_num( $int128->{'base_code_address'} );

# 128K: datasets are decompressed by the engine at BANKED_DATASET_BASE_ADDRESS,
# defined in engine source only (engine/include/rage1/dataset.h)
my $ds_h = slurp( "$engine/include/rage1/dataset.h" ) // '';
my ( $ds_base ) = map { hex } $ds_h =~ /^\s*#define\s+BANKED_DATASET_BASE_ADDRESS\s+(0x[0-9a-fA-F]+)/m;

# 128K: heap start and size as compiled: init_memory() calls
# heap_init( MALLOC_HEAP_START, MALLOC_HEAP_SIZE ), a callee function,
# so the size is pushed first, then the start (pushed, or in HL at the
# call). HL is followed through "ld hl", "ld h" and "ld l": SDCC loads only
# H when L already holds the right byte (start 0x7480, size 0x0B80)
my ( $heap_start, $heap_size );
{
    my $lis = slurp( "$dir/engine/src/memory.c.lis" );
    if ( defined $lis and $lis =~ /\s_init_memory:(.*?)\bcall\s+_heap_init_callee\b/s ) {
        my ( $hl, @push );
        foreach my $l ( split( /\n/, $1 ) ) {
            if ( $l =~ /\bld\s+hl\s*,\s*(0x[0-9a-fA-F]+)\s*$/ ) {
                $hl = hex( $1 );
            } elsif ( $l =~ /\bld\s+([hl])\s*,\s*(0x[0-9a-fA-F]+)\s*$/ ) {
                $hl = defined( $hl ) ? ( $1 eq 'h' ? ( hex( $2 ) << 8 ) | ( $hl & 0xFF ) : ( $hl & 0xFF00 ) | hex( $2 ) ) : undef;
            } elsif ( $l =~ /\bpush\s+hl\b/ ) {
                push @push, $hl;
            }
        }
        push @push, $hl if @push == 1;
        ( $heap_size, $heap_start ) = @push[ -2, -1 ]
            if @push >= 2 and defined( $push[-2] ) and defined( $push[-1] );
    } elsif ( defined $lis and $lis =~ /\s_init_memory:/ and ( $sprite_engine // '' ) eq 'JSP' ) {
        # no heap with JSP: the datasets may reach the IV table
        ( $heap_start, $heap_size ) = ( $iv_table_128, 0 );
    }
}

##
## B-05: codeset, banked code and bank binaries fit in a 16K bank (128K)
##

if ( $target == 128 ) {
    my @fails;
    my @bins = ( glob( "$gen/codesets/codeset_*.bin" ), glob( "$gen/bank_*.bin" ) );
    push @fails, "no bank_N.bin in $gen" if not grep { m{/bank_\d+\.bin$} } @bins;
    push @bins, "$dir/engine/banked_code/banked_code.bin";
    foreach my $bin ( @bins ) {
        my $size = -s $bin;
        if ( not defined $size ) {
            push @fails, "missing $bin";
        } elsif ( $size > $bank_size ) {
            push @fails, "$bin size=$size max=$bank_size";
        }
    }
    report( 'B-05', @fails );
}

##
## B-06: section addresses from the map files
##

{
    my @fails;
    my $check = sub {
        my ( $what, $got, $want ) = @_;
        if ( not defined $got ) {
            push @fails, "$what: symbol not found";
        } elsif ( $got != $want ) {
            push @fails, "$what got=" . hex4( $got ) . " want=" . hex4( $want );
        }
    };

    # main code: where the generated loader loads and starts it
    my $loader = slurp( "$gen/asmloader/asmloader.asm" );
    my @jumps = defined $loader ? ( $loader =~ /^\s*jp\s+(0x[0-9a-fA-F]+)\s*$/mg ) : ();
    if ( @jumps != 1 ) {
        push @fails, "main entry: expected one 'jp 0xNNNN' in asmloader.asm, found " . scalar( @jumps );
    } else {
        $check->( 'main __CODE_head vs loader', sym( $main_map, '__CODE_head' ), hex( $jumps[0] ) );
    }

    if ( $target == 128 ) {
        $check->( 'main __CODE_head vs base_code_address', sym( $main_map, '__CODE_head' ), $base_code_128 );

        my $bmap = read_map( "$dir/engine/banked_code/banked_code.map" );
        if ( defined $bmap ) {
            $check->( 'banked_code.map _all_banked_functions', sym( $bmap, '_all_banked_functions' ), $bank_window );
        } else {
            push @fails, "cannot read banked_code.map";
        }

        push @fails, "cannot read $gen/bank_bins.cfg" if not defined $datasets;
        foreach my $n ( @{ $codesets // [] } ) {
            my $map = read_map( "$gen/codesets/codeset_$n.map" );
            if ( defined $map ) {
                $check->( "codeset_$n.map _all_codeset_assets", sym( $map, '_all_codeset_assets' ), $bank_window );
            } else {
                push @fails, "cannot read codeset_$n.map";
            }
        }

        if ( not defined $ds_base ) {
            push @fails, "BANKED_DATASET_BASE_ADDRESS not found in $engine/include/rage1/dataset.h";
        } elsif ( defined $datasets and not @$datasets ) {
            push @fails, "no datasets in bank_bins.cfg";
        } else {
            foreach my $n ( @{ $datasets // [] } ) {
                my $map = read_map( "$gen/datasets/dataset_$n.map" );
                if ( defined $map ) {
                    $check->( "dataset_$n.map _all_assets_dataset_$n", sym( $map, "_all_assets_dataset_$n" ), $ds_base );
                } else {
                    push @fails, "cannot read dataset_$n.map";
                }
            }
        }
    }
    report( 'B-06', @fails );
}

##
## B-07: main binary + BSS end below the next fixed structure
##

{
    my @fails;
    my %limits;     # name => address of fixed structures above the main binary

    if ( not defined $sprite_engine ) {
        push @fails, "expected one BUILD_FEATURE_SPRITE_ENGINE_{SP1,JSP} in $gen/features.h, found " . scalar( @engines );
    } elsif ( $sprite_engine eq 'JSP' ) {
        # JSP data block: the lowest of the __at()-placed JSP tables
        my @jsp = map { $_->{'value'} } grep { $_->{'name'} =~ /^_jsp_\w+$/ and $_->{'kind'} eq 'const' } @$main_map;
        if ( @jsp ) {
            $limits{'JSP data'} = ( sort { $a <=> $b } @jsp )[0];
        } else {
            push @fails, "no JSP data symbols (_jsp_*) in main.map";
        }
    } else {
        # SP1 data: the lowest SP1 data structure address from the z88dk config
        my @sp1 = grep { defined } map { sym( $main_map, "SP1V_$_" ) }
            qw( UPDATELISTH UPDATELISTT PIXELBUFFER ATTRBUFFER UPDATEARRAY TILEARRAY ROTTBL );
        if ( @sp1 ) {
            $limits{'SP1 data'} = ( sort { $a <=> $b } @sp1 )[0];
        } else {
            push @fails, "no SP1 data symbols (SP1V_*) in main.map";
        }
    }

    if ( $target == 48 ) {
        # The 48K IV table address is not stated by any build output: it is
        # defined in engine/src/interrupts.c.  Take the IV_ADDR whose ISR_ADDR
        # equals the stack top the build used (REGISTER_SP, just below the ISR).
        my $isr = sym( $main_map, 'REGISTER_SP' );
        my $src = slurp( "$engine/src/interrupts.c" ) // '';
        my @iv  = $src =~ /^\s*#define\s+IV_ADDR\s+\(\s*\(\s*unsigned char\s*\*\s*\)\s*(0x[0-9a-fA-F]+)\s*\)/mg;
        my @isr = $src =~ /^\s*#define\s+ISR_ADDR\s+\(\s*\(\s*unsigned char\s*\*\s*\)\s*(0x[0-9a-fA-F]+)\s*\)/mg;
        my @match = defined $isr ? grep { hex( $isr[$_] ) == $isr } 0 .. $#isr : ();
        if ( not defined $isr ) {
            push @fails, "REGISTER_SP not found in main.map";
        } elsif ( @iv != @isr or @match != 1 ) {
            push @fails, "no unique 48K IV_ADDR/ISR_ADDR pair for ISR " . hex4( $isr ) . " in interrupts.c";
        } else {
            $limits{'IV table'} = hex( $iv[ $match[0] ] );
        }
    }

    my $end = main_end( $main_map );
    if ( not defined $end ) {
        push @fails, "no section tails in main.map";
    } else {
        foreach my $name ( sort keys %limits ) {
            push @fails, "main end=" . hex4( $end ) . " above $name=" . hex4( $limits{ $name } )
                if $end > $limits{ $name };
        }
    }
    report( 'B-07', @fails );
}

##
## B-08: 128K heap placement, no dataset overlap
##

if ( $target == 128 ) {
    my @fails;

    my $h = slurp( "$gen/game_data.h" ) // '';
    my ( $want_size ) = $h =~ /^\s*#define\s+BUILD_MAX_HEAP_SPRITE_USAGE\s+(\d+)/m;

    if ( not defined $heap_start ) {
        push @fails, "heap_init() arguments not found in $dir/engine/src/memory.c.lis";
    } else {
        push @fails, "a heap of $heap_size bytes in a JSP game" if $heap_size and ( $sprite_engine // '' ) eq 'JSP';
        push @fails, "heap size=$heap_size want BUILD_MAX_HEAP_SPRITE_USAGE=" . ( $want_size // 'undefined' )
            if not defined $want_size or $heap_size != $want_size;
        push @fails, "heap start+size=" . hex4( $heap_start + $heap_size ) . " want iv_table_addr=" . hex4( $iv_table_128 )
            if $heap_start + $heap_size != $iv_table_128;

        # every dataset, at its linked address, ends at or below the heap start
        push @fails, "cannot read $gen/bank_bins.cfg" if not defined $datasets;
        foreach my $n ( @{ $datasets // [] } ) {
            my $save = "$gen/datasets/dataset_$n.bin.save";
            my $map = read_map( "$gen/datasets/dataset_$n.map" );
            my $base = defined $map ? sym( $map, "_all_assets_dataset_$n" ) : undef;
            if ( not defined $base ) {
                push @fails, "dataset_$n: base address not found";
                next;
            }
            # end: the highest section tail (BSS included), at least base + file size
            my $ds_end = main_end( $map ) // 0;
            my $size = -s $save;
            if ( not defined $size ) {
                push @fails, "missing $save";
            } elsif ( $base + $size > $ds_end ) {
                $ds_end = $base + $size;
            }
            push @fails, "dataset_$n end=" . hex4( $ds_end ) . " overlaps heap start=" . hex4( $heap_start )
                if $ds_end > $heap_start;
        }
    }
    report( 'B-08', @fails );
}

##
## B-04: 128K dataset size: every dataset fits between the dataset base
## address and the heap, which ends at the IV table
##

if ( $target == 128 ) {
    my @fails;
    if ( not defined $ds_base ) {
        push @fails, "BANKED_DATASET_BASE_ADDRESS not found in $engine/include/rage1/dataset.h";
    } elsif ( not defined $heap_size ) {
        push @fails, "heap_init() arguments not found in $dir/engine/src/memory.c.lis";
    } elsif ( not defined $datasets ) {
        push @fails, "cannot read $gen/bank_bins.cfg";
    } elsif ( not @$datasets ) {
        push @fails, "no datasets in bank_bins.cfg";
    } else {
        my $max = $iv_table_128 - $ds_base - $heap_size;
        foreach my $n ( @$datasets ) {
            my $size = -s "$gen/datasets/dataset_$n.bin.save";
            if ( not defined $size ) {
                push @fails, "missing $gen/datasets/dataset_$n.bin.save";
            } elsif ( $size > $max ) {
                push @fails, "dataset_$n size=$size max=$max (iv_table_addr " . hex4( $iv_table_128 )
                    . " - dataset base " . hex4( $ds_base ) . " - heap size $heap_size)";
            }
        }
    }
    report( 'B-04', @fails );
}

##
## B-09: 128K interrupt configuration (etc/rage1-config.yml)
##

if ( $target == 128 ) {
    my @fails;
    my @missing = grep { not defined $int128->{ $_ } } qw( iv_table_addr isr_vector_byte isr_vector_address base_code_address );
    if ( @missing ) {
        push @fails, "interrupts_128 in $config lacks: @missing";
    } else {
        my $isr_byte = cfg_num( $int128->{'isr_vector_byte'} );
        my $isr      = cfg_num( $int128->{'isr_vector_address'} );
        push @fails, "iv_table_addr=" . hex4( $iv_table_128 ) . " not 256-aligned"
            if $iv_table_128 % 256;
        push @fails, "isr_vector_address=" . hex4( $isr ) . " want isr_vector_byte*0x101=" . hex4( $isr_byte * 0x101 )
            if $isr != $isr_byte * 0x101;
        push @fails, "base_code_address=" . hex4( $base_code_128 ) . " want isr_vector_address+3=" . hex4( $isr + 3 )
            if $base_code_128 != $isr + 3;

        # the stack grows down from the ISR address (the build's REGISTER_SP)
        # towards the end of the IV table
        my $sp    = sym( $main_map, 'REGISTER_SP' );
        my $stack = sym( $main_map, 'CRT_STACK_SIZE' );
        if ( not defined $sp ) {
            push @fails, "REGISTER_SP not found in main.map";
        } elsif ( $sp != $isr ) {
            push @fails, "REGISTER_SP=" . hex4( $sp ) . " want isr_vector_address=" . hex4( $isr );
        }
        my $room = $isr - ( $iv_table_128 + $iv_table_size );
        if ( not defined $stack ) {
            push @fails, "CRT_STACK_SIZE not found in main.map";
        } elsif ( $room < $stack ) {
            push @fails, "stack room between IV table end=" . hex4( $iv_table_128 + $iv_table_size )
                . " and ISR=" . hex4( $isr ) . " is $room bytes, CRT_STACK_SIZE=$stack";
        }
    }
    report( 'B-09', @fails );
}

# number in asm or config syntax: 0x.., $.., decimal
sub asm_num {
    my $v = shift;
    return $v =~ /^0x([0-9a-f]+)$/i ? hex( $1 ) : $v =~ /^\$([0-9a-f]+)$/i ? hex( $1 ) : $v =~ /^\d+$/ ? $v : undef;
}

my $loader_asm = slurp( "$gen/asmloader/asmloader.asm" );
my ( $loader_org ) = defined $loader_asm ? map { asm_num( $_ ) } $loader_asm =~ /^\s*org\s+(\S+)/m : ();

##
## B-10: the asm loader fits between its org and the main binary
##

{
    my @fails;
    my $size = -s "$gen/asmloader/asmloader.bin";
    my $main = sym( $main_map, '__CODE_head' );
    push @fails, "no org in $gen/asmloader/asmloader.asm" if not defined $loader_org;
    push @fails, "missing $gen/asmloader/asmloader.bin" if not defined $size;
    push @fails, "__CODE_head not found in main.map" if not defined $main;
    if ( not @fails ) {
        if ( $main <= $loader_org ) {
            push @fails, "main org=" . hex4( $main ) . " not above loader org=" . hex4( $loader_org );
        } elsif ( $size > $main - $loader_org ) {
            push @fails, "loader size=$size above its slot " . hex4( $loader_org ) . "-" . hex4( $main )
                . " (" . ( $main - $loader_org ) . " bytes)";
        }
    }
    report( 'B-10', @fails );
}

##
## B-11: TAP blocks match the load sequence of the asm loader
##

{
    my @fails;

    # TAP blocks, from tools/tapdump.pl: { flag, size (data bytes), type, length, start }
    my @blocks;
    my $tap = "$dir/game-zx$target.tap";
    my $tap_size = -s $tap;
    if ( not defined $tap_size ) {
        push @fails, "missing $tap";
    } elsif ( open( my $fh, '-|', 'sh', '-c', 'exec "$1" "$2" "$3" 2>&1', 'sh', $^X, "$repo/tools/tapdump.pl", $tap ) ) {
        while ( my $line = <$fh> ) {
            if ( $line =~ /^Block #\d+: pos = (\d+), size = (\d+), flag = (\d+)/ ) {
                push @blocks, { pos => $1, size => $2 - 2, flag => $3 };
            } elsif ( @blocks and $line =~ /^\s+\[Header\] Type: (\w+), File Name: ".{10}", Length: (\d+)(?:.*Start Address: (\d+))?/ ) {
                @{ $blocks[-1] }{qw( type length start )} = ( $1, $2, $3 );
            }
        }
        close $fh;
        push @fails, "tools/tapdump.pl failed on $tap" if $?;
        push @fails, "no blocks in $tap" if not @blocks;
        push @fails, "$tap: blocks end at " . ( $blocks[-1]{'pos'} + $blocks[-1]{'size'} + 4 ) . ", file size $tap_size"
            if @blocks and $blocks[-1]{'pos'} + $blocks[-1]{'size'} + 4 != $tap_size;
    } else {
        push @fails, "cannot run tools/tapdump.pl: $!";
    }

    # headed blocks (loaded by BASIC) first, then the headerless ones (loaded by the asm loader)
    my ( @headers, @headerless );
    for ( my $i = 0; $i < @blocks; $i++ ) {
        my $b = $blocks[ $i ];
        if ( $b->{'flag'} != 0 ) {
            push @headerless, $b;
            next;
        }
        my $d = $blocks[ $i + 1 ];
        if ( not defined $b->{'length'} ) {
            push @fails, "block $i: unreadable header";
        } elsif ( not defined $d or $d->{'flag'} == 0 or $d->{'size'} != $b->{'length'} ) {
            push @fails, "block $i: header of length $b->{'length'} not followed by a data block of that size";
        }
        push @fails, "block $i: header after headerless blocks" if @headerless;
        push @headers, $b;
        $i++;
    }
    push @fails, "first block is not a PROGRAM header" if @blocks and ( $blocks[0]{'type'} // '' ) ne 'PROGRAM';

    # the asm loader: one CODE block at its org, of its size
    my $loader_size = -s "$gen/asmloader/asmloader.bin";
    my @lh = grep { ( $_->{'type'} // '' ) eq 'CODE' and defined $loader_org and $_->{'start'} == $loader_org } @headers;
    if ( @lh != 1 ) {
        push @fails, "expected one CODE header at the loader org, found " . scalar( @lh );
    } elsif ( not defined $loader_size or $lh[0]{'length'} != $loader_size ) {
        push @fails, "loader CODE length=$lh[0]{'length'} want asmloader.bin size=" . ( $loader_size // 'missing' );
    }

    # loads in the asm loader: flag (A), size (DE), destination (IX), bank paged in
    my ( $reg_a, $de, $ix, $bank );
    my @loads;
    foreach my $line ( split( /\n/, $loader_asm // '' ) ) {
        $line =~ s/;.*//;
        if    ( $line =~ /^\s*ld\s+a\s*,\s*(\S+)\s*$/i )   { $reg_a = asm_num( $1 ) }
        elsif ( $line =~ /^\s*xor\s+a\s*$/i )             { $reg_a = 0 }
        elsif ( $line =~ /^\s*call\s+bswitch\s*$/i )      { $bank = $reg_a }
        elsif ( $line =~ /^\s*ld\s+de\s*,\s*(\S+)\s*$/i )  { $de = asm_num( $1 ) }
        elsif ( $line =~ /^\s*ld\s+ix\s*,\s*(\S+)\s*$/i )  { $ix = asm_num( $1 ) }
        elsif ( $line =~ /^\s*call\s+LD_BYTES\s*$/i )     { push @loads, { flag => $reg_a, size => $de, dest => $ix, bank => $bank } }
    }
    push @fails, "no LD_BYTES loads in asmloader.asm" if not @loads;

    if ( @headerless != @loads ) {
        push @fails, scalar( @headerless ) . " headerless blocks in $tap, " . scalar( @loads ) . " loads in asmloader.asm";
    }
    foreach my $n ( 0 .. ( @headerless < @loads ? $#headerless : $#loads ) ) {
        my ( $b, $l ) = ( $headerless[ $n ], $loads[ $n ] );
        push @fails, "load $n: TAP block size=$b->{'size'} flag=$b->{'flag'}, loader size="
            . ( $l->{'size'} // '?' ) . " flag=" . ( $l->{'flag'} // '?' )
            if not defined $l->{'size'} or not defined $l->{'flag'} or $b->{'size'} != $l->{'size'} or $b->{'flag'} != $l->{'flag'};
    }

    # what is loaded: every bank_N.bin once into its bank, main once (with
    # bank 0 paged in on 128K), and one load per SUB
    my $main = sym( $main_map, '__CODE_head' );
    my %bank_bins = map { m{/bank_(\d+)\.bin$} ? ( $1 => -s $_ ) : () } glob( "$gen/bank_*.bin" );
    my @subs = grep { m{/sub_\w+\.bin$} } glob( "$gen/sub_*.bin" );
    my ( %banks_loaded, $n_main, $n_other );
    foreach my $l ( @loads ) {
        next if not defined $l->{'dest'};
        # a load into the paging window with bank N (not 0) paged in goes
        # into bank N; with bank 0 paged in it is another load (a SUB with
        # LOAD_ADDRESS 0xC000)
        if ( $target == 128 and $l->{'dest'} == $bank_window and ( $l->{'bank'} // 0 ) != 0 ) {
            my $bn = $l->{'bank'};
            $banks_loaded{ $bn }++;
            if ( not defined $bank_bins{ $bn } ) {
                push @fails, "load into bank $bn: no bank_$bn.bin";
            } elsif ( defined $l->{'size'} and $l->{'size'} != $bank_bins{ $bn } ) {
                push @fails, "load into bank $bn: size=$l->{'size'} want bank_$bn.bin size=$bank_bins{ $bn }";
            }
        } elsif ( defined $main and $l->{'dest'} == $main ) {
            $n_main++;
            push @fails, "main loaded with bank " . ( $l->{'bank'} // 'none' ) . " paged in, want bank 0"
                if $target == 128 and ( $l->{'bank'} // -1 ) != 0;
        } else {
            $n_other++;
        }
    }
    foreach my $bn ( sort { $a <=> $b } keys %bank_bins ) {
        push @fails, "bank_$bn.bin loaded " . ( $banks_loaded{ $bn } // 0 ) . " times" if ( $banks_loaded{ $bn } // 0 ) != 1;
    }
    push @fails, "main loaded " . ( $n_main // 0 ) . " times" if ( $n_main // 0 ) != 1;
    push @fails, ( $n_other // 0 ) . " other loads, " . scalar( @subs ) . " SUBs (sub_*.bin)" if ( $n_other // 0 ) != @subs;

    report( 'B-11', @fails );
}

##
## B-12: 128K: dataset_info (from banktool) places every compressed dataset
## in its bank, and each one decompresses to its dataset binary
##

if ( $target == 128 ) {
    my @fails;

    # dataset_info.asm: per dataset, in dataset order: db bank, dw size, dw offset;
    # after it, with SCREEN_STORE CELLMAP, the tables of the cell maps, and then
    # the size of a dataset has the grids of its screens too, after the blob
    my @info;
    my $asm = slurp( "$gen/dataset_info.asm" );
    my ( $body ) = defined $asm ? $asm =~ /^_dataset_info:[^\n]*\n(.*?)(?=^_|\z)/ms : ();
    my $cell_maps = ( defined $asm and $asm =~ /^_cell_map_table:/m );
    if ( not defined $body ) {
        push @fails, "no _dataset_info table in $gen/dataset_info.asm";
    } else {
        my @vals;
        foreach my $line ( split( /\n/, $body ) ) {
            $line =~ s/;.*//;
            push @vals, [ $1, asm_num( $2 ) ] if $line =~ /^\s*d([bw])\s+(\S+)\s*$/;
        }
        while ( my @e = splice( @vals, 0, 3 ) ) {
            if ( join( '', map { $_->[0] } @e ) ne 'bww' or grep { not defined $_->[1] } @e ) {
                push @fails, "dataset_info.asm: entry " . scalar( @info ) . " is not db bank, dw size, dw offset";
                last;
            }
            push @info, [ map { $_->[1] } @e ];
        }
    }

    if ( not defined $datasets ) {
        push @fails, "cannot read $gen/bank_bins.cfg";
    } elsif ( not @fails and join( ',', @$datasets ) ne join( ',', 0 .. $#info ) ) {
        push @fails, "dataset_info has " . scalar( @info ) . " entries, bank_bins.cfg lists datasets " . join( ',', @$datasets );
    }

    foreach my $n ( 0 .. ( @fails ? -1 : $#info ) ) {
        my ( $bank, $size, $offset ) = @{ $info[ $n ] };
        push @fails, "dataset_$n: dataset_info bank $bank, bank_bins.cfg bank $ds_bank->{ $n }" if $bank != $ds_bank->{ $n };
        my $bin = slurp( "$gen/bank_$bank.bin" );
        if ( not defined $bin ) {
            push @fails, "dataset_$n: cannot read bank_$bank.bin";
            next;
        }
        if ( $offset + $size > length( $bin ) ) {
            push @fails, "dataset_$n: offset=$offset size=$size beyond the end of bank_$bank.bin (" . length( $bin ) . " bytes)";
            next;
        }

        # the blob at that position decompresses to dataset_N.bin.save
        my $want = slurp( "$gen/datasets/dataset_$n.bin.save" );
        my $tmp = File::Temp->newdir();
        open( my $fh, '>:raw', "$tmp/blob.zx0" ) or die "$tmp/blob.zx0: $!";
        print $fh substr( $bin, $offset, $size );
        close $fh;
        my $status = system( 'sh', '-c', 'exec z88dk-dzx0 -f "$1" "$2" >/dev/null 2>&1', 'sh', "$tmp/blob.zx0", "$tmp/blob.bin" );
        my $got = slurp( "$tmp/blob.bin" );
        if ( not defined $want ) {
            push @fails, "dataset_$n: missing dataset_$n.bin.save";
        } elsif ( ( $status and not $cell_maps ) or not defined $got ) {
            # (with the grids it says that the input is too long, once it has written all)
            push @fails, "dataset_$n: z88dk-dzx0 failed on bank_$bank.bin offset $offset size $size";
        } elsif ( $got ne $want ) {
            push @fails, "dataset_$n: bank_$bank.bin offset $offset size $size decompresses to " . length( $got )
                . " bytes that differ from dataset_$n.bin.save (" . length( $want ) . " bytes)";
        }
    }
    report( 'B-12', @fails );
}

##
## B-13: 128K: codeset banks agree: bank_bins.cfg (banktool), the engine's
## codeset_valid_banks[] (engine/src/codeset.c, initialized from game_data.h's
## CODESET_VALID_BANKS since #244) and the .bank_num of each
## all_codeset_functions entry (datagen, game_data.c)
##

if ( $target == 128 ) {
    my @fails;
    if ( not defined $codesets ) {
        push @fails, "cannot read $gen/bank_bins.cfg";
    } else {
        # the engine pages codeset N in from codeset_valid_banks[ N ]
        my $src = slurp( "$engine/src/codeset.c" ) // '';
        my ( $list ) = $src =~ /^\s*uint8_t\s+codeset_valid_banks\s*\[[^\]]*\]\s*=\s*(\{[^}]*\}|\w+)/m;
        # the initializer may be a macro of game_data.h (CODESET_VALID_BANKS, #244)
        ( $list ) = ( slurp( "$gen/game_data.h" ) // '' ) =~ /^\s*#define\s+\Q$list\E\s+(\{[^}]*\})/m
            if defined $list and $list =~ /^\w+$/;
        # (datagen writes CODESET_VALID_BANKS only for a game with codesets)
        if ( not defined $list ) {
            push @fails, "codeset_valid_banks[] initializer not found in $engine/src/codeset.c or $gen/game_data.h"
                if @$codesets;
        } else {
            my @valid = map { asm_num( $_ ) } $list =~ /(\w+)/g;
            foreach my $c ( @$codesets ) {
                push @fails, "codeset $c: bank_bins.cfg bank $cs_bank->{ $c }, codeset.c codeset_valid_banks[ $c ] "
                    . ( $valid[ $c ] // 'undefined' )
                    if not defined $valid[ $c ] or $valid[ $c ] != $cs_bank->{ $c };
            }
        }

        # each codeset function: its global index and name (game_data.h), its
        # bank (game_data.c, entry of that index) and the codeset whose map
        # defines it
        my %name_of = reverse( ( slurp( "$gen/game_data.h" ) // '' ) =~ /^\s*#define\s+CODESET_FUNCTION_(\w+)\s+\(\s*(\d+)\s*\)/mg );
        my ( $table ) = ( slurp( "$gen/game_data.c" ) // '' ) =~ /\ball_codeset_functions\s*\[[^\]]*\]\s*=\s*\{(.*?)\n\s*\}\s*;/s;
        my @banks = defined $table ? $table =~ /\.bank_num\s*=\s*(\d+)/g : ();
        my %codeset_of;
        foreach my $c ( @$codesets ) {
            my $map = read_map( "$gen/codesets/codeset_$c.map" );
            if ( not defined $map ) {
                push @fails, "cannot read codeset_$c.map";
                next;
            }
            push @{ $codeset_of{ lc( substr( $_->{'name'}, 1 ) ) } }, $c
                for grep { $_->{'kind'} eq 'addr' and $_->{'scope'} eq 'public' and $_->{'name'} =~ /^_\w/ } @$map;
        }
        push @fails, scalar( @banks ) . " all_codeset_functions entries, " . scalar( keys %name_of ) . " CODESET_FUNCTION_ indexes"
            if @banks != keys %name_of;
        foreach my $i ( 0 .. $#banks ) {
            my $name = lc( $name_of{ $i } // '' );
            my @in = @{ $codeset_of{ $name } // [] };
            if ( $name eq '' ) {
                push @fails, "all_codeset_functions[ $i ]: no CODESET_FUNCTION_ index $i in game_data.h";
            } elsif ( @in != 1 ) {
                push @fails, "function $name defined in " . scalar( @in ) . " codeset maps";
            } elsif ( $banks[ $i ] != $cs_bank->{ $in[0] } ) {
                push @fails, "function $name (codeset $in[0]): .bank_num=$banks[ $i ], bank_bins.cfg bank $cs_bank->{ $in[0] }";
            }
        }
    }
    report( 'B-13', @fails );
}

##
## B-17: tools/check_banked_code_definitions.pl passes on the generated files
##

{
    my @fails;
    # the tool reads build/generated/... relative to the current directory
    if ( open( my $fh, '-|', 'sh', '-c', 'cd "$1" && exec "$2" "$3" 2>&1', 'sh', $dir, $^X, "$repo/tools/check_banked_code_definitions.pl" ) ) {
        my @out = <$fh>;
        close $fh;
        if ( $? ) {
            chomp( @out );
            push @fails, join( ' | ', grep { not /^Checking banked code definitions/ } @out ) || "exit status " . ( $? >> 8 );
        }
    } else {
        push @fails, "cannot run tools/check_banked_code_definitions.pl: $!";
    }
    report( 'B-17', @fails );
}

b24();

##
## B-22: tier U, 128K: top-level game_src code (test code, rt) ends below 0xC000
##

if ( $opt{'u'} and $target == 128 ) {
    my @fails;
    # a module's part of a section ends where the next symbol of another
    # module in that section starts, or at the section tail
    my %by_section;
    push @{ $by_section{ $_->{'section'} } }, $_ for grep { $_->{'kind'} eq 'addr' and $_->{'section'} ne '' } @$main_map;
    my %ends;       # "module section" => end address
    foreach my $section ( keys %by_section ) {
        my @syms = sort { $a->{'value'} <=> $b->{'value'} } @{ $by_section{ $section } };
        my $tail = sym( $main_map, "__${section}_tail" );
        for my $i ( 0 .. $#syms ) {
            my $s = $syms[$i];
            next if $s->{'file'} !~ m{(^|/)build/game_src/[^/]+:\d+$};
            my ( $next ) = grep { $_->{'module'} ne $s->{'module'} and $_->{'value'} > $s->{'value'} } @syms[ $i + 1 .. $#syms ];
            my $end = defined $next ? $next->{'value'} : $tail;
            # a symbol lies inside its module: the module ends after it at least
            $end = $s->{'value'} + 1 if defined $end and $end <= $s->{'value'};
            if ( not defined $end ) {
                push @fails, "$s->{'module'} $section: no end found";
                next;
            }
            my $key = "$s->{'module'} $section";
            $ends{ $key } = $end if not defined $ends{ $key } or $end > $ends{ $key };
        }
    }
    push @fails, "no top-level game_src code in main.map" if not %ends;
    foreach my $key ( sort keys %ends ) {
        push @fails, "$key ends at " . hex4( $ends{ $key } ) . " above " . hex4( $bank_window )
            if $ends{ $key } > $bank_window;
    }
    report( 'B-22', @fails );
}

##
## B-24: no compiled C function uses IX or IY before it sets it (#483):
## tests/lib/ixcheck.pl on every *.c.lis listing under engine/, build/
## (but build/_tests/, the trees of all-test-builds) and external/ of the
## listings tree (-i, default the build directory).  z88dk 2.5's code-size
## peephole rules once dropped a function's frame setup and left a call to
## a helper that writes through IX (#89).  No listing is a failure: the
## check would prove nothing
##

sub b24 {
    my $root = $opt{'i'} // $dir;
    my @lis;
    File::Find::find( { no_chdir => 1, wanted => sub {
        if ( -d $_ and $_ eq "$root/build/_tests" ) {
            $File::Find::prune = 1;
        } elsif ( /\.c\.lis$/ and -f $_ ) {
            push @lis, $_;
        }
    } }, grep { -d } map { "$root/$_" } qw( engine build external ) );
    my @fails;
    if ( not @lis ) {
        push @fails, "no *.c.lis listings under $root/{engine,build,external}";
    } elsif ( open( my $fh, '-|', $^X, "$FindBin::Bin/ixcheck.pl", sort @lis ) ) {
        my @out = <$fh>;
        close $fh;
        my $status = $? >> 8;
        chomp( @out );
        if ( $status == 1 ) {
            push @fails, scalar( @out ) . " function(s): " . join( ' | ', @out[ 0 .. ( $#out < 2 ? $#out : 2 ) ] );
        } elsif ( $status ) {
            push @fails, "ixcheck.pl exit $status: " . join( ' | ', @out );
        }
    } else {
        push @fails, "cannot run tests/lib/ixcheck.pl: $!";
    }
    report( 'B-24', @fails );
}

##
## B-02: no warnings in the build log outside the allowlist
##

sub b02 {
    my @fails;
    my @allow;
    if ( open( my $fh, '<', $allowlist ) ) {
        while ( my $line = <$fh> ) {
            chomp $line;
            next if $line =~ /^\s*(#|$)/;
            push @allow, qr/$line/;
        }
        close $fh;
    } else {
        push @fails, "cannot read $allowlist";
    }
    if ( open( my $fh, '<', $opt{'l'} ) ) {
        while ( my $line = <$fh> ) {
            chomp $line;
            next if $line !~ /warning/i;
            next if grep { $line =~ $_ } @allow;
            push @fails, $line;
        }
        close $fh;
    } else {
        push @fails, "cannot read $opt{'l'}";
    }
    report( 'B-02', @fails );
}

b02() if defined $opt{'l'};

##
## B-16a (128K): no tools/lowmemsym.pl warnings in the build log (lowmemcheck)
## B-16b: no tools/check_mmap_sections.sh findings in the build log
## (section-check).  Since #237 (D-22) a finding of either tool also fails
## the build; each check also fails if its tool did not run.
##

if ( defined $opt{'l'} ) {
    my @log;
    if ( open( my $fh, '<', $opt{'l'} ) ) {
        chomp( @log = <$fh> );
        close $fh;
    }
    # the line each tool starts with, and the lines it reports a finding with
    my $b16 = sub {
        my ( $id, $start, $finding ) = @_;
        my @fails;
        if ( not -r $opt{'l'} ) {
            push @fails, "cannot read $opt{'l'}";
        } elsif ( not grep { index( $_, $start ) == 0 } @log ) {
            push @fails, "the check did not run: no '$start' line in the build log";
        }
        report( $id, @fails, grep { $_ =~ $finding } @log );
    };
    $b16->( 'B-16a', 'Checking LOWMEM symbols...', qr/\*\* Warning: symbol / ) if $target == 128;
    $b16->( 'B-16b', 'Checking all compiler sections in MMAP.INC...', qr/^\*\* Section '.*' is not present in / );
}

##
## B-20: `make mem` (tools/mem-summary-*.sh) reported on this build: its
## header, and its code section starting at __code_compiler_head of main.map
## (the address the script reads); 128K: its dataset buffer (databuf) starts
## at the dataset base address, BANKED_DATASET_BASE_ADDRESS (dataset.h).
## The runner checks the exit status and stderr of `make mem`.
##

if ( defined $opt{'m'} ) {
    my @fails;
    my $mem = slurp( $opt{'m'} );
    if ( not defined $mem ) {
        push @fails, "cannot read $opt{'m'}";
    } else {
        $mem =~ s/\e\[[0-9;]*m//g;    # ANSI colours
        push @fails, "no 'MEMORY AND BANK USAGE REPORT' header" if $mem !~ /MEMORY AND BANK USAGE REPORT/;
        my $row = sub {
            my ( $name, $want, $why ) = @_;
            my @start = map { hex } $mem =~ /^\s*$name\s+\$([0-9a-fA-F]{4})\s+\$[0-9a-fA-F]{4}\s+\d+\s*$/mg;
            if ( @start != 1 ) {
                push @fails, "expected one '$name' row, found " . scalar( @start );
            } elsif ( not defined $want ) {
                push @fails, "$why not found";
            } elsif ( $start[0] != $want ) {
                push @fails, "$name starts at " . hex4( $start[0] ) . ", $why is " . hex4( $want );
            }
        };
        $row->( 'code', sym( $main_map, '__code_compiler_head' ), '__code_compiler_head (main.map)' );
        $row->( 'databuf', $ds_base, 'BANKED_DATASET_BASE_ADDRESS (dataset.h)' ) if $target == 128;
    }
    report( 'B-20', @fails );
}

exit( $failed ? 1 : 0 );

##
## cpc-flat builds (CPC 464, #348): B-02 (-l); B-23, the link map against
## its memory map (etc/rage1-config.yml, memory_map.cpc-flat: map F3 since
## #382, F2 with JSP's packed tables), checked by
## tools/check-cpc-flat-map.sh as the build's section-check-cpc does; B-20
## (-m): the report of tools/mem-summary-cpc464.sh, its header, its code row
## at __CODE_head and its jspdata row at _jsp_btt, the start of JSP's
## tables (main.map).  Every
## CPC build has JSP (#405): REGISTER_SP and JSP's tables must be in its map
## (#377).  The ZX checks (banks, IM2 table, TAP,
## loader) do not apply.
##

sub cpc_flat_checks {
    b02() if defined $opt{'l'};

    my $mm = defined $cfg ? $cfg->{'memory_map'}{'cpc-flat'} : undef;
    my @keys = qw( crt_org_code load_limit low_stack_size );
    my @why = (
        ( defined $main_map ? () : "cannot read $dir/main.map" ),
        ( defined $cfg ? () : "cannot read $config" ),
        ( defined $mm ? map { defined $mm->{ $_ } ? () : "no memory_map.cpc-flat.$_ in $config" } @keys : "no memory_map.cpc-flat in $config" ) );

    # every CPC build has JSP (#405): the stack top and JSP's tables must be
    # in its map (#377)
    my @fails = @why;
    if ( not @fails ) {
        push @fails, map { defined sym( $main_map, $_ ) ? () : "no $_ in $dir/main.map (every CPC build has JSP)" }
            qw( REGISTER_SP _jsp_ftt _jsp_dtt _jsp_btt _jsp_rottbl );
    }
    if ( not @fails ) {
        if ( open( my $fh, '-|', "$repo/tools/check-cpc-flat-map.sh", "$dir/main.map", map { $mm->{ $_ } } @keys ) ) {
            my @out = <$fh>;
            close $fh;
            if ( $? ) {
                chomp( @out );
                push @fails, join( ' | ', map { s/^\s+//r } @out ) || "exit status " . ( $? >> 8 );
            }
        } else {
            push @fails, "cannot run tools/check-cpc-flat-map.sh: $!";
        }
    }
    report( 'B-23', @fails );
    b24();

    if ( defined $opt{'m'} ) {
        my @fails = @why;
        my $mem = slurp( $opt{'m'} );
        if ( not defined $mem ) {
            push @fails, "cannot read $opt{'m'}";
        } elsif ( not @why ) {
            $mem =~ s/\e\[[0-9;]*m//g;    # ANSI colours
            push @fails, "no 'MEMORY USAGE REPORT (CPC 464)' header" if $mem !~ /MEMORY USAGE REPORT \(CPC 464\)/;
            foreach my $r ( [ 'code', sym( $main_map, '__CODE_head' ), '__CODE_head (main.map)' ],
                            [ 'jspdata', sym( $main_map, '_jsp_btt' ), '_jsp_btt (main.map)' ] ) {
                my ( $name, $want, $what ) = @$r;
                my @start = map { hex } $mem =~ /^\s*$name\s+\$([0-9a-fA-F]{4})\s+\$[0-9a-fA-F]{4}\s+\d+\s*$/mg;
                if ( @start != 1 ) {
                    push @fails, "expected one '$name' row, found " . scalar( @start );
                } elsif ( not defined $want ) {
                    push @fails, "$what not found";
                } elsif ( $start[0] != $want ) {
                    push @fails, "$name starts at " . hex4( $start[0] ) . ", $what is " . hex4( $want );
                }
            }
        }
        report( 'B-20', @fails );
    }
}

##
## cpc-banked builds (CPC 6128, map S, #426): B-02 (-l); B-23, the link map
## against memory map S (etc/rage1-config.yml, memory_map.cpc-banked and
## banking.cpc-banked), checked by tools/check-cpc-banked-map.sh with the
## arguments the build's section-check-cpc gives it; B-20 (-m): the report
## of tools/mem-summary-cpc6128.sh, its header, its code row at __CODE_head
## (main.map), its databuf row at banked_dataset_base (config; with a block of
## shared BTile cells, BUILD_DATASET_BASE_ADDRESS of game_data.h) and its
## jspdata row at _jsp_btt, the start of JSP's tables (main.map).  The ZX
## checks (IM2 table, loader, TAP) do not apply.
##

sub cpc_banked_checks {
    b02() if defined $opt{'l'};

    my $mm = defined $cfg ? $cfg->{'memory_map'}{'cpc-banked'} : undef;
    my $bk = defined $cfg ? $cfg->{'banking'}{'cpc-banked'} : undef;
    my @mm_keys = qw( crt_org_code stack_size banked_dataset_base );
    # datagen moves the buffer up if there is a block of shared BTile cells (#516)
    my ( $buffer ) = ( slurp( "$gen/game_data.h" ) // '' ) =~ /^#define BUILD_DATASET_BASE_ADDRESS\s+(\S+)/m;
    $buffer //= $mm->{'banked_dataset_base'} if defined $mm;
    my @bk_keys = qw( swap_window bank_size );
    my @why = (
        ( defined $main_map ? () : "cannot read $dir/main.map" ),
        ( defined $cfg ? () : "cannot read $config" ),
        ( defined $mm ? map { defined $mm->{ $_ } ? () : "no memory_map.cpc-banked.$_ in $config" } @mm_keys : "no memory_map.cpc-banked in $config" ),
        ( defined $bk ? map { defined $bk->{ $_ } ? () : "no banking.cpc-banked.$_ in $config" } @bk_keys : "no banking.cpc-banked in $config" ) );

    my @fails = @why;
    if ( not @fails ) {
        my @args = ( $mm->{'crt_org_code'}, $bk->{'swap_window'}, $bk->{'bank_size'}, $mm->{'stack_size'}, $buffer );
        if ( open( my $fh, '-|', "$repo/tools/check-cpc-banked-map.sh", "$dir/main.map", @args ) ) {
            my @out = <$fh>;
            close $fh;
            if ( $? ) {
                chomp( @out );
                push @fails, join( ' | ', map { s/^\s+//r } @out ) || "exit status " . ( $? >> 8 );
            }
        } else {
            push @fails, "cannot run tools/check-cpc-banked-map.sh: $!";
        }
    }
    report( 'B-23', @fails );
    b24();

    if ( defined $opt{'m'} ) {
        my @fails = @why;
        my $mem = slurp( $opt{'m'} );
        if ( not defined $mem ) {
            push @fails, "cannot read $opt{'m'}";
        } elsif ( not @why ) {
            $mem =~ s/\e\[[0-9;]*m//g;    # ANSI colours
            push @fails, "no 'MEMORY AND BANK USAGE REPORT (CPC 6128)' header" if $mem !~ /MEMORY AND BANK USAGE REPORT \(CPC 6128\)/;
            foreach my $r ( [ 'code', sym( $main_map, '__CODE_head' ), '__CODE_head (main.map)' ],
                            [ 'databuf', cfg_num( $buffer ), 'BUILD_DATASET_BASE_ADDRESS (game_data.h) or memory_map.cpc-banked.banked_dataset_base' ],
                            [ 'jspdata', sym( $main_map, '_jsp_btt' ), '_jsp_btt (main.map)' ] ) {
                my ( $name, $want, $what ) = @$r;
                my @start = map { hex } $mem =~ /^\s*$name\s+\$([0-9a-fA-F]{4})\s+\$[0-9a-fA-F]{4}\s+\d+\s*$/mg;
                if ( @start != 1 ) {
                    push @fails, "expected one '$name' row, found " . scalar( @start );
                } elsif ( not defined $want ) {
                    push @fails, "$what not found";
                } elsif ( $start[0] != $want ) {
                    push @fails, "$name starts at " . hex4( $start[0] ) . ", $what is " . hex4( $want );
                }
            }
        }
        report( 'B-20', @fails );
    }
}

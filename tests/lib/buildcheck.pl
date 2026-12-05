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
# Checks: B-05, B-06, B-07, B-08 (128K only: B-05, B-08), B-22 (-u, 128K
# only), B-02 (-l).  Addresses and limits come from the map files, the
# generated files and etc/rage1-config.yml.  The only constants are the
# hardware ones: the 16K bank size and the 0xC000 paging window.
#
# The build directory (-d) is laid out like the repository after a build:
#   main.map, build/generated/..., engine/banked_code/banked_code.{bin,map},
#   engine/src/memory.c.lis

use strict;
use warnings;
use FindBin;
use File::Glob qw( :bsd_glob );    # glob() does not split paths on spaces
use Getopt::Std;
use YAML;

my $bank_size     = 16384;     # 16K memory bank (hardware)
my $bank_window   = 0xC000;    # paging window for banks 0-7 (hardware)

sub usage {
    print STDERR <<EOF;
usage: $0 [-d build_dir] [-c rage1-config.yml] [-e engine_dir] [-u] [-t tag]
          [-l build.log] [-a warnings.allow]
  -d  build output directory (default: .)
  -c  RAGE1 config (default: <repo>/etc/rage1-config.yml)
  -e  engine source directory (default: <repo>/engine)
  -u  tier U build: also run B-22 (test code below 0xC000, 128K)
  -t  append \@<tag> to every case ID (e.g. the game name)
  -l  also run B-02 on this build log
  -a  B-02 allowlist (default: <repo>/tests/build/warnings.allow)
EOF
    exit 2;
}

my %opt;
getopts( 'd:c:e:ut:l:a:', \%opt ) or usage();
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

if ( not defined $target or not defined $main_map or not defined $cfg ) {
    my $why = join( ', ',
        ( defined $target ? () : "no ZX target in $gen/features.h" ),
        ( defined $main_map ? () : "cannot read $dir/main.map" ),
        ( defined $cfg ? () : "cannot read $config" ) );
    report( $_, $why ) for qw( B-06 B-07 );
    b02() if defined $opt{'l'};
    exit 1;
}

# 128K: datasets and codesets placed in banks, from bank_bins.cfg
# ("<type> <bank_num> <path> <ids...>"); undef if it cannot be read
sub bank_ids {
    my $type = shift;
    open( my $fh, '<', "$gen/bank_bins.cfg" ) or return undef;
    my @ids;
    while ( my $line = <$fh> ) {
        next if $line =~ /^\s*(#|$)/;
        my ( $t, undef, undef, @n ) = split( ' ', $line );
        push @ids, @n if $t eq $type;
    }
    close $fh;
    return [ sort { $a <=> $b } @ids ];
}
my ( $datasets, $codesets ) = $target == 128 ? ( bank_ids( 'dataset' ), bank_ids( 'codeset' ) ) : ( [], [] );

my $int128 = $cfg->{'interrupts_128'};
# config values may be written in hex (0x...) or decimal, as loadertool.pl accepts
sub cfg_num { my $v = shift // 0; return $v =~ /^0x/i ? hex( $v ) : $v }
my $iv_table_128  = cfg_num( $int128->{'iv_table_addr'} );
my $base_code_128 = cfg_num( $int128->{'base_code_address'} );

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

        # datasets are decompressed by the engine at BANKED_DATASET_BASE_ADDRESS,
        # defined in engine source only (engine/include/rage1/dataset.h)
        my $ds_h = slurp( "$engine/include/rage1/dataset.h" ) // '';
        my ( $ds_base ) = $ds_h =~ /^\s*#define\s+BANKED_DATASET_BASE_ADDRESS\s+(0x[0-9a-fA-F]+)/m;
        if ( not defined $ds_base ) {
            push @fails, "BANKED_DATASET_BASE_ADDRESS not found in $engine/include/rage1/dataset.h";
        } elsif ( defined $datasets and not @$datasets ) {
            push @fails, "no datasets in bank_bins.cfg";
        } else {
            foreach my $n ( @{ $datasets // [] } ) {
                my $map = read_map( "$gen/datasets/dataset_$n.map" );
                if ( defined $map ) {
                    $check->( "dataset_$n.map _all_assets_dataset_$n", sym( $map, "_all_assets_dataset_$n" ), hex( $ds_base ) );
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

    # heap start and size as compiled: init_memory() calls
    # heap_init( MALLOC_HEAP_START, MALLOC_HEAP_SIZE ), a callee function,
    # so the size is pushed first, then the start
    my $lis = slurp( "$dir/engine/src/memory.c.lis" );
    my ( $heap_start, $heap_size );
    if ( defined $lis and $lis =~ /\s_init_memory:(.*?)\bcall\s+_heap_init_callee\b/s ) {
        my @ld = $1 =~ /\bld\s+hl\s*,\s*(0x[0-9a-fA-F]+)\s*$/mg;
        ( $heap_size, $heap_start ) = map { hex } @ld[ -2, -1 ] if @ld >= 2;
    }

    my $h = slurp( "$gen/game_data.h" ) // '';
    my ( $want_size ) = $h =~ /^\s*#define\s+BUILD_MAX_HEAP_SPRITE_USAGE\s+(\d+)/m;

    if ( not defined $heap_start ) {
        push @fails, "heap_init() arguments not found in $dir/engine/src/memory.c.lis";
    } else {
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

exit( $failed ? 1 : 0 );

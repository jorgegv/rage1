package BankTest;

# Helpers shared by the T-banktool-*, T-loader-* and T-bfgen-* tests
# (doc/testing/TEST-PLAN.md §5.3): run_tool runs a tool in a directory with
# an optional time limit; make_loader_tree/run_loadertool are described
# below; the rest is for banktool.
#
# banktool.pl reads engine/banked_code/banked_code.bin relative to its working
# directory, so every banktool run works in a fresh temporary tree:
#
#   <tmp>/engine/banked_code/banked_code.bin    bank 4 reserved content
#   <tmp>/ds/dataset_<N>.zx0                    datasets
#   <tmp>/cs/codeset_<N>.bin                    codesets
#   <tmp>/out/                                  output (-o out)
#
# with the command line of Makefile-128 ("-i ds -c cs -o out").  Every input
# file has its own pseudo-random content, so a binary placed at the wrong
# offset or in the wrong bank is visible in the bank bytes.
#
# The expected layout comes from the tool's contract: banks are 16 KB
# (banktool.pl header, Makefile-128 BANK_MAXSIZE); bank 4 starts with the
# RAGE1 banked code (doc/design/BANKED-FUNCTIONS.md, doc/design/MEMORY-MAP.md); codeset 0
# goes to bank 6 (codeset_valid_banks in etc/rage1-config.yml); datasets go to
# the banks listed in banktool.pl (1, 3, 7, 6, 4); dataset_info[] gives bank,
# size and offset from 0xC000 (engine/include/rage1/dataset.h) and is read by
# dataset_activate(), which decompresses from 0xC000 + offset in that bank;
# bank_bins.cfg is "<type> <bank_num> <path> <codesets/datasets>" (its own
# header line).

use strict;
use warnings;
use Exporter qw( import );
use File::Basename qw( dirname );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Cwd qw( abs_path );
use Time::HiRes qw( time sleep );

our @EXPORT_OK = qw( $ROOT run_tool slurp write_file make_bank_tree run_banktool layout_problems
    make_loader_tree run_loadertool bytes );

our $ROOT = abs_path( dirname( __FILE__ ) . "/../../.." );

use constant BANK_SIZE => 16384;
# On cpc-banked (cpc6128) the banks are 4 to 7: codeset N goes to bank 5 + N,
# and the datasets to 5, 6, 7 and then 4, after the banked code (#542).
my %dataset_banks = (
    'zx128' => { map { $_ => 1 } ( 1, 3, 7, 6, 4 ) },
    'cpc-banked' => { map { $_ => 1 } ( 5, 6, 7, 4 ) },
);
my %codeset_banks = ( 'zx128' => { 0 => 6 }, 'cpc-banked' => { 0 => 5, 1 => 6, 2 => 7 } );

# run_tool( cwd => $dir, cmd => [ ... ], env => { ... }, timeout => $secs ):
# runs the command in $dir (list form, no shell); returns { status, out, err,
# timed_out, secs }.  A run still going after $timeout seconds is killed.
sub run_tool {
    my %o = @_;
    my $out = File::Temp->new( TMPDIR => 1 );
    my $err = File::Temp->new( TMPDIR => 1 );
    my $t0 = time();
    my $pid = fork() // die "fork: $!";
    if ( $pid == 0 ) {
        chdir( $o{'cwd'} ) or die "chdir $o{cwd}: $!";
        open( STDOUT, '>', "$out" ) or die "$out: $!";
        open( STDERR, '>', "$err" ) or die "$err: $!";
        $ENV{ $_ } = $o{'env'}{ $_ } for keys %{ $o{'env'} || {} };
        exec( @{ $o{'cmd'} } ) or die "exec: $!";
    }
    my $timed_out = 0;
    if ( defined $o{'timeout'} ) {
        while ( waitpid( $pid, 1 ) == 0 ) {	# 1 = WNOHANG
            if ( time() - $t0 > $o{'timeout'} ) {
                kill( 'KILL', $pid );
                waitpid( $pid, 0 );
                $timed_out = 1;
                last;
            }
            sleep( 0.05 );
        }
    } else {
        waitpid( $pid, 0 );
    }
    return {
        status		=> ( $? & 127 ) ? 128 + ( $? & 127 ) : $? >> 8,	# killed: 128 + signal
        out		=> slurp( "$out" ),
        err		=> slurp( "$err" ),
        timed_out	=> $timed_out,
        secs		=> time() - $t0,
    };
}

sub slurp {
    my $f = shift;
    open( my $fh, '<', $f ) or die "$f: $!";
    binmode( $fh );
    local $/;
    my $data = <$fh>;
    close( $fh );
    return $data // '';
}

sub write_file {
    my ( $f, $data ) = @_;
    make_path( dirname( $f ) );
    open( my $fh, '>', $f ) or die "$f: $!";
    binmode( $fh );
    print $fh $data;
    close( $fh );
}

# deterministic pseudo-random bytes, different for each seed
sub bytes {
    my ( $seed, $n ) = @_;
    my $x = ( $seed * 2654435761 + 12345 ) & 0xffffffff;
    my $s = '';
    for ( 1 .. $n ) {
        $x = ( $x * 1103515245 + 12345 ) & 0x7fffffff;
        $s .= chr( ( $x >> 16 ) & 0xff );
    }
    return $s;
}

# make_bank_tree( banked_code => $size, datasets => { N => size }, codesets
# => { N => size } ): a temporary banktool tree; returns { dir, data => {
# "dataset N" => bytes, "codeset N" => bytes, banked_code => bytes } }
sub make_bank_tree {
    my %o = @_;
    my $dir = tempdir( 'banktool-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    make_path( "$dir/ds", "$dir/cs", "$dir/out" );
    my %data;
    $data{'banked_code'} = bytes( 1, $o{'banked_code'} );
    write_file( "$dir/engine/banked_code/banked_code.bin", $data{'banked_code'} );
    for my $n ( keys %{ $o{'datasets'} || {} } ) {
        $data{"dataset $n"} = bytes( 100 + $n, $o{'datasets'}{ $n } );
        write_file( "$dir/ds/dataset_$n.zx0", $data{"dataset $n"} );
    }
    for my $n ( keys %{ $o{'codesets'} || {} } ) {
        $data{"codeset $n"} = bytes( 200 + $n, $o{'codesets'}{ $n } );
        write_file( "$dir/cs/codeset_$n.bin", $data{"codeset $n"} );
    }
    return { dir => $dir, data => \%data };
}

# run_banktool( $tree, env => { ... }, timeout => $secs, banktool => path,
# platform => <-p> ): runs banktool.pl (or the given script) like Makefile-128
# in the tree (with -p <platform> if given);
# returns run_tool's result plus info (the dataset_info entries, [ { bank,
# size, offset } ] by dataset number), cfg (the bank_bins.cfg text) and banks
# ({ N => bytes of out/bank_N.bin })
sub run_banktool {
    my ( $tree, %o ) = @_;
    my $dir = $tree->{'dir'};
    my $res = run_tool( cwd => $dir, env => $o{'env'}, timeout => $o{'timeout'},
        cmd => [ $^X, $o{'banktool'} // "$ROOT/tools/banktool.pl", '-i', 'ds', '-c', 'cs', '-o', 'out',
                 ( defined( $o{'platform'} ) ? ( '-p', $o{'platform'} ) : () ) ] );
    $res->{'banks'} = {};
    opendir( my $dh, "$dir/out" ) or die "$dir/out: $!";
    for my $f ( readdir( $dh ) ) {
        $res->{'banks'}{ $1 } = slurp( "$dir/out/$f" ) if $f =~ /^bank_(\d+)\.bin$/;
    }
    closedir( $dh );
    $res->{'cfg'} = -f "$dir/out/bank_bins.cfg" ? slurp( "$dir/out/bank_bins.cfg" ) : undef;
    if ( -f "$dir/out/dataset_info.asm" ) {
        # ";; dataset N" then "db <bank>", "dw <size>", "dw <offset>"
        my @info;
        my $cur;
        for my $line ( split( /\n/, slurp( "$dir/out/dataset_info.asm" ) ) ) {
            if ( $line =~ /^\s*;;\s*dataset\s+(\d+)\s*$/ ) {
                $cur = $info[ $1 ] = { vals => [] };
            } elsif ( $cur and $line =~ /^\s*d([bw])\s+(\S+)/ ) {
                push @{ $cur->{'vals'} }, [ $1, $2 ];
            }
        }
        for my $e ( grep { defined } @info ) {
            my @v = @{ delete $e->{'vals'} };
            if ( @v == 3 and $v[0][0] eq 'b' and $v[1][0] eq 'w' and $v[2][0] eq 'w' ) {
                @$e{ qw( bank size offset ) } = map { $_->[1] =~ /^\d+$/ ? $_->[1] + 0 : $_->[1] } @v;
            } else {
                $e->{'malformed'} = 1;
            }
        }
        $res->{'info'} = \@info;
    }
    return $res;
}

# layout_problems( $tree, $res, datasets => [ N... ], codesets => [ N... ],
# platform => <-p> ): every violated layout property of a banktool run, as a
# list of messages (empty: the layout is good).  datasets/codesets: the input
# numbers.
sub layout_problems {
    my ( $tree, $res, %o ) = @_;
    my @p;
    my $data = $tree->{'data'};
    my $banks = $res->{'banks'};
    my %dataset_banks = %{ $dataset_banks{ $o{'platform'} // 'zx128' } };
    my %codeset_bank = %{ $codeset_banks{ $o{'platform'} // 'zx128' } };
    my %regions;	# bank => [ [ start, end, what ] ]

    return ( 'no dataset_info.asm' ) if not $res->{'info'};
    return ( 'no bank_bins.cfg' ) if not defined $res->{'cfg'};

    for my $bk ( sort keys %$banks ) {
        push @p, "bank_$bk.bin: bank $bk is not a dataset/codeset/banked-code bank" if not $dataset_banks{ $bk };
        push @p, sprintf( "bank_%d.bin: %d bytes > %d", $bk, length( $banks->{ $bk } ), BANK_SIZE )
            if length( $banks->{ $bk } ) > BANK_SIZE;
    }

    # place: checks that $what's bytes are at $off in bank $bk and records the region
    my $place = sub {
        my ( $what, $bk, $off ) = @_;
        my $bytes = $data->{ $what };
        if ( not defined $banks->{ $bk } ) {
            push @p, "$what: bank $bk has no bank_$bk.bin";
            return;
        }
        if ( substr( $banks->{ $bk }, $off, length( $bytes ) ) ne $bytes ) {
            push @p, "$what: bytes at offset $off of bank_$bk.bin differ from the input";
        }
        push @{ $regions{ $bk } }, [ $off, $off + length( $bytes ), $what ];
    };

    $place->( 'banked_code', 4, 0 );
    for my $n ( @{ $o{'codesets'} || [] } ) {
        $place->( "codeset $n", $codeset_bank{ $n } // 'undefined', 0 );
    }

    my $info = $res->{'info'};
    # one entry per dataset number up to the highest (the engine indexes the table by number)
    my $entries = 1 + ( sort { $b <=> $a } -1, @{ $o{'datasets'} || [] } )[0];
    push @p, sprintf( "dataset_info has %d entries, expected %d", scalar( @$info ), $entries )
        if scalar( @$info ) != $entries;
    for my $n ( @{ $o{'datasets'} || [] } ) {
        my $e = $info->[ $n ];
        if ( not $e or $e->{'malformed'} ) {
            push @p, "dataset $n: no well-formed dataset_info entry";
            next;
        }
        push @p, "dataset $n: dataset_info size $e->{size}, file size " . length( $data->{"dataset $n"} )
            if $e->{'size'} ne length( $data->{"dataset $n"} );
        if ( not $dataset_banks{ $e->{'bank'} } ) {
            push @p, "dataset $n: bank $e->{bank} is not a dataset bank";
            next;
        }
        $place->( "dataset $n", $e->{'bank'}, $e->{'offset'} );
    }

    # regions of a bank do not overlap and cover the whole bank binary
    for my $bk ( sort keys %regions ) {
        my @r = sort { $a->[0] <=> $b->[0] } @{ $regions{ $bk } };
        for my $i ( 1 .. $#r ) {
            push @p, "bank $bk: $r[$i-1][2] [$r[$i-1][0],$r[$i-1][1]) overlaps $r[$i][2] [$r[$i][0],$r[$i][1])"
                if $r[$i][0] < $r[$i-1][1];
        }
        my $end = 0;
        $end < $_->[1] and $end = $_->[1] for @r;
        push @p, "bank $bk: binaries end at $end but bank_$bk.bin has " . length( $banks->{ $bk } ) . " bytes"
            if defined $banks->{ $bk } and $end != length( $banks->{ $bk } );
    }
    for my $bk ( sort keys %$banks ) {
        push @p, "bank_$bk.bin holds no binary" if not $regions{ $bk };
    }

    # bank_bins.cfg lists every dataset and codeset in the bank that holds it, once
    my ( %cfg, %seen );
    my @lines = split( /\n/, $res->{'cfg'} );
    push @p, 'bank_bins.cfg: no header line' if not @lines or $lines[0] !~ /^#/;
    for my $line ( grep { !/^#/ } @lines ) {
        my ( $type, $bk, $path, @nums ) = split( ' ', $line );
        if ( not defined $path or $type !~ /^(dataset|codeset)$/ or $bk !~ /^\d+$/ or not @nums ) {
            push @p, "bank_bins.cfg: malformed line '$line'";
            next;
        }
        push @p, "bank_bins.cfg: path $path for bank $bk" if $path ne "out/bank_$bk.bin";
        for my $n ( @nums ) {
            push @p, "bank_bins.cfg: $type $n listed twice" if $seen{"$type $n"}++;
            $cfg{"$type $n"} = $bk;
        }
    }
    for my $n ( @{ $o{'datasets'} || [] } ) {
        my $want = $info->[ $n ] ? $info->[ $n ]{'bank'} // '?' : '?';
        my $got = $cfg{"dataset $n"} // 'none';
        push @p, "bank_bins.cfg: dataset $n in bank $got, dataset_info says $want" if $got ne $want;
    }
    for my $n ( @{ $o{'codesets'} || [] } ) {
        my $got = $cfg{"codeset $n"} // 'none';
        push @p, "bank_bins.cfg: codeset $n in bank $got, expected $codeset_bank{ $n }" if $got ne ( $codeset_bank{ $n } // '?' );
    }
    my %known = map { ( "dataset $_" => 1 ) } @{ $o{'datasets'} || [] };
    $known{"codeset $_"} = 1 for @{ $o{'codesets'} || [] };
    push @p, map { "bank_bins.cfg: lists $_, which is not an input" } sort grep { !$known{ $_ } } keys %cfg;
    return @p;
}

# make_loader_tree( target => 48|128, banks => { N => size }, main => $size,
# subs => [ { name, size, zsize, load, org, run, compress } ],
# gdata_target => 48|128 ): a temporary
# tree for loadertool.pl, laid out as it reads it from its working directory
# (Makefile-128/-48 "-i build/generated -o build/generated/asmloader"):
#
#   <tmp>/build/game_data/game_config/Game.gdata   ZX_TARGET, SINGLE_USE_BLOBs
#   <tmp>/main_CODE.bin                            main binary
#   <tmp>/build/generated/bank_N.bin, sub_<name>.bin[.zx0]
#
# The gdata's ZX_TARGET is gdata_target if given, else target (a forced build
# runs loadertool with a target the gdata does not declare).
# load/org/run are written to the SINGLE_USE_BLOB line as given (strings, so
# a case can use decimal, 0x or $ notation); org/run/compress only if
# defined.  A commented-out SINGLE_USE_BLOB line is added: it must be ignored.
sub make_loader_tree {
    my %o = @_;
    my $dir = tempdir( 'loadertool-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    my $gen = "$dir/build/generated";
    make_path( "$gen/asmloader" );
    my $gdata = "BEGIN_GAME_CONFIG\n\tNAME\tTest\n\tZX_TARGET\t" . ( $o{'gdata_target'} // $o{'target'} ) . "\n"
        . "//\tSINGLE_USE_BLOB\tNAME=ghost LOAD_ADDRESS=0x6000\n";
    for my $s ( @{ $o{'subs'} || [] } ) {
        $gdata .= "\tSINGLE_USE_BLOB\tNAME=$s->{name} LOAD_ADDRESS=$s->{load}";
        $gdata .= " ORG_ADDRESS=$s->{org}" if defined $s->{'org'};
        $gdata .= " RUN_ADDRESS=$s->{run}" if defined $s->{'run'};
        $gdata .= " COMPRESS=$s->{compress}" if defined $s->{'compress'};
        $gdata .= "\n";
        write_file( "$gen/sub_$s->{name}.bin", bytes( 300, $s->{'size'} ) );
        write_file( "$gen/sub_$s->{name}.bin.zx0", bytes( 301, $s->{'zsize'} ) ) if $s->{'compress'};
    }
    $gdata .= "END_GAME_CONFIG\n";
    write_file( "$dir/build/game_data/game_config/Game.gdata", $gdata );
    write_file( "$dir/main_CODE.bin", bytes( 2, $o{'main'} ) );
    write_file( "$gen/bank_$_.bin", bytes( 400 + $_, $o{'banks'}{ $_ } ) ) for keys %{ $o{'banks'} || {} };
    return $dir;
}

# run_loadertool( $dir, $target ): runs loadertool.pl like the Makefiles
# (Makefile-<target> passes -t <target>; no -t if $target is undef); returns
# run_tool's result plus asm (the text of asmloader.asm, or undef)
sub run_loadertool {
    my ( $dir, $target ) = @_;
    my $res = run_tool( cwd => $dir,
        cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-i', 'build/generated', '-o', 'build/generated/asmloader',
            ( defined $target ? ( '-t', $target ) : () ) ] );
    my $asm = "$dir/build/generated/asmloader/asmloader.asm";
    $res->{'asm'} = -f $asm ? slurp( $asm ) : undef;
    return $res;
}

1;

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
use Data::Dumper;
use Getopt::Long qw( :config bundling no_ignore_case pass_through );
use Getopt::Std;

use FindBin;
use lib "$FindBin::Bin/../lib";

require RAGE::Config;
use RAGE::DSK qw( dsk_image DSK_TRACKS DSK_SECTORS DSK_SECTOR_SIZE );

# T1-10: file-level CLI option for --platform <zx48|zx128|cpc-flat>. Declared
# here so subs (get_zx_target etc.) can read it. Parsed in main below.
# T2-5: extends accepted values to include cpc-flat.
our $opt_platform;

# filenames are relative to the GENERATED dir, normally 'build/generated'

my $basic_loader_name	= 'loader.bas';
my $asm_loader_name	= 'asmloader.asm';
my $game_config_name	= 'build/game_data/game_config/Game.gdata';
my $main_bin_filename	= 'main_CODE.bin';

my $cfg = rage1_get_config();

my $loader_org_48	= 0x5E00;
my $loader_org_128	= 0x8000;

# cpc-flat SUBs (#364): the BASIC loader and the list of SUB files for the
# disc, in the output dir; the RAM a SUB may use, [low, high), up to HIMEM
# (0xA67B on a CPC with AMSDOS) included.  The low end: BASIC needs its
# loader program (from 0x0170) and a file buffer of about 4K below the
# MEMORY the loader sets, or LOAD stops with "Memory full".  Measured on an
# emulated 464 with a one-SUB loader (#364): a SUB at 0x1100 fails, one at
# 0x1200 boots; 0x1400 leaves 512 bytes for longer loaders (about 30 bytes
# per SUB)
my $cpc_flat_basic_loader_name	= 'loader.bas';
# cpc-flat SUBs on tape (#435): the same loader for the tape, GAME on
# game-cpc464.cdt
my $cpc_flat_tape_loader_name	= 'loader-tape.bas';
my $cpc_flat_sub_list_name	= 'subs.txt';
my $cpc_flat_sub_low		= 0x1400;
my $cpc_flat_sub_high		= 0xA67C;

# cpc-banked SUBs (#422): the boot stage (engine/loader-cpc-banked/boot.asm)
# loads them with AMSDOS after the bank files, switches the firmware off and
# runs them before it unpacks the program, from the code loadertool writes
# to <out>/boot_subs.inc; the SUB files of the disc are listed in
# <out>/subs.txt, "<name> <load address> <file on the disc> <binary>" per
# SUB.  The boot stage's stack grows down from boot_org (the RAM below it
# holds nothing else at boot) and its code is from boot_org to the payload,
# the program packed (main.bin.zx0, in the input dir, #515), which it
# unpacks to 0x8000 after the SUBs; AMSDOS cannot load
# over its own RAM, from load_limit to 0xC000 (memory_map.cpc-banked of
# etc/rage1-config.yml for both)
my $cpc_banked_boot_subs_name	= 'boot_subs.inc';
my $cpc_banked_sub_list_name	= 'subs.txt';
my $cpc_banked_main_bin		= 'main.bin.zx0';

# stack bytes the loader needs below the main start, where it sets SP
# (#275, #273).  The loader runs with interrupts disabled from its first
# instruction to its jump to main, and its tape loads do not return through
# the ROM's SA/LD-RET, which enables them (#297), so no ROM ISR runs on this
# stack, only the loader's own call frames (ROM addresses of the 48K ROM,
# the same in the 128K ROM 1):
#
# - a tape load: 2 (call LD_BYTES, the loader's routine, which jumps into
#   the ROM at 0x0562) + 2 (call LD-EDGE-2 0x05E3, from LD-8-BITS 0x05CA or
#   from 0x057B/0x0582) + 2 (its call LD-EDGE-1 0x05E7) = 6 bytes;
# - a decompression: 2 (call dzx0_standard) + 2 (the pushed offset) + 2
#   (the call to dzx0s_elias, or the pushed HL in dzx0s_copy) = 6 bytes;
# - a bank switch or a swap: 2 (call bswitch, call memswap).
#
# 48K and 128K: 6.  (A SUB's own calls use the room left below that.)
# The disc by tracks (vtdsk) has its stack below the loader, at 0x8000: a load
# takes 28 bytes of it (call LD_BYTES, the driver's own calls and registers), and
# a SUB has $vtdsk_stack - 2, more than the tape loader leaves to a game with
# several SUBs (83 bytes in sub_bufs_128).
my $loader_stack_48	= 6;
my $loader_stack_128	= 6;
my $vtdsk_stack		= 96;

# auxiliary functions

# bank binaries are files under build/generated/ with names bank_N.bin
sub gather_bank_binaries {
    my ( $dir ) = @_;
    my %binaries;

    opendir BINDIR, $dir or
        die "** Error: could not open directory $dir for reading\n";
    foreach my $bin ( grep { /^bank_.*\.bin/ } readdir BINDIR ) {
        $bin =~ m/^bank_(.*)\.bin/;
        $binaries{ $1 } = {
                'name'	=> $bin,
                'size'	=> ( stat( "$dir/$bin" ) )[7],
                'dir'	=> $dir,
        };
    }
    close BINDIR;
    return \%binaries;
}

sub optional_hex_decode {
    my $value = shift;
    if ( $value =~ m/^0x[0-9a-f]+$/i ) {
        return hex( $value );
    }
    if ( $value =~ m/^\$([0-9a-f]+)$/i ) {
        return hex( $1 );
    }
    return $value;
}

# sub binaries are files under build/generated/ with names sub_<name>.bin
sub gather_sub_binaries {
    my ( $dir ) = @_;
    my %binaries;

    opendir BINDIR, $dir or
        die "** Error: could not open directory $dir for reading\n";
    foreach my $bin ( grep { /^sub_.*\.bin$/ } readdir BINDIR ) {
        $bin =~ m/^sub_(.*)\.bin/;
        $binaries{ $1 }{'name'}	= $bin;
        $binaries{ $1 }{'size'}	= ( stat( "$dir/$bin" ) )[7];
        $binaries{ $1 }{'dir'}	= $dir;
    }
    close BINDIR;

    opendir BINDIR, $dir or
        die "** Error: could not open directory $dir for reading\n";
    foreach my $bin ( grep { /^sub_.*\.bin\.zx0$/ } readdir BINDIR ) {
        $bin =~ m/^sub_(.*)\.bin.zx0/;
        $binaries{ $1 }{'compressed_name'}	= $bin;
        $binaries{ $1 }{'compressed_size'}	= ( stat( "$dir/$bin" ) )[7];
        $binaries{ $1 }{'dir'} 			= $dir;
    }
    close BINDIR;

    my $order = 0;
    open GAME_CONFIG, $game_config_name or
        die "** Error: could not open $game_config_name for reading\n";
    while ( my $line = <GAME_CONFIG> ) {
        chomp( $line );
        $line =~ s/^\s*//g;         # remove leading blanks
        $line =~ s/\/\/.*$//g;      # remove comments (//...)
        $line =~ s/\s*$//g;         # remove trailing blanks
        next if $line eq '';                # ignore blank lines
        if ( $line =~ /^SINGLE_USE_BLOB\s+(\w.*)$/ ) {
            # ARG1=val1 ARG2=va2 ARG3=val3...
            my $args = $1;
            my $item = {
                map { my ($k,$v) = split( /=/, $_, 2 ); lc($k), $v }
                split( /\s+/, $args )
            };
            my $org_address = $item->{'org_address'} || $item->{'load_address'};
            my $run_address = $item->{'run_address'} || $org_address;
            $binaries{ $item->{'name'} }{'load_address'} = optional_hex_decode( $item->{'load_address'} );
            $binaries{ $item->{'name'} }{'org_address'} = optional_hex_decode( $org_address );
            $binaries{ $item->{'name'} }{'run_address'} = optional_hex_decode( $run_address );
            $binaries{ $item->{'name'} }{'order'} = $order;
            $binaries{ $item->{'name'} }{'compress'} = $item->{'compress'} || 0;
            $order++;
        }
    }

    return \%binaries;
}

# do some sanity checks on the SUB binaries
sub sanity_check_sub_binaries {
    my $bins = shift;

    # check that SUBs do not overlap when loading
    # ranges are half-open, [start, start + size): touching ranges do not
    # overlap
    my $errors;
    foreach my $sub_name ( keys %$bins ) {
        my $sub = $bins->{ $sub_name };
        foreach my $another_sub_name ( keys %$bins ) {
            next if $sub_name eq $another_sub_name;
            my $another_sub = $bins->{ $another_sub_name };
            if ( ( $sub->{'load_address'} >= $another_sub->{'load_address'} ) and 
                ( $sub->{'load_address'} < $another_sub->{'load_address'} + ( $another_sub->{'compress'} ? $another_sub->{'compressed_size'} : $another_sub->{'size'} ) ) ) {
                warn "SINGLE_USE_BLOB: SUB '$sub_name' LOAD_ADDRESS overlaps with SUB '$another_sub_name'\n";
                $errors++;
            }
        }
    }

    # check that compressed SUBs do not decompress over other SUBs before those others have been run
    # it only matters if the compressed one is run before the other.  All
    # SUBs are loaded before any is run, so at decompression time a later SUB
    # is still at its LOAD_ADDRESS (as loaded: compressed or not); a swapped
    # one is only moved to its ORG_ADDRESS (and back) when it runs
    foreach my $sub_name ( keys %$bins ) {
        my $sub = $bins->{ $sub_name };
        next if not $sub->{'compress'};		# ignore uncompressed SUBs
        foreach my $another_sub_name ( keys %$bins ) {
            next if $sub_name eq $another_sub_name;
            my $another_sub = $bins->{ $another_sub_name };
            if ( ( $sub->{'org_address'} + $sub->{'size'} > $another_sub->{'load_address'} ) and
                ( $sub->{'org_address'} < $another_sub->{'load_address'} + ( $another_sub->{'compress'} ? $another_sub->{'compressed_size'} : $another_sub->{'size'} ) ) and
                ( $sub->{'order'} < $another_sub->{'order'} ) ) {
                warn "SINGLE_USE_BLOB: SUB '$sub_name' decompressed range overlaps with SUB '$another_sub_name' when decompressing\n";
                $errors++;
            }
        }
    }

    # check that SUBs do not overwrite the loader or the main binary.  The
    # loader runs from its ORG and loads the main binary right after itself
    # (so the loader, and the stack it sets at main start, fit in [loader
    # ORG, main start)), then loads all the
    # SUBs and runs them before jumping to main: a SUB must not be loaded or
    # decompressed over the loader or the main binary.  A swapped SUB is
    # moved to its ORG range only while it runs: that range must not hit the
    # running loader, but it may cover the main binary, which the swap back
    # restores.  (ZX targets: cpc-flat is checked below)
    my $is_zx = ( get_zx_target() eq '48' or get_zx_target() eq '128' );
    my $loader_start = ( get_zx_target() eq '48' ? $loader_org_48 : $loader_org_128 );
    my $main_start = $is_zx ? get_main_code_start() : 0;
    my $main_end = $is_zx ? $main_start + get_main_bin_size() : 0;
    foreach my $sub_name ( $is_zx ? keys %$bins : () ) {
        my $sub = $bins->{ $sub_name };
        my $load_end = $sub->{'load_address'} + ( $sub->{'compress'} ? $sub->{'compressed_size'} : $sub->{'size'} );
        my $org_end = $sub->{'org_address'} + $sub->{'size'};
        if ( ( $sub->{'load_address'} < $main_start and $load_end > $loader_start ) or
            ( $sub->{'org_address'} < $main_start and $org_end > $loader_start ) ) {
            warn sprintf( "SINGLE_USE_BLOB: SUB '%s' overlaps with the loader at 0x%04X-0x%04X\n", $sub_name, $loader_start, $main_start - 1 );
            $errors++;
        }
        if ( ( $sub->{'load_address'} < $main_end and $load_end > $main_start ) or
            ( $sub->{'compress'} and $sub->{'org_address'} < $main_end and $org_end > $main_start ) ) {
            warn sprintf( "SINGLE_USE_BLOB: SUB '%s' overlaps with the main binary at 0x%04X-0x%04X\n", $sub_name, $main_start, $main_end - 1 );
            $errors++;
        }
    }

    # cpc-flat (#364): the BASIC loader (engine/loader-cpc-flat/loader.bas.in)
    # loads every SUB, runs them, then RUNs the main binary, which is loaded
    # over them: a SUB may use any RAM BASIC leaves free, above the loader
    # and below HIMEM, and it runs where it is loaded
    if ( get_zx_target() eq 'cpc-flat' ) {
        foreach my $sub_name ( sort keys %$bins ) {
            my $sub = $bins->{ $sub_name };
            my $end = $sub->{'load_address'} + $sub->{'size'};
            if ( $sub->{'compress'} ) {
                warn "SINGLE_USE_BLOB: SUB '$sub_name': COMPRESS=1 is not supported on the CPC\n";
                $errors++;
            }
            if ( $sub->{'org_address'} != $sub->{'load_address'} ) {
                warn "SINGLE_USE_BLOB: SUB '$sub_name': ORG_ADDRESS must be LOAD_ADDRESS on the CPC (a SUB runs where it is loaded)\n";
                $errors++;
            }
            if ( $sub->{'run_address'} < $sub->{'load_address'} or $sub->{'run_address'} >= $end ) {
                warn sprintf( "SINGLE_USE_BLOB: SUB '%s': RUN_ADDRESS 0x%04X is outside the SUB at 0x%04X-0x%04X\n",
                    $sub_name, $sub->{'run_address'}, $sub->{'load_address'}, $end - 1 );
                $errors++;
            }
            if ( $sub->{'load_address'} < $cpc_flat_sub_low or $end > $cpc_flat_sub_high ) {
                warn sprintf( "SINGLE_USE_BLOB: SUB '%s' at 0x%04X-0x%04X is outside the RAM free for SUBs on the CPC, 0x%04X-0x%04X\n",
                    $sub_name, $sub->{'load_address'}, $end - 1, $cpc_flat_sub_low, $cpc_flat_sub_high - 1 );
                $errors++;
            }
        }
    }

    # cpc-banked (#422): AMSDOS loads every SUB while the firmware runs, so
    # it cannot load one over its own RAM (load_limit to 0xC000); the boot
    # stage runs them after the firmware is off, so a SUB may run there.
    # Nothing goes below boot_org: the restart vectors and the boot stage's
    # stack.  Against the boot stage and its payload: check_cpc_banked_layout
    # (-c), once the boot stage is assembled
    if ( get_zx_target() eq 'cpc-banked' ) {
        my ( $boot_org, $load_limit ) = cpc_banked_boot_org_and_load_limit();
        foreach my $sub_name ( sort keys %$bins ) {
            my $sub = $bins->{ $sub_name };
            my $load_end = $sub->{'load_address'} + ( $sub->{'compress'} ? $sub->{'compressed_size'} : $sub->{'size'} );
            my $org_end = $sub->{'org_address'} + $sub->{'size'};
            if ( $sub->{'run_address'} < $sub->{'org_address'} or $sub->{'run_address'} >= $org_end ) {
                warn sprintf( "SINGLE_USE_BLOB: SUB '%s': RUN_ADDRESS 0x%04X is outside the SUB at 0x%04X-0x%04X\n",
                    $sub_name, $sub->{'run_address'}, $sub->{'org_address'}, $org_end - 1 );
                $errors++;
            }
            foreach my $range ( [ 'loaded', $sub->{'load_address'}, $load_end ], [ 'run', $sub->{'org_address'}, $org_end ] ) {
                my ( $what, $start, $end ) = @$range;
                if ( $start < $boot_org or $end > 0x10000 ) {
                    warn sprintf( "SINGLE_USE_BLOB: SUB '%s' %s at 0x%04X-0x%04X is outside the RAM free for SUBs on the CPC 6128, 0x%04X-0xFFFF\n",
                        $sub_name, $what, $start, $end - 1, $boot_org );
                    $errors++;
                }
            }
            if ( $sub->{'load_address'} < 0xC000 and $load_end > $load_limit ) {
                warn sprintf( "SINGLE_USE_BLOB: SUB '%s' loaded at 0x%04X-0x%04X overlaps the RAM of AMSDOS and the firmware at 0x%04X-0xBFFF\n",
                    $sub_name, $sub->{'load_address'}, $load_end - 1, $load_limit );
                $errors++;
            }
        }
    }

    # return
    return ( $errors ? undef : 1 );
}

# cpc-banked (#422): boot_org and load_limit of memory_map.cpc-banked
sub cpc_banked_boot_org_and_load_limit {
    my $mm = $cfg->{'memory_map'}{'cpc-banked'} // {};
    defined( $mm->{ $_ } ) or
        die "** Error: loadertool.pl: memory_map.cpc-banked.$_ missing from rage1-config.yml\n"
        for qw( boot_org load_limit );
    return ( _num( $mm->{'boot_org'} ), _num( $mm->{'load_limit'} ) );
}

# cpc-banked (#422): the SUBs against the assembled boot stage, the disc
# file GAME: AMSDOS loads it from boot_org to its end, the boot stage's code
# first, then its payload, the packed program (main.bin.zx0).  The SUBs are
# loaded after it, and run before the payload is unpacked: no SUB may be loaded
# over GAME, or run or decompressed over it; a swapped one (ORG_ADDRESS
# other than LOAD_ADDRESS, not compressed) may run over the payload, which
# the swap back restores, but not over the boot stage's code
sub check_cpc_banked_layout {
    my ( $bins, $boot_bin, $indir ) = @_;
    my $boot_size = ( stat( $boot_bin ) )[7];
    defined( $boot_size ) or
        die "** Error: could not stat $boot_bin\n";
    my $main_size = ( stat( "$indir/$cpc_banked_main_bin" ) )[7];
    defined( $main_size ) or
        die "** Error: could not stat $indir/$cpc_banked_main_bin\n";
    my ( $boot_org ) = cpc_banked_boot_org_and_load_limit();
    my $game_end = $boot_org + $boot_size;
    my $payload_start = $game_end - $main_size;
    my $errors;
    foreach my $sub_name ( sort keys %$bins ) {
        my $sub = $bins->{ $sub_name };
        my $load_end = $sub->{'load_address'} + ( $sub->{'compress'} ? $sub->{'compressed_size'} : $sub->{'size'} );
        my $org_end = $sub->{'org_address'} + $sub->{'size'};
        my $swapped = ( not $sub->{'compress'} and $sub->{'org_address'} != $sub->{'load_address'} );
        if ( $sub->{'load_address'} < $game_end and $load_end > $boot_org ) {
            warn sprintf( "SINGLE_USE_BLOB: SUB '%s' loaded at 0x%04X-0x%04X overlaps the boot stage GAME at 0x%04X-0x%04X\n",
                $sub_name, $sub->{'load_address'}, $load_end - 1, $boot_org, $game_end - 1 );
            $errors++;
        }
        # a plain SUB runs where it is loaded: checked above
        next if ( not $sub->{'compress'} and not $swapped );
        my $limit = ( $swapped ? $payload_start : $game_end );
        if ( $sub->{'org_address'} < $limit and $org_end > $boot_org ) {
            warn sprintf( "SINGLE_USE_BLOB: SUB '%s' run at 0x%04X-0x%04X overlaps the boot stage %s at 0x%04X-0x%04X\n",
                $sub_name, $sub->{'org_address'}, $org_end - 1, ( $swapped ? 'code' : 'GAME' ), $boot_org, $limit - 1 );
            $errors++;
        }
    }
    $errors and
        die "** Error: some SUB consistency checks failed\n";
    return 1;
}

# cpc-flat (#364): the BASIC loader GAME and the list of SUB files for the
# disc.  The SUBs are written to the disc as SUB<n>.BIN, n their order in
# GAME_CONFIG; Makefile-cpc-flat reads the list, one line per SUB:
# "<SUB name> <load address> <file on the disc>".  The tape (#435) gets
# the same loader with each file name after a '!', which turns BASIC's
# cassette messages off for that LOAD or RUN: without it every file asks
# for PLAY and a key (a CALL &BC6B,1, CAS NOISY, before them did not
# help, #380), and MAIN without the '.' that AMSDOS needs for a name
# without an extension, as the tape names it
sub generate_cpc_flat_basic_loader {
    my ( $sub_bins, $outdir ) = @_;
    my @names = sort { $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'} } keys %$sub_bins;
    my ( $low ) = sort { $a <=> $b } map { $sub_bins->{ $_ }{'load_address'} } @names;
    my $list = '';
    foreach my $name ( @names ) {
        $list .= sprintf( "%s 0x%04x SUB%d.BIN\n", $name, $sub_bins->{ $name }{'load_address'}, $sub_bins->{ $name }{'order'} );
    }
    foreach my $media ( [ $cpc_flat_basic_loader_name, '', 'MAIN.' ], [ $cpc_flat_tape_loader_name, '!', '!MAIN' ] ) {
        my ( $bas_name, $quiet, $main_file ) = @$media;
        my ( $loads, $calls ) = ( '', '' );
        foreach my $name ( @names ) {
            my $sub = $sub_bins->{ $name };
            my %subst = ( SUB_FILE => "${quiet}SUB$sub->{'order'}.BIN", SUB_LOAD => sprintf( '&%04X', $sub->{'load_address'} ),
                SUB_RUN => sprintf( '&%04X', $sub->{'run_address'} ) );
            $loads .= _apply_substitutions( _slurp( _template_path( 'cpc-flat', 'loader.sub-load.snippet.bas.in' ) ), \%subst );
            $calls .= _apply_substitutions( _slurp( _template_path( 'cpc-flat', 'loader.sub-run.snippet.bas.in' ) ), \%subst );
        }
        my $tmpl = _apply_substitutions( _slurp( _template_path( 'cpc-flat', 'loader.bas.in' ) ), {
            SUB_MEMORY	=> sprintf( '&%04X', $low - 1 ),
            SUB_LOADS	=> $loads,
            SUB_RUNS	=> $calls,
            MAIN_FILE	=> $main_file,
        } );
        if ( $tmpl =~ /\@\@(\w+)\@\@/ ) {
            die "** Error: loadertool.pl: the cpc-flat BASIC loader template references an unknown placeholder '\@\@$1\@\@'\n";
        }
        # template lines starting with ';' are comments; the others are numbered
        # 10, 20...  Locomotive BASIC reads a file without an AMSDOS header as
        # an ASCII program: CR LF line ends, Ctrl-Z at the end
        my $n = 0;
        my $bas = join( '', map { $n += 10; "$n $_\r\n" } grep { !/^;/ and /\S/ } split( /\n/, $tmpl ) ) . "\x1a";
        my $bas_file = "$outdir/$bas_name";
        open my $fh, '>:raw', $bas_file
            or die "\n** Error: could not open $bas_file for writing\n";
        print $fh $bas;
        close $fh;
    }
    my $list_file = "$outdir/$cpc_flat_sub_list_name";
    open my $fh, '>', $list_file
        or die "\n** Error: could not open $list_file for writing\n";
    print $fh $list;
    close $fh;
}

# cpc-banked (#422): the SUB code of the boot stage, <out>/boot_subs.inc
# (engine/loader-cpc-banked/boot.subs.asm.in), which boot.asm includes when
# the game has SUBs: boot_load_subs loads each SUB file SUB<n>.BIN (n its
# order in GAME_CONFIG) at its LOAD_ADDRESS with AMSDOS, after the bank
# files; boot_run_subs runs them in GAME_CONFIG order once the firmware is
# off, as the ZX 128 loader does (the same swap, decompression and call
# snippets, engine/loader-zx128), and gives the gate array back mode 1 with
# both ROMs off and RAM configuration 0xC0 after each.  And the list of SUB
# files for Makefile-cpc-banked, one line per SUB:
# "<SUB name> <load address> <file on the disc> <binary in the input dir>"
# (the binary is the compressed one for a SUB with COMPRESS=1)
sub generate_cpc_banked_boot_subs {
    my ( $sub_bins, $outdir ) = @_;
    my @names = sort { $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'} } keys %$sub_bins;
    my $snip_load	= _slurp( _template_path( 'cpc-banked', 'boot.sub-load.snippet.asm.in' ) );
    my $snip_restore	= _slurp( _template_path( 'cpc-banked', 'boot.sub-restore.snippet.asm.in' ) );
    my $snip_file	= _slurp( _template_path( 'cpc-banked', 'boot.sub-file.snippet.asm.in' ) );
    my $snip_direct	= _slurp( _template_path( '128', 'asmloader.sub-run-direct.snippet.asm.in' ) );
    my $snip_swap	= _slurp( _template_path( '128', 'asmloader.sub-run-swap.snippet.asm.in' ) );
    my $snip_unswap	= _slurp( _template_path( '128', 'asmloader.sub-run-unswap.snippet.asm.in' ) );
    my $snip_decompress	= _slurp( _template_path( '128', 'asmloader.sub-run-decompress.snippet.asm.in' ) );
    my ( $loads, $runs, $files, $list ) = ( '', '', '', '' );
    my $swapped = 0;
    foreach my $name ( @names ) {
        my $sub = $sub_bins->{ $name };
        my $file = "SUB$sub->{'order'}.BIN";
        my $tokens = {
            SUB_NAME      => $name,
            SUB_INDEX     => $sub->{'order'},
            SUB_FILE      => $file,
            SUB_FILE_LEN  => length( $file ),
            SUB_SIZE      => $sub->{'size'},
            SUB_LOAD_ADDR => sprintf( '0x%04x', $sub->{'load_address'} ),
            SUB_ORG_ADDR  => sprintf( '0x%04x', $sub->{'org_address'} ),
            SUB_RUN_ADDR  => sprintf( '0x%04x', $sub->{'run_address'} ),
        };
        $loads .= _apply_substitutions( $snip_load, $tokens ) . "\n";
        $files .= _apply_substitutions( $snip_file, $tokens );
        $runs .= "    ;; Run SUB '$name' with ints disabled\n";
        if ( $sub->{'compress'} ) {
            $runs .= _apply_substitutions( $snip_decompress, $tokens ) . "\n";
            $runs .= _apply_substitutions( $snip_restore, $tokens ) . "\n";
        } else {
            my $swap = ( $sub->{'load_address'} != $sub->{'org_address'} );
            $swapped++ if $swap;
            $runs .= _apply_substitutions( $snip_swap, $tokens ) . "\n" if $swap;
            $runs .= _apply_substitutions( $snip_direct, $tokens ) . "\n";
            $runs .= _apply_substitutions( $snip_restore, $tokens ) . "\n";
            $runs .= _apply_substitutions( $snip_unswap, $tokens ) . "\n" if $swap;
        }
        $list .= sprintf( "%s 0x%04x %s %s\n", $name, $sub->{'load_address'}, $file,
            ( $sub->{'compress'} ? $sub->{'compressed_name'} : $sub->{'name'} ) );
    }
    my $inc = _apply_substitutions( _slurp( _template_path( 'cpc-banked', 'boot.subs.asm.in' ) ), {
        SUB_LOAD_BLOCK		=> $loads,
        SUB_RUN_BLOCK		=> $runs,
        MEMSWAP_FUNCTION	=> ( $swapped ? _memswap_function_block( '128' ) : '' ),
        SUB_FILE_NAMES		=> $files,
    } );
    if ( $inc =~ /\@\@(\w+)\@\@/ ) {
        die "** Error: loadertool.pl: the cpc-banked boot stage SUB templates reference an unknown placeholder '\@\@$1\@\@'\n";
    }
    my $inc_file = "$outdir/$cpc_banked_boot_subs_name";
    open my $fh, '>', $inc_file
        or die "\n** Error: could not open $inc_file for writing\n";
    print $fh $inc;
    close $fh;
    my $list_file = "$outdir/$cpc_banked_sub_list_name";
    open $fh, '>', $list_file
        or die "\n** Error: could not open $list_file for writing\n";
    print $fh $list;
    close $fh;
}

# the build target comes from the -t option: the Makefile that builds the
# game (Makefile-zx48 or Makefile-zx128) passes its own target, which may be
# a forced one (build48/build128), not the ZX_TARGET of the game config.
# T1-10/T2-5/T3-6: --platform <zx48|zx128|cpc-flat|cpc-banked> is the same
# choice by platform name (zx48 = -t 48, zx128 = -t 128)
my $zx_target;
sub get_zx_target {
    return $zx_target;
}

sub get_gfx_backend {
    open GAME_CONFIG, $game_config_name or
        die "** Error: could not open $game_config_name for reading\n";
    while ( my $line = <GAME_CONFIG> ) {
        chomp( $line );
        $line =~ s/^\s*//g;
        $line =~ s/\/\/.*$//g;
        $line =~ s/\s*$//g;
        next if $line eq '';
        # Accept both the new GFX_BACKEND keyword and the legacy
        # SPRITE_ENGINE alias (silent, indefinite — per
        # doc/obsolete/multiplatform-plan/gfx.md §5.6 / README §5.6).
        if ( $line =~ /^(?:GFX_BACKEND|SPRITE_ENGINE)\s+(\w+)$/i ) {
            return lc($1);
        }
    }
    return 'sp1'; # default
}

# get the size of the main.bin file
sub get_main_bin_size {
    my @stat_results = stat( $main_bin_filename );
    return $stat_results[7];
}

# get the address where the main binary is loaded and run (ZX targets)
sub get_main_code_start {
    if ( get_zx_target eq '128' ) {
        # 128K interrupt config is the same for both sprite engines
        my $int_key = 'interrupts_128';
        return ( $cfg->{ $int_key }{'base_code_address'} =~ /^0x/ ?
            hex( $cfg->{ $int_key }{'base_code_address'} ) :
            $cfg->{ $int_key }{'base_code_address'}
        );
    } else {
        return 0x5f00;
    }
}

# check that the assembled loader, and the stack it keeps below the main
# start, fit between the loader ORG and the main start: the loader loads
# the main binary right after itself (#273)
sub check_loader_size {
    my $bin = shift;
    my $size = ( stat( $bin ) )[7];
    defined( $size ) or
        die "** Error: could not stat $bin\n";
    my $org = ( get_zx_target() eq '48' ? $loader_org_48 : $loader_org_128 );
    my $stack = ( get_zx_target() eq '48' ? $loader_stack_48 : $loader_stack_128 );
    my $main_start = get_main_code_start();
    my $room = $main_start - $org;
    if ( $size + $stack > $room ) {
        die sprintf( "** Error: the ASM loader does not fit below the main binary: %d bytes of loader at 0x%04X plus %d bytes of stack need %d bytes, but the main binary starts at 0x%04X, %d bytes after the loader ORG (%d bytes over)\n",
            $size, $org, $stack, $size + $stack, $main_start, $room, $size + $stack - $room );
    }
    return 1;
}

###############################################################################
##
## T1-11: template-driven loader generator.
##
## The platform-specific scaffolding lives in
## engine/loader-<platform>/asmloader.asm.in (main file) plus a small set of
## per-snippet templates next to it:
##
##   asmloader.bank-load.snippet.asm.in           (one per bank, 128k only)
##   asmloader.sub-load.snippet.asm.in            (one per SUB)
##   asmloader.sub-run-direct.snippet.asm.in      (uncompressed, no-swap SUB)
##   asmloader.sub-run-swap.snippet.asm.in        (swap-in before run)
##   asmloader.sub-run-unswap.snippet.asm.in      (swap-out after run)
##   asmloader.sub-run-decompress.snippet.asm.in  (decompress + run)
##   asmloader.memswap.snippet.asm.in             (memswap helper routine)
##   asmloader.dzx0.snippet.asm.in                (dzx0_standard helper)
##
## This Perl tool carries NO platform-specific inline loader text — it only
## (a) reads the relevant snippet, (b) substitutes per-iteration @@FOO@@
## placeholders, (c) concatenates per-iteration outputs and substitutes them
## into the main template's placeholders, (d) writes asmloader.asm.
##
## Adding a new platform (Phase T2 CPC bring-up) becomes 'drop new templates
## into engine/loader-<platform>/', no edits to this file.
##
###############################################################################

# Per-platform template directory (relative to repo root). Symlinks under
# engine/ to the legacy loader{48,128} names are accepted (T1-4) but the
# canonical lookup is engine/loader-<platform>/.
# T2-5: cpc-flat added; template lives in engine/loader-cpc-flat/.
my %loader_template_dir = (
    '48'      => 'engine/loader-zx48',
    '128'     => 'engine/loader-zx128',
    'cpc-flat' => 'engine/loader-cpc-flat',
    # cpc-banked (CPC 6128, #422): the SUB code of the boot stage
    'cpc-banked' => 'engine/loader-cpc-banked',
    # the .nex, 48K and 128K (#532)
    'nex' => 'engine/loader-next',
);

sub _slurp {
    my ( $path ) = @_;
    open my $fh, '<', $path
        or die "** Error: could not open template '$path' for reading: $!\n";
    local $/;
    my $contents = <$fh>;
    close $fh;
    return $contents;
}

sub _template_path {
    my ( $zx_target, $stem ) = @_;
    my $dir = $loader_template_dir{ $zx_target }
        or die "** Error: no loader template directory for ZX target '$zx_target'\n";
    # relative to the RAGE1 tree this tool is in, not to the working directory
    return "$FindBin::Bin/../$dir/$stem";
}

sub _load_template {
    my ( $zx_target ) = @_;
    return _slurp( _template_path( $zx_target, 'asmloader.asm.in' ) );
}

# Apply hash of @@KEY@@ -> value substitutions to a template string.
sub _apply_substitutions {
    my ( $tmpl, $subst ) = @_;
    # iterate by length-desc to avoid prefix collisions if any future
    # placeholder name is a prefix of another.
    for my $key ( sort { length($b) <=> length($a) } keys %$subst ) {
        my $val = $subst->{ $key };
        $tmpl =~ s/\@\@\Q$key\E\@\@/$val/g;
    }
    return $tmpl;
}

# Build the BANK_LOAD_BLOCK placeholder content by repeatedly substituting
# the per-bank snippet template. Per the original tool, every block written
# ends with '\n\n' (snippet's trailing newline + the explicit blank-line
# separator emitted between every block in the legacy output).
sub _build_bank_load_block {
    my ( $zx_target, $bank_bins ) = @_;
    return '' unless ( $zx_target eq '128' );
    my $snippet = _slurp( _template_path( $zx_target, 'asmloader.bank-load.snippet.asm.in' ) );
    my $bank_cfg = _banking_cfg( $zx_target );
    my $out = '';
    foreach my $bank ( sort keys %$bank_bins ) {
        my %tokens = (
            BANK      => $bank,
            BANK_SIZE => $bank_bins->{ $bank }{'size'},
            SWAP_WINDOW => _normalize_addr( $bank_cfg->{'swap_window'} ),
        );
        $out .= _apply_substitutions( $snippet, \%tokens );
        $out .= "\n";
    }
    return $out;
}

# Build the SUB_LOAD_BLOCK placeholder content. Same '\n\n' end convention.
sub _build_sub_load_block {
    my ( $zx_target, $sub_bins ) = @_;
    my $snippet = _slurp( _template_path( $zx_target, 'asmloader.sub-load.snippet.asm.in' ) );
    my $out = '';
    foreach my $sub ( sort {
            $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'}
        } keys %$sub_bins ) {
        my $sub_size = ( $sub_bins->{ $sub }{'compress'} ?
            $sub_bins->{ $sub }{'compressed_size'} :
            $sub_bins->{ $sub }{'size'}
        );
        $out .= _apply_substitutions( $snippet, {
            SUB_NAME      => $sub,
            SUB_SIZE      => $sub_size,
            SUB_LOAD_ADDR => sprintf( '0x%04x', $sub_bins->{ $sub }{'load_address'} ),
        } );
        $out .= "\n";
    }
    return $out;
}

# Build the SUB_RUN_BLOCK placeholder content from the per-case snippets,
# and tell the caller whether memswap / decompress helper routines need to
# be emitted afterwards. The original tool emitted, for each SUB:
#   - one literal label "    ;; Run SUB '$sub' with ints disabled\n"
#     (single '\n' — pushed as a plain string, not a heredoc)
#   - one or more heredoc-style blocks, each ending with '\n\n'
# The reconstruction below preserves both conventions verbatim.
sub _build_sub_run_block {
    my ( $zx_target, $sub_bins ) = @_;
    my $snip_direct     = _slurp( _template_path( $zx_target, 'asmloader.sub-run-direct.snippet.asm.in'     ) );
    my $snip_swap       = _slurp( _template_path( $zx_target, 'asmloader.sub-run-swap.snippet.asm.in'       ) );
    my $snip_unswap     = _slurp( _template_path( $zx_target, 'asmloader.sub-run-unswap.snippet.asm.in'     ) );
    my $snip_decompress = _slurp( _template_path( $zx_target, 'asmloader.sub-run-decompress.snippet.asm.in' ) );
    my $out = '';
    my $some_subs_are_compressed = 0;
    my $some_subs_are_swapped    = 0;
    foreach my $sub ( sort {
            $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'}
        } keys %$sub_bins ) {
        my $tokens = {
            SUB_NAME      => $sub,
            SUB_SIZE      => $sub_bins->{ $sub }{'size'},
            SUB_LOAD_ADDR => sprintf( '0x%04x', $sub_bins->{ $sub }{'load_address'} ),
            SUB_ORG_ADDR  => sprintf( '0x%04x', $sub_bins->{ $sub }{'org_address'}  ),
            SUB_RUN_ADDR  => sprintf( '0x%04x', $sub_bins->{ $sub }{'run_address'}  ),
        };

        # Label line — single '\n' to match the legacy format.
        $out .= "    ;; Run SUB '$sub' with ints disabled\n";

        if ( $sub_bins->{ $sub }{'compress'} ) {
            $some_subs_are_compressed++;
            $out .= _apply_substitutions( $snip_decompress, $tokens );
            $out .= "\n";
        } else {
            my $load_addr = $tokens->{'SUB_LOAD_ADDR'};
            my $org_addr  = $tokens->{'SUB_ORG_ADDR'};
            if ( $load_addr ne $org_addr ) {
                $some_subs_are_swapped++;
                $out .= _apply_substitutions( $snip_swap, $tokens );
                $out .= "\n";
            }
            $out .= _apply_substitutions( $snip_direct, $tokens );
            $out .= "\n";
            if ( $load_addr ne $org_addr ) {
                $out .= _apply_substitutions( $snip_unswap, $tokens );
                $out .= "\n";
            }
        }
    }
    return ( $out, $some_subs_are_swapped, $some_subs_are_compressed );
}

sub _memswap_function_block {
    my ( $zx_target ) = @_;
    return _slurp( _template_path( $zx_target, 'asmloader.memswap.snippet.asm.in' ) ) . "\n";
}

sub _decompress_function_block {
    my ( $zx_target ) = @_;
    return _slurp( _template_path( $zx_target, 'asmloader.dzx0.snippet.asm.in' ) ) . "\n";
}

# DC6 helper: normalise a config address value to a 0xXXXX string.  The YAML
# value may be an int or a '0x...'-prefixed string (the rage1-config.yml banking
# addresses are written as 0x...); $default (a '0x...' string) is used when the
# value is absent.  Mirrors the hex-or-int handling already used for the ZX 128
# interrupts.base_code_address read below.
sub _normalize_addr {
    my ( $val, $default ) = @_;
    $val = $default unless defined $val;
    my $num = ( $val =~ /^0x/ ) ? hex( $val ) : $val;
    return sprintf( '0x%04x', $num );
}

# #407: a config number, written as 0x... or decimal
sub _num {
    my ( $val ) = @_;
    return ( $val =~ /^0x/i ) ? hex( $val ) : $val + 0;
}

# #407: the banking.<platform> section of etc/rage1-config.yml for a banked
# target (128 or cpc-banked), with the keys the loader uses
sub _banking_cfg {
    my ( $zx_target ) = @_;
    my $platform = ( $zx_target eq '128' ? 'zx128' : $zx_target );
    my $bank_cfg = $cfg->{'banking'}{ $platform } // {};
    defined( $bank_cfg->{ $_ } ) or
        die "** Error: loadertool.pl: banking.$platform.$_ missing from rage1-config.yml\n"
        for qw( swap_window bank_select_port bank_select_base );
    return $bank_cfg;
}

sub generate_assembler_loader {
    my ( $bank_bins, $sub_bins, $outdir ) = @_;
    my $asm_loader = $outdir . '/' . $asm_loader_name;

    my $zx_target  = get_zx_target;

    # T2-5: cpc-flat loader: no banking.  The CRT loads at
    # CRT_ORG_CODE (memory_map.cpc-flat.crt_org_code, 0x0100 since #456, 0x0200 from #367); the
    # loader stub just does jp to that address.  A game with SUBs boots from
    # a BASIC loader instead (#364, generate_cpc_flat_basic_loader).
    # The cpc-flat template only uses @@LOADER_ORG@@ and @@MAIN_CODE_START@@
    # (no @@MAIN_SIZE@@), so we deliberately do NOT call get_main_bin_size
    # here — it would read the not-yet-existent build/main.bin and is unused.
    if ( $zx_target eq 'cpc-flat' ) {
        my $loader_org = '0x0100';   # small stub in low RAM; nothing packages it
        my $main_code_start = _normalize_addr( $cfg->{'memory_map'}{'cpc-flat'}{'crt_org_code'}, '0x0100' );   # CRT_ORG_CODE

        my $tmpl = _apply_substitutions( _load_template( $zx_target ), {
            LOADER_ORG       => $loader_org,
            MAIN_CODE_START  => $main_code_start,
        } );

        if ( $tmpl =~ /\@\@(\w+)\@\@/ ) {
            die "** Error: loadertool.pl: template $loader_template_dir{$zx_target}/asmloader.asm.in references an unknown placeholder '\@\@$1\@\@'\n";
        }

        open my $asm, '>', $asm_loader
            or die "\n** Error: could not open $asm_loader for writing\n";
        print $asm $tmpl;
        close $asm;
        generate_cpc_flat_basic_loader( $sub_bins, $outdir ) if %$sub_bins;
        return;
    }

    # cpc-banked (#422): no loader program: the boot stage
    # (engine/loader-cpc-banked/boot.asm) loads the bank files, and the
    # SUBs with the code written here
    if ( $zx_target eq 'cpc-banked' ) {
        generate_cpc_banked_boot_subs( $sub_bins, $outdir ) if %$sub_bins;
        return;
    }

    my $loader_org = sprintf( '0x%04x',
        ( $zx_target eq '48' ? $loader_org_48 : $loader_org_128 ) );

    # main code start address
    my $main_code_start = sprintf( '0x%04x', get_main_code_start );
    my $main_size = get_main_bin_size;

    # build dynamic blocks (each block ends '\n\n' so substituted output
    # matches the legacy code's "push heredoc / printf %s\n" idiom).
    my $bank_load_block = _build_bank_load_block( $zx_target, $bank_bins );
    my $sub_load_block  = _build_sub_load_block( $zx_target, $sub_bins );
    my ( $sub_run_block, $some_subs_are_swapped, $some_subs_are_compressed )
        = _build_sub_run_block( $zx_target, $sub_bins );
    my $memswap_function_block    = $some_subs_are_swapped    ? _memswap_function_block( $zx_target )    : '';
    my $decompress_function_block = $some_subs_are_compressed ? _decompress_function_block( $zx_target ) : '';

    # 128K: the bank switch port and value (bswitch), from the config
    my %bank_select;
    if ( $zx_target eq '128' ) {
        my $bank_cfg = _banking_cfg( $zx_target );
        %bank_select = (
            BANK_SELECT_PORT => _normalize_addr( $bank_cfg->{'bank_select_port'} ),
            BANK_SELECT_BASE => sprintf( '0x%02x', _num( $bank_cfg->{'bank_select_base'} ) ),
        );
    }

    # load the main template and substitute placeholders
    my $tmpl = _apply_substitutions( _load_template( $zx_target ), {
        LOADER_ORG           => $loader_org,
        MAIN_CODE_START      => $main_code_start,
        MAIN_SIZE            => $main_size,
        BANK_LOAD_BLOCK      => $bank_load_block,
        SUB_LOAD_BLOCK       => $sub_load_block,
        SUB_RUN_BLOCK        => $sub_run_block,
        MEMSWAP_FUNCTION     => $memswap_function_block,
        DECOMPRESS_FUNCTION  => $decompress_function_block,
        %bank_select,
    } );

    # sanity: refuse to emit a loader that still contains placeholders
    if ( $tmpl =~ /\@\@(\w+)\@\@/ ) {
        die "** Error: loadertool.pl: template $loader_template_dir{$zx_target}/asmloader.asm.in references an unknown placeholder '\@\@$1\@\@'\n";
    }

    open my $asm, '>', $asm_loader
        or die "\n** Error: could not open $asm_loader for writing\n";
    print $asm $tmpl;
    close $asm;
}

###############################################################################
##
## Whole files of the game for other media (#532, doc/design/BIN-TARGETS.md): the
## tool writes the loader's source, assembles it and packs the file.
##
###############################################################################

# writes an assembler source to <name>.asm and assembles it to <name>.bin:
# the bytes of the binary
sub _assemble {
    my ( $name, $source ) = @_;
    open my $fh, '>', "$name.asm"
        or die "** Error: could not open $name.asm for writing\n";
    print $fh $source;
    close $fh;
    system( 'z88dk-z80asm', '-b', "-o=$name.bin", "$name.asm" ) == 0
        or die "** Error: could not assemble $name.asm\n";
    return _slurp_bin( "$name.bin" );
}

sub _slurp_bin {
    my ( $path ) = @_;
    open my $fh, '<:raw', $path
        or die "** Error: could not open '$path' for reading: $!\n";
    local $/;
    return scalar( <$fh> );
}

sub _write_bin {
    my ( $path, $bytes ) = @_;
    open my $fh, '>:raw', $path
        or die "** Error: could not open $path for writing\n";
    print $fh $bytes;
    close $fh;
}

# the parts of the game that the loaders put in memory: the loading screen, or
# undef; the banks, by number; the main binary; the SUBs, in the order they
# run, each with its bytes in 'data' (compressed or not), as the tape has them.
# Stops if one of them does not fit where it is loaded
sub gather_game_parts {
    my ( $bank_bins, $sub_bins, $indir, $loading_screen ) = @_;
    my %game = ( main => _slurp_bin( $main_bin_filename ), main_start => get_main_code_start() );
    $game{'screen'} = _slurp_bin( "$indir/screen.scr" ) if $loading_screen;
    my $errors;
    foreach my $bank ( sort { $a <=> $b } keys %$bank_bins ) {
        my $size = $bank_bins->{ $bank }{'size'};
        if ( $size > 0x4000 ) {
            warn sprintf( "** Error: %s has %d bytes, %d more than a memory bank\n", $bank_bins->{ $bank }{'name'}, $size, $size - 0x4000 );
            $errors++;
        }
        $game{'banks'}{ $bank } = _slurp_bin( "$indir/$bank_bins->{ $bank }{'name'}" );
    }
    if ( $game{'main_start'} + length( $game{'main'} ) > 0x10000 ) {
        warn sprintf( "** Error: %s, at 0x%04X, has %d bytes, %d more than fit below 0x10000\n", $main_bin_filename,
            $game{'main_start'}, length( $game{'main'} ), $game{'main_start'} + length( $game{'main'} ) - 0x10000 );
        $errors++;
    }
    foreach my $name ( sort { $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'} } keys %$sub_bins ) {
        my $sub = $sub_bins->{ $name };
        my $data = _slurp_bin( "$indir/" . ( $sub->{'compress'} ? $sub->{'compressed_name'} : $sub->{'name'} ) );
        push @{ $game{'subs'} }, { %$sub, 'sub' => $name, 'data' => $data };
        my $end = $sub->{'load_address'} + length( $data );
        if ( $sub->{'load_address'} < 0x4000 or $end > 0x10000 ) {
            warn sprintf( "SINGLE_USE_BLOB: SUB '%s' at 0x%04X-0x%04X is outside the RAM, 0x4000-0xFFFF\n", $name, $sub->{'load_address'}, $end - 1 );
            $errors++;
        }
    }
    $errors and
        die "** Error: the game does not fit in memory\n";
    return \%game;
}

# the .nex for the ZX Spectrum Next: the memory as the tape loader leaves it
# just before it runs the SUBs, with a loader where the tape's one is
# (engine/loader-next/loader.asm.in), which runs them.  The format:
# https://wiki.specnext.dev/NEX_file_format
sub generate_nex {
    my ( $bank_bins, $sub_bins, $indir, $outdir, $loading_screen, $nex_file ) = @_;
    my $is_128 = ( get_zx_target() eq '128' );
    my $org = ( $is_128 ? $loader_org_128 : $loader_org_48 );
    my $game = gather_game_parts( $bank_bins, $sub_bins, $indir, $loading_screen );

    my ( $sub_run_block, $swapped, $compressed ) = _build_sub_run_block( get_zx_target(), $sub_bins );
    my $loader = _assemble( "$outdir/nexloader", _apply_substitutions( _slurp( _template_path( 'nex', 'loader.asm.in' ) ), {
        LOADER_ORG		=> sprintf( '0x%04x', $org ),
        MAIN_CODE_START		=> sprintf( '0x%04x', $game->{'main_start'} ),
        MACHINE			=> ( $is_128 ? '128K' : '48K' ),
        MACHINE_TIMING		=> ( $is_128 ? '%10100010' : '%10010001' ),
        SUB_RUN_BLOCK		=> $sub_run_block,
        MEMSWAP_FUNCTION	=> ( $swapped ? _memswap_function_block( get_zx_target() ) : '' ),
        DECOMPRESS_FUNCTION	=> ( $compressed ? _decompress_function_block( get_zx_target() ) : '' ),
    } ) );
    check_loader_size( "$outdir/nexloader.bin" );

    # banks 5, 2 and 0, from 0x4000.  Without a loading screen, an empty one,
    # with the colours of BASIC
    my $ram = "\0" x 0xC000;
    my $put = sub { my ( $address, $data ) = @_; substr( $ram, $address - 0x4000, length( $data ) ) = $data; };
    $put->( 0x4000, $game->{'screen'} // ( "\0" x 6144 . "\x38" x 768 ) );
    $put->( $org, $loader );
    $put->( $game->{'main_start'}, $game->{'main'} );
    $put->( $_->{'load_address'}, $_->{'data'} ) foreach @{ $game->{'subs'} // [] };

    # the banks go in the file in this order; on a 128K, all of them
    my %bank = ( 5 => substr( $ram, 0, 0x4000 ), 2 => substr( $ram, 0x4000, 0x4000 ), 0 => substr( $ram, 0x8000, 0x4000 ) );
    foreach my $n ( $is_128 ? ( 1, 3, 4, 6, 7 ) : () ) {
        $bank{ $n } = pack( 'a16384', delete( $game->{'banks'}{ $n } ) // '' );
    }
    my @unknown = $is_128 ? sort keys %{ $game->{'banks'} // {} } : ();
    @unknown and
        die "** Error: the banks 0, 2 and 5 have the program: bank_$unknown[ 0 ].bin cannot be loaded\n";
    my @order = grep { exists( $bank{ $_ } ) } 5, 2, 0, 1, 3, 4, 6, 7;

    # 0: a machine of 768K; the banks in the file; an ULA screen without a
    # palette, or no screen; the border; SP and PC; no more files; the banks,
    # one byte each; no loading bar or delays, a reset machine, any core, bank 0
    # at 0xC000, the file closed
    my $header = pack( 'a4 a4 C C C C v v v C112', 'Next', 'V1.2', 0, scalar( @order ),
        ( $loading_screen ? ( 0x82, 0 ) : ( 0, 7 ) ), $game->{'main_start'}, $org, 0,
        map { exists( $bank{ $_ } ) ? 1 : 0 } 0 .. 111 );
    _write_bin( $nex_file, pack( 'a512', $header ) . ( $game->{'screen'} // '' ) . join( '', @bank{ @order } ) );
}

# the disc by tracks for the +3 (vtdsk).  The parts of the game, in the order
# that the loader reads them
sub vtdsk_blocks {
    my ( $game, $head_size ) = @_;
    return (
        ( $game->{'screen'} ? [ 'the loading screen', $game->{'screen'} ] : () ),
        ( map { [ "bank_$_.bin", $game->{'banks'}{ $_ } ] } sort keys %{ $game->{'banks'} // {} } ),
        [ 'the start of the program', substr( $game->{'main'}, 0, $head_size ) ],
        [ 'the rest of the program', substr( $game->{'main'}, $head_size ) ],
        ( map { [ "SUB '$_->{'sub'}'", $_->{'data'} ] } @{ $game->{'subs'} // [] } ),
    );
}

# the start of the program waits, while the loader runs, where it is not in the
# way of anything: the lowest place above the screen, clear of the loader and its
# stack, of the rest of the program, and of each SUB where it is loaded and where
# it runs.  Stops if a SUB is over the loader or its stack, or if there is no
# such place.  A load writes whole sectors, and then puts back what was after
# its end: over the loader or its stack it must not do even that
sub vtdsk_main_head_buffer {
    my ( $game, $loader_size, $head_size ) = @_;
    my ( $loader_start, $loader_end ) = ( $loader_org_128 - $vtdsk_stack, $loader_org_128 + $loader_size );
    my $sectors = sub { my ( $size ) = @_; return $size + ( -$size % DSK_SECTOR_SIZE ); };
    my @used = ( [ $loader_start - ( $sectors->( $head_size ) - $head_size ), $loader_end ],
        [ $game->{'main_start'} + $head_size, $game->{'main_start'} + length( $game->{'main'} ) ] );
    my $errors;
    foreach my $sub ( @{ $game->{'subs'} // [] } ) {
        foreach my $range ( [ 'loaded', $sub->{'load_address'}, length( $sub->{'data'} ) ], [ 'run', $sub->{'org_address'}, $sub->{'size'} ] ) {
            my ( $what, $start, $size ) = @$range;
            push @used, [ $start, $start + $size ];
            $size = $sectors->( $size ) if $what eq 'loaded';
            if ( $start < $loader_end and $start + $size > $loader_start ) {
                warn sprintf( "SINGLE_USE_BLOB: SUB '%s' %s at 0x%04X-0x%04X overlaps the loader of the disc (BIN_TARGET vtdsk) and its stack at 0x%04X-0x%04X\n",
                    $sub->{'sub'}, $what, $start, $start + $size - 1, $loader_start, $loader_end - 1 );
                $errors++;
            }
        }
    }
    $errors and
        die "** Error: some SUB consistency checks failed\n";
    foreach my $start ( sort { $a <=> $b } 0x5B00, map { $_->[1] } @used ) {
        next if $start < 0x5B00 or $start + $head_size > 0x10000;
        return $start if not grep { $start < $_->[1] and $start + $head_size > $_->[0] } @used;
    }
    die sprintf( "** Error: BIN_TARGET vtdsk: the first %d bytes of the program have no place to wait while the loader runs: the SUBs leave no such hole from 0x5B00 to 0xFFFF\n",
        $head_size );
}

# its loader (engine/loader-zx128/vtdsk*), with the disc driver after it
sub vtdsk_loader {
    my ( $game, $bank_bins, $sub_bins, $outdir, $head_size, $head_buffer ) = @_;
    my ( $sub_run_block, $swapped, $compressed ) = _build_sub_run_block( '128', $sub_bins );
    my $bank_cfg = _banking_cfg( '128' );
    return _assemble( "$outdir/vtloader", _apply_substitutions( _slurp( _template_path( '128', 'vtdsk.asm.in' ) ), {
        MAIN_CODE_START		=> sprintf( '0x%04x', $game->{'main_start'} ),
        MAIN_SIZE		=> length( $game->{'main'} ),
        MAIN_HEAD_SIZE		=> $head_size,
        MAIN_HEAD_BUFFER	=> sprintf( '0x%04x', $head_buffer ),
        SCREEN_LOAD_BLOCK	=> ( $game->{'screen'} ? _slurp( _template_path( '128', 'vtdsk.screen-load.snippet.asm.in' ) ) . "\n" : '' ),
        BANK_LOAD_BLOCK		=> _build_bank_load_block( '128', $bank_bins ),
        SUB_LOAD_BLOCK		=> _build_sub_load_block( '128', $sub_bins ),
        SUB_RUN_BLOCK		=> $sub_run_block,
        MEMSWAP_FUNCTION	=> ( $swapped ? _memswap_function_block( '128' ) : '' ),
        DECOMPRESS_FUNCTION	=> ( $compressed ? _decompress_function_block( '128' ) : '' ),
        BANK_SELECT_PORT	=> _normalize_addr( $bank_cfg->{'bank_select_port'} ),
        BANK_SELECT_BASE	=> sprintf( '0x%02x', _num( $bank_cfg->{'bank_select_base'} ) ),
    } ) . _slurp( _template_path( '128', 'vtdsk.diskapi.asm' ) ) );
}

# the boot sector: the disc specification that the +3 ROM reads (40 tracks of 9
# sectors of 512 bytes, one side, a reserved track), the code, and the byte
# that makes them add up to 3, which marks a +3 boot sector
sub vtdsk_boot_sector {
    my ( $code ) = @_;
    my $spec = pack( 'C10 x5', 0, 0, DSK_TRACKS, DSK_SECTORS, 2, 1, 3, 2, 0x2A, 0x52 );
    length( $code ) <= DSK_SECTOR_SIZE - 16 or
        die sprintf( "** Error: the boot sector's code has %d bytes, and there is room for %d\n", length( $code ), DSK_SECTOR_SIZE - 16 );
    $code .= "\xE5" x ( DSK_SECTOR_SIZE - 16 - length( $code ) );
    return $spec . pack( 'C', ( 3 - unpack( '%32C*', $spec . $code ) ) % 256 ) . $code;
}

sub generate_vtdsk {
    my ( $bank_bins, $sub_bins, $indir, $outdir, $loading_screen, $dsk_file ) = @_;
    my $game = gather_game_parts( $bank_bins, $sub_bins, $indir, $loading_screen );
    my $track_size = DSK_SECTORS * DSK_SECTOR_SIZE;

    # the size of the loader does not depend on the numbers in it: it is
    # assembled a first time to know it.  The start of the program that waits
    # is as long as the loader, in whole pages: enough, since the program
    # starts more than a page after the loader
    my $loader_size = length( vtdsk_loader( $game, $bank_bins, $sub_bins, $outdir, 1, 0x5B00 ) );
    $loader_size <= $track_size - DSK_SECTOR_SIZE or
        die sprintf( "** Error: BIN_TARGET vtdsk: the loader has %d bytes, and there is room for %d in the first track\n",
            $loader_size, $track_size - DSK_SECTOR_SIZE );
    my $head_size = $loader_size & 0xFF00;
    ( $game->{'main_start'} + $head_size >= $loader_org_128 + $loader_size and length( $game->{'main'} ) > $head_size ) or
        die sprintf( "** Error: BIN_TARGET vtdsk: the loader, %d bytes at 0x%04X, does not fit over the first %d bytes of the program, %d bytes at 0x%04X\n",
            $loader_size, $loader_org_128, $head_size, length( $game->{'main'} ), $game->{'main_start'} );
    my $head_buffer = vtdsk_main_head_buffer( $game, $loader_size, $head_size );
    my $loader = vtdsk_loader( $game, $bank_bins, $sub_bins, $outdir, $head_size, $head_buffer );

    # track 0: the boot sector and the loader; then each block, from a new track
    my $tracks = sub { my ( $data ) = @_; return $data . "\xE5" x ( -length( $data ) % $track_size ); };
    my $disc = $tracks->( vtdsk_boot_sector( _assemble( "$outdir/vtboot", _slurp( _template_path( '128', 'vtdsk.bootloader.asm' ) ) ) ) . $loader );
    my $list = '';
    foreach my $block ( vtdsk_blocks( $game, $head_size ) ) {
        my ( $what, $data ) = @$block;
        my $track = length( $disc ) / $track_size;
        $disc .= $tracks->( $data );
        $list .= sprintf( "  %6d bytes, tracks %d-%d: %s\n", length( $data ), $track, length( $disc ) / $track_size - 1, $what );
    }
    my $used = length( $disc ) / $track_size;
    $used <= DSK_TRACKS or
        die sprintf( "%s** Error: BIN_TARGET vtdsk: the game needs %d tracks, and the disc has %d: each block starts in a new track of %d bytes\n",
            $list, $used, DSK_TRACKS, $track_size );
    _write_bin( $dsk_file, dsk_image( $disc ) );
    printf( "  %s: %d tracks of %d used\n", $dsk_file, $used, DSK_TRACKS );
}

###############################################################################
##
## p3dsk (#532): the loader of the +3DOS disc, BIN_TARGET p3dsk
## (doc/design/BIN-TARGETS.md).  It reads files with +3DOS, and leaves the memory as
## the loader of the tape does when it runs the SUBs.
##
## While +3DOS works it needs bank 7 and the system variables, and the loader
## and its stack are below p3dsk_free_start.  So:
## - the banks are read into their place, but for bank 7, which waits in one or
##   more pieces wherever there is free memory;
## - the program and the SUBs above it are one packed image, MAIN, that waits at
##   the end of bank 0 and is unpacked over itself, upwards;
## - the SUBs below the loader are read into their place, but for what goes
##   over the system variables, which waits too.
## What waited is moved after the last read, with +3DOS off.
##
###############################################################################

my $p3dsk_free_start	= 0x8400;	# the first byte after the loader and its stack
my $p3dsk_dos_stack	= 192;		# the part of that for the stack, with +3DOS on
my $p3dsk_sysvars_start	= 0x5B00;	# the system variables of the +3, up to CHANS;
my $p3dsk_sysvars_end	= 0x5CB6;	# after them, only BASIC's memory

# packs $bytes with ZX0 into $file.  Returns the packed size and the "delta" of
# ZX0: how many bytes after the end of the unpacked data the packed ones must
# end, at least, to unpack them over themselves
sub p3dsk_zx0 {
    my ( $bytes, $file ) = @_;
    _write_bin( "$file.unpacked", $bytes );
    my $output = `z88dk-zx0 -f '$file.unpacked' '$file' 2>&1`;
    ( $? == 0 and $output =~ /delta (\d+)/ ) or
        die "** Error: z88dk-zx0 could not pack $file.unpacked: $output\n";
    return ( -s $file, $1 );
}

# decides where everything waits.  In: the size of the packed MAIN, that of bank
# 7 (0: not used) and the SUBs below the loader, { name, start, size }.
# Returns the reads of BANK7, [ address, size ]; those of each SUB, by name; and
# the moves, { what, bank, from, to, size }, in order
sub p3dsk_layout {
    my ( $main_size, $bank7_size, $low_subs, $window ) = @_;
    my $main_wait = 0x10000 - $main_size;

    # the SUBs: what is read into its place and what waits
    my ( %sub_reads, @waiting );
    my @gaps = ( [ $p3dsk_sysvars_end, $loader_org_128 ] );
    foreach my $sub ( @$low_subs ) {
        my ( $start, $end ) = ( $sub->{'start'}, $sub->{'start'} + $sub->{'size'} );
        foreach my $part ( [ 0, $p3dsk_sysvars_start, 0 ], [ $p3dsk_sysvars_start, $p3dsk_sysvars_end, 1 ], [ $p3dsk_sysvars_end, 0x10000, 0 ] ) {
            my $from = ( $part->[0] > $start ? $part->[0] : $start );
            my $to = ( $part->[1] < $end ? $part->[1] : $end );
            next if $from >= $to;
            my $read = [ $from, $to - $from ];
            push @{ $sub_reads{ $sub->{'name'} } }, $read;
            push @waiting, { what => "SUB '$sub->{'name'}', over the system variables", to => $from, size => $to - $from, read => $read } if $part->[2];
        }
        @gaps = grep { $_->[0] < $_->[1] } map {
            ( [ $_->[0], ( $start < $_->[1] ? $start : $_->[1] ) ], [ ( $end > $_->[0] ? $end : $_->[0] ), $_->[1] ] )
        } @gaps;
    }

    # the memory after the loader first, up to the packed MAIN; then the gaps
    # below it, the largest first
    my @free = ( [ $p3dsk_free_start, $main_wait ], sort { $b->[1] - $b->[0] <=> $a->[1] - $a->[0] } @gaps );
    my $needed = $main_size + $bank7_size;
    my $room = 0x10000 - $p3dsk_free_start;
    $needed += $_->{'size'} foreach @waiting;
    $room += $_->[1] - $_->[0] foreach @gaps;
    my $too_big = sub {
        die sprintf( "** Error: p3dsk: the game does not fit in memory while +3DOS loads it: %d bytes too many\n" .
            "    What waits until the last read: the program and the SUBs above it, packed, %d bytes; bank 7, %d; SUBs over the system variables, %d\n" .
            "    Free for it: %d bytes, in 0x%04X-0xFFFF and in what the SUBs leave of 0x%04X-0x%04X\n" .
            "    What helps: COMPRESS=1 in a SUB below 0x%04X, less data in bank 7, or a smaller program\n",
            $_[0], $main_size, $bank7_size, $needed - $main_size - $bank7_size,
            $room, $p3dsk_free_start, $p3dsk_sysvars_end, $loader_org_128 - 1, $loader_org_128 );
    };
    # MAIN has to fit after the loader, and everything in all the room
    my ( $over ) = sort { $b <=> $a } $p3dsk_free_start - $main_wait, $needed - $room;
    $over <= 0 or $too_big->( $over );

    # what goes over the system variables, in one piece: in the smallest gap
    # where it fits, or right below MAIN
    foreach my $wait ( @waiting ) {
        my ( $gap ) = grep { $_->[1] - $_->[0] >= $wait->{'size'} } reverse @free;
        if ( not defined( $gap ) ) {
            my ( $largest ) = sort { $b <=> $a } map { $_->[1] - $_->[0] } @free;
            die "** Error: p3dsk: the game does not fit in memory while +3DOS loads it: $wait->{'what'}: " .
                "$wait->{'size'} bytes that wait in one piece, and the largest free one has $largest\n" .
                "    What helps: a smaller program, or smaller SUBs between the system variables and the loader\n";
        }
        $gap->[1] -= $wait->{'size'};
        $wait->{'from'} = $wait->{'read'}[0] = $gap->[1];
    }

    # bank 7, in as many pieces as needed.  What waits in bank 0 cannot be copied
    # to bank 7 directly: it goes after the rest, through the memory that the
    # piece after the loader has left
    my ( @bank7_reads, @moves, @from_bank0 );
    my $done = 0;
    foreach my $gap ( @free ) {
        my $size = $gap->[1] - $gap->[0];
        $size = $bank7_size - $done if $size > $bank7_size - $done;
        next if $size <= 0;
        push @bank7_reads, [ $gap->[0], $size ];
        my $below = $window - $gap->[0];
        $below = $size if $below > $size;
        push @moves, { what => 'bank 7', bank => 7, from => $gap->[0], to => $window + $done, size => $below };
        push @from_bank0, { what => 'bank 7, from bank 0', bank => 0, from => $window, to => $gap->[0], size => $size - $below },
            { what => 'bank 7', bank => 7, from => $gap->[0], to => $window + $done + $below, size => $size - $below } if $size > $below;
        $done += $size;
    }
    push @moves, @from_bank0, map { { what => $_->{'what'}, bank => 0, from => $_->{'from'}, to => $_->{'to'}, size => $_->{'size'} } } @waiting;
    return ( \@bank7_reads, \%sub_reads, \@moves );
}

# writes to $outdir the loader, loader.asm; the packed program, MAIN; and the
# list of the files of the disc for tools/plus3disc.pl, files.txt, one line per
# file: "<name on the disc> <address> <file>"
sub p3dsk_generate {
    my ( $bank_bins, $sub_bins, $indir, $outdir ) = @_;
    my $bank_cfg = _banking_cfg( '128' );
    my $window = _num( $bank_cfg->{'swap_window'} );
    my $main_start = get_main_code_start();
    my @subs = sort { $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'} } keys %$sub_bins;

    # MAIN: the program and the SUBs above it, with zeros between them
    my $image = _slurp_bin( $main_bin_filename );
    my @low_subs;
    foreach my $name ( @subs ) {
        my $sub = $sub_bins->{ $name };
        my $file = "$indir/" . $sub->{ $sub->{'compress'} ? 'compressed_name' : 'name' };
        my ( $start, $size ) = ( $sub->{'load_address'}, -s $file );
        ( $start >= 0x4000 and $start + $size <= 0x10000 ) or
            die sprintf( "** Error: p3dsk: SUB '%s' at 0x%04X-0x%04X is not in RAM\n", $name, $start, $start + $size - 1 );
        if ( $start < $main_start ) {
            push @low_subs, { name => $name, start => $start, size => $size, file => $file };
            next;
        }
        my $offset = $start - $main_start;
        $image .= "\0" x ( $offset + $size - length( $image ) ) if length( $image ) < $offset + $size;
        substr( $image, $offset, $size ) = _slurp_bin( $file );
    }

    # packed, it ends at 0xFFFF: if the unpacked one ends less than delta bytes
    # before, its last bytes go apart, in the loader
    my ( $main_size, $delta ) = p3dsk_zx0( $image, "$outdir/MAIN" );
    my $tail = '';
    while ( ( my $over = $main_start + length( $image ) + $delta - 0x10000 ) > 0 ) {
        $tail = substr( $image, -$over, $over, '' ) . $tail;
        ( $main_size, $delta ) = p3dsk_zx0( $image, "$outdir/MAIN" );
    }

    my ( $bank7_reads, $sub_reads, $moves ) = p3dsk_layout( $main_size,
        ( exists( $bank_bins->{'7'} ) ? $bank_bins->{'7'}{'size'} : 0 ), \@low_subs, $window );

    # the files, each one with its reads, [ bank, address, size ]
    my @files;
    foreach my $bank ( sort keys %$bank_bins ) {
        push @files, { name => "BANK$bank", address => $window, file => "$indir/$bank_bins->{ $bank }{'name'}",
            reads => ( $bank == 7 ? [ map { [ 0, @$_ ] } @$bank7_reads ] : [ [ $bank, $window, $bank_bins->{ $bank }{'size'} ] ] ) };
    }
    push @files, { name => 'MAIN', address => 0x10000 - $main_size, file => "$outdir/MAIN", reads => [ [ 0, 0x10000 - $main_size, $main_size ] ] };
    push @files, { name => "SUB$sub_bins->{ $_->{'name'} }{'order'}", address => $_->{'start'}, file => $_->{'file'},
        reads => [ map { [ 0, @$_ ] } @{ $sub_reads->{ $_->{'name'} } } ] } foreach @low_subs;
    my $file_block = '';
    foreach my $file ( @files ) {
        $file_block .= "    defm \"$file->{'name'}\",0xFF\n";
        $file_block .= sprintf( "    defb %d\n    defw %d,0x%04X\n", $_->[0], $_->[2], $_->[1] ) foreach @{ $file->{'reads'} };
        $file_block .= "    defb 0xFF\n";
    }

    my %bank_select = (
        BANK_SELECT_PORT => _normalize_addr( $bank_cfg->{'bank_select_port'} ),
        BANK_SELECT_BASE => sprintf( '0x%02x', _num( $bank_cfg->{'bank_select_base'} ) ),
    );
    my $snip_move = _slurp( _template_path( '128', 'p3dsk.move.snippet.asm.in' ) );
    my $move_block = join( '', map { _apply_substitutions( $snip_move, {
        MOVE_WHAT	=> $_->{'what'},
        MOVE_BANK_VALUE	=> sprintf( '0x%02x', _num( $bank_cfg->{'bank_select_base'} ) | $_->{'bank'} ),
        MOVE_FROM	=> sprintf( '0x%04x', $_->{'from'} ),
        MOVE_TO		=> sprintf( '0x%04x', $_->{'to'} ),
        MOVE_SIZE	=> $_->{'size'},
        %bank_select,
    } ) } @$moves );

    my ( $sub_run_block, $some_subs_are_swapped ) = _build_sub_run_block( '128', $sub_bins );
    my $tail_block = '';
    if ( $tail ne '' ) {
        $tail_block = _apply_substitutions( _slurp( _template_path( '128', 'p3dsk.tail.snippet.asm.in' ) ), {
            TAIL_TO	=> sprintf( '0x%04x', $main_start + length( $image ) ),
            TAIL_SIZE	=> length( $tail ),
        } );
    }
    my $tmpl = _apply_substitutions( _slurp( _template_path( '128', 'p3dsk.asm.in' ) ), {
        LOADER_ORG		=> sprintf( '0x%04x', $loader_org_128 ),
        DOS_STACK		=> sprintf( '0x%04x', $p3dsk_free_start ),
        MAIN_CODE_START		=> sprintf( '0x%04x', $main_start ),
        MAIN_WAIT		=> sprintf( '0x%04x', 0x10000 - $main_size ),
        MAIN_TAIL_BLOCK		=> $tail_block,
        MAIN_TAIL_BYTES		=> ( $tail eq '' ? '' : 'p3dsk_tail: defb ' . join( ',', unpack( 'C*', $tail ) ) . "\n" ),
        SUB_RUN_BLOCK		=> $sub_run_block,
        MEMSWAP_FUNCTION	=> ( $some_subs_are_swapped ? _memswap_function_block( '128' ) : '' ),
        DECOMPRESS_FUNCTION	=> _decompress_function_block( '128' ),
        MOVE_BLOCK		=> $move_block,
        FILE_BLOCK		=> $file_block,
        %bank_select,
    } );
    if ( $tmpl =~ /\@\@(\w+)\@\@/ ) {
        die "** Error: loadertool.pl: the p3dsk loader templates reference an unknown placeholder '\@\@$1\@\@'\n";
    }
    _write_bin( "$outdir/loader.asm", $tmpl );
    _write_bin( "$outdir/files.txt", join( '', map { sprintf( "%s 0x%04x %s\n", $_->{'name'}, $_->{'address'}, $_->{'file'} ) } @files ) );
}

# checks the assembled loader, with its map beside it: all of it and its stack
# are below p3dsk_free_start, and the part that stays while the SUBs run, with
# its stack, below the program, as the loader of the tape
sub p3dsk_check_loader {
    my ( $bin ) = @_;
    my $size = -s $bin or
        die "** Error: could not stat $bin\n";
    ( my $map = $bin ) =~ s/\.bin$/.map/;
    _slurp( $map ) =~ /^p3dsk_run_end\s*=\s*\$([0-9A-F]+)/m or
        die "** Error: no p3dsk_run_end in $map\n";
    my $over = hex( $1 ) + $loader_stack_128 - get_main_code_start();
    $over <= 0 or
        die "** Error: p3dsk: the part of the loader that runs the SUBs does not fit below the main binary: $over bytes too many\n";
    $over = $loader_org_128 + $size + $p3dsk_dos_stack - $p3dsk_free_start;
    $over <= 0 or
        die "** Error: p3dsk: the loader does not fit in its memory: $over bytes too many\n";
    return 1;
}

##
## Main
##

# parse command options
# -i and -o: input bin dir and output file
# -t: build target, 48 or 128
# -s: add instructions to load an initial SCREEN$ (optional)
# -c: check that the assembled loader fits below the main binary, instead of
#     generating it (#273); on cpc-banked, with -i, check the SUBs against
#     the assembled boot stage and main.bin.zx0 (#422)
# --nex <file>: with -i, -o and -t (and -s, with the loading screen in
#     <dataset_bin_dir>/screen.scr), make the .nex of the game (#532)
# --vtdsk <file>: the same, with -t 128, for its disc by tracks for the +3
# --p3dsk: the loader of the +3DOS disc instead of the one of the tape (zx128),
#     to generate it or, with -c, to check it (#532)
# T1-10: --platform <zx48|zx128|cpc-flat|cpc-banked>: the target by platform
# name, instead of -t (zx48 = -t 48, zx128 = -t 128); -c is for ZX targets
# and cpc-banked only.  ($opt_platform declared file-level near top.)
my $usage = "usage: $0 -i <dataset_bin_dir> -o <output_dir> -t <48|128> [-s]\n" .
    "       $0 -c <asm_loader_bin> -t <48|128>\n" .
    "       $0 --nex <file> -i <dataset_bin_dir> -o <output_dir> -t <48|128> [-s]\n" .
    "       $0 --vtdsk <file> -i <dataset_bin_dir> -o <output_dir> -t 128 [-s]\n" .
    "       $0 --platform cpc-banked -i <dataset_bin_dir> -c <boot_stage_bin>\n" .
    "       $0 --p3dsk -t 128 { -i <dataset_bin_dir> -o <output_dir> | -c <loader_bin> }\n" .
    "       (--platform <zx48|zx128|cpc-flat|cpc-banked> may replace -t)\n";
my %platform_target = ( 'zx48' => '48', 'zx128' => '128', 'cpc-flat' => 'cpc-flat', 'cpc-banked' => 'cpc-banked' );

my ( $opt_nex, $opt_vtdsk, $opt_p3dsk );
GetOptions( 'platform=s' => \$opt_platform, 'nex=s' => \$opt_nex, 'vtdsk=s' => \$opt_vtdsk,
    'p3dsk' => \$opt_p3dsk ) or
    die $usage;

our( $opt_i, $opt_o, $opt_t, $opt_s, $opt_c );
getopts("i:o:t:sc:");

( not defined( $opt_t ) or $opt_t eq '48' or $opt_t eq '128' ) or
    die $usage;

if ( defined( $opt_platform ) ) {
    my $p = lc( $opt_platform );
    defined( $platform_target{ $p } ) or
        die "** Error: loadertool.pl --platform $opt_platform: accepted values are zx48 | zx128 | cpc-flat | cpc-banked.\n";
    ( not defined( $opt_t ) or $opt_t eq $platform_target{ $p } ) or
        die "** Error: loadertool.pl: -t $opt_t and --platform $opt_platform name different targets\n";
    $opt_t = $platform_target{ $p };
}

( defined( $opt_t ) and ( defined( $opt_c ) or ( defined( $opt_i ) and defined( $opt_o ) ) ) ) or
    die $usage;
( not defined( $opt_c ) or $opt_t eq '48' or $opt_t eq '128' or ( $opt_t eq 'cpc-banked' and defined( $opt_i ) ) ) or
    die $usage;

( not defined( $opt_nex ) or ( $opt_t =~ /^(48|128)$/ and defined( $opt_i ) and defined( $opt_o ) ) ) or
    die $usage;
( not defined( $opt_vtdsk ) or ( $opt_t eq '128' and defined( $opt_i ) and defined( $opt_o ) ) ) or
    die $usage;

( not $opt_p3dsk or $opt_t eq '128' ) or
    die $usage;

$zx_target = $opt_t;

if ( defined( $opt_c ) ) {
    if ( $opt_p3dsk ) {
        p3dsk_check_loader( $opt_c );
    } elsif ( $zx_target eq 'cpc-banked' ) {
        # #422: the SUBs against the assembled boot stage
        check_cpc_banked_layout( gather_sub_binaries( $opt_i ), $opt_c, $opt_i );
    } else {
        check_loader_size( $opt_c );
    }
    exit 0;
}

my $loading_screen = $opt_s;

# if $lowmem_output_dir is not specified, use same as $output_dir
my ( $input_dir, $output_dir ) = ( $opt_i, $opt_o );

my $bank_bins = gather_bank_binaries( $input_dir );
my $sub_bins = gather_sub_binaries( $input_dir );

sanity_check_sub_binaries( $sub_bins ) or
    die "** Error: some SUB consistency checks failed\n";

if ( defined( $opt_nex ) ) {
    generate_nex( $bank_bins, $sub_bins, $input_dir, $output_dir, $loading_screen, $opt_nex );
    exit 0;
}
if ( defined( $opt_vtdsk ) ) {
    generate_vtdsk( $bank_bins, $sub_bins, $input_dir, $output_dir, $loading_screen, $opt_vtdsk );
    exit 0;
}
if ( $opt_p3dsk ) {
    p3dsk_generate( $bank_bins, $sub_bins, $input_dir, $output_dir );
    exit 0;
}

generate_assembler_loader( $bank_bins, $sub_bins, $output_dir );

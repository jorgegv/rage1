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
use Getopt::Std;

use FindBin;
use lib "$FindBin::Bin/../lib";

require RAGE::Config;

# filenames are relative to the GENERATED dir, normally 'build/generated'

my $basic_loader_name	= 'loader.bas';
my $asm_loader_name	= 'asmloader.asm';
my $game_config_name	= 'build/game_data/game_config/Game.gdata';
my $main_bin_filename	= 'main_CODE.bin';

my $cfg = rage1_get_config();

my $loader_org_48	= 0x5E00;
my $loader_org_128	= 0x8000;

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
my $loader_stack_48	= 6;
my $loader_stack_128	= 6;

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
    # restores
    my $loader_start = ( get_zx_target() eq '48' ? $loader_org_48 : $loader_org_128 );
    my $main_start = get_main_code_start();
    my $main_end = $main_start + get_main_bin_size();
    foreach my $sub_name ( keys %$bins ) {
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

    # return
    return ( $errors ? undef : 1 );
}

# the build target comes from the -t option: the Makefile that builds the
# game (Makefile-48 or Makefile-128) passes its own target, which may be a
# forced one (build48/build128), not the ZX_TARGET of the game config
my $zx_target;
sub get_zx_target {
    return $zx_target;
}

sub get_sprite_engine {
    open GAME_CONFIG, $game_config_name or
        die "** Error: could not open $game_config_name for reading\n";
    while ( my $line = <GAME_CONFIG> ) {
        chomp( $line );
        $line =~ s/^\s*//g;
        $line =~ s/\/\/.*$//g;
        $line =~ s/\s*$//g;
        next if $line eq '';
        if ( $line =~ /^SPRITE_ENGINE\s+(\w+)$/i ) {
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

# get the address where the main binary is loaded and run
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

sub generate_assembler_loader {
    my ( $bank_bins, $sub_bins, $outdir ) = @_;
    my $asm_loader = $outdir . '/' . $asm_loader_name;

    my @lines;

    my $loader_org = sprintf( '0x%04x', ( get_zx_target eq '48' ? $loader_org_48 : $loader_org_128 ) );
    my $main_code_start = sprintf( '0x%04x', get_main_code_start );

    push @lines, <<EOF_HEADER
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; This file has been generated automatically, do not edit!
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

    org $loader_org

    ;; the loader runs with interrupts disabled from here to its jump to
    ;; main, so that bank 7 is not corrupted by +3DOS at address 0xD200
    ;; and the ROM ISR does not write the system variables into a SUB
    ;; loaded over them (LD_BYTES below does not enable them, #297)
    di

    ;; the BASIC stack is right below the loader, where a SUB may be
    ;; loaded: keep it only for to_basic and move the stack between the
    ;; loader and the main binary, a range no SUB may use
    ld (to_basic_sp),sp
    ld sp,$main_code_start
EOF_HEADER
;

    if ( get_zx_target eq '128' ) {
        # switch to each bank with the bank switching routine and load each bank content at 0xC000
        foreach my $bank ( sort keys %$bank_bins ) {
            my $bank_size = $bank_bins->{ $bank }{'size'};
            push @lines, <<EOF_BANK1
    ld a,$bank		;; switch to bank $bank
    call bswitch
    ld a,0xff		;; load data operation
    ld de,$bank_size	;; number of bytes to load
    ld ix,0xc000	;; destination address
    scf
    call LD_BYTES	;; load block
    jp nc,to_basic
EOF_BANK1
;
        }

        # switch back to bank 0
        push @lines, <<EOF_BANK0
    ;; switch to bank 0 and load main binary
    xor a
    call bswitch
EOF_BANK0
;
    }

    # load main program code at base code address and start execution
    my $main_size = get_main_bin_size;
    push @lines, <<EOF_LOAD_MAIN
    ld a,0xff		;; load data operation
    ld de,$main_size	;; number of bytes to load
    ld ix,$main_code_start	;; destination address
    scf
    call LD_BYTES	;; load block
    jp nc,to_basic
EOF_LOAD_MAIN
;

    # load each sub at its LOAD_ADDRESS
    # this sort must be according to the order in which the SUBs were
    # defined in the GAME_CONFIG
    foreach my $sub ( sort {
            $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'}
            }keys %$sub_bins ) {

        my $sub_size = ( $sub_bins->{ $sub }{'compress'} ?
            $sub_bins->{ $sub }{'compressed_size'} :
            $sub_bins->{ $sub }{'size'}
        );
        my $sub_load_addr = sprintf( '0x%04x', $sub_bins->{ $sub }{'load_address'} );
        push @lines, <<EOF_LOAD_SUB
    ;; Load SUB '$sub'
    ld a,0xff	;; load data operation
    ld de,$sub_size	;; number of bytes to load
    ld ix,$sub_load_addr	;; destination address
    scf
    call LD_BYTES	;; load block
    jp nc,to_basic
EOF_LOAD_SUB
;
    }

    # restore the border after the last load, as the ROM's SA/LD-RET did
    # after each load (#297)
    push @lines, <<EOF_BORDER
    ;; restore the border colour from BORDCR
    ld a,(0x5c48)
    and 0x38
    rrca
    rrca
    rrca
    out (0xfe),a
EOF_BORDER
;

    # run each SUB in order
    # this sort must be according to the order in which the SUBs were
    # defined in the GAME_CONFIG
    my $some_subs_are_compressed = 0;
    my $some_subs_are_swapped = 0;
    foreach my $sub ( sort { 
            $sub_bins->{ $a }{'order'} <=> $sub_bins->{ $b }{'order'}
            } keys %$sub_bins ) {
        my $sub_load_addr = sprintf( '0x%04x', $sub_bins->{ $sub }{'load_address'} );
        my $sub_org_addr = sprintf( '0x%04x', $sub_bins->{ $sub }{'org_address'} );
        my $sub_run_addr = sprintf( '0x%04x', $sub_bins->{ $sub }{'run_address'} );
        my $sub_size = $sub_bins->{ $sub }{'size'};
        push @lines, "    ;; Run SUB '$sub' with ints disabled";

        if ( $sub_bins->{ $sub }{'compress'} ) {
            $some_subs_are_compressed++;
            push @lines, <<EOF_UNCOMPRESS
    ld hl,$sub_load_addr	;; decompress from $sub_load_addr to $sub_org_addr
    ld de,$sub_org_addr
    call dzx0_standard

    di
    call $sub_run_addr	;; run SUB
EOF_UNCOMPRESS
;
        } else {
            if ( $sub_load_addr ne $sub_org_addr ) {
                $some_subs_are_swapped++;
                push @lines, <<EOF_RUN_SUB2
    ld hl,$sub_load_addr	;; swap from $sub_load_addr to $sub_org_addr
    ld de,$sub_org_addr
    ld bc,$sub_size
    call memswap
EOF_RUN_SUB2
;
            }
            push @lines, <<EOF_RUN_SUB3
    di
    call $sub_run_addr
EOF_RUN_SUB3
;
            if ( $sub_load_addr ne $sub_org_addr ) {
                push @lines, <<EOF_RUN_SUB4
    ld hl,$sub_load_addr	;; swap it back
    ld de,$sub_org_addr
    ld bc,$sub_size
    call memswap
EOF_RUN_SUB4
;
            }
        }
    }

    # transfer control to main
    push @lines, <<EOF_JP_MAIN
    ;; Start execution
    di
    jp $main_code_start
EOF_JP_MAIN
;

    # output auxiliary functions for 128 mode
    if ( get_zx_target eq '128' ) {
        push @lines, <<EOF_BSWITCH
;; Switch memory bank at 0xC000
;;   A = bank to activate (0-7)
;;
;; We want USR0 mode: bits 0-2: bank number to map; bit 3: 0 (normal
;; screen); bit 4: 1 (48K ROM); bit 5: 0 (allow paging) => 0x10 | bank

bswitch:
    ;; we enter with ints already disabled
    ;; register A contains the bank to switch to
    and     0x07            ; get 3 low bits only
    or      0x10            ; set default for USR0 mode
    ld      bc,0x7ffd       ; set the port number
    out     (c),a           ; ...and select the new bank
    ret
EOF_BSWITCH
;
    }

    # output memswap function if needed
    if ( $some_subs_are_swapped ) {
        push @lines, <<EOF_MEMSWAP
;; Swap memory blocks
;;   BC = size
;;   DE = dst
;;   HL = src
memswap:
memswap_loop:
    ld a,(de)
    ldi
    dec hl
    ld (hl),a
    inc hl
    jp PE,memswap_loop
    ret
EOF_MEMSWAP
;
    }

    # output decompress function if needed
    if ( $some_subs_are_compressed ) {
        push @lines, <<EOF_COMPRESS
; -----------------------------------------------------------------------------
; ZX0 decoder by Einar Saukas
; "Standard" version (69 bytes only)
; -----------------------------------------------------------------------------
; Parameters:
;   HL: source address (compressed data)
;   DE: destination address (decompressing)
; -----------------------------------------------------------------------------

dzx0_standard:
        ld      bc, 0xffff               ; preserve default offset 1
        push    bc
        inc     bc
        ld      a, 0x80
dzx0s_literals:
        call    dzx0s_elias             ; obtain length
        ldir                            ; copy literals
        add     a, a                    ; copy from last offset or new offset?
        jr      c, dzx0s_new_offset
        call    dzx0s_elias             ; obtain length
dzx0s_copy:
        ex      (sp), hl                ; preserve source, restore offset
        push    hl                      ; preserve offset
        add     hl, de                  ; calculate destination - offset
        ldir                            ; copy from offset
        pop     hl                      ; restore offset
        ex      (sp), hl                ; preserve offset, restore source
        add     a, a                    ; copy from literals or new offset?
        jr      nc, dzx0s_literals
dzx0s_new_offset:
        call    dzx0s_elias             ; obtain offset MSB
        ex      af, af'
        pop     af                      ; discard last offset
        xor     a                       ; adjust for negative offset
        sub     c
        ret     z                       ; check end marker
        ld      b, a
        ex      af, af'
        ld      c, (hl)                 ; obtain offset LSB
        inc     hl
        rr      b                       ; last offset bit becomes first length bit
        rr      c
        push    bc                      ; preserve new offset
        ld      bc, 1                   ; obtain length
        call    nc, dzx0s_elias_backtrack
        inc     bc
        jr      dzx0s_copy
dzx0s_elias:
        inc     c                       ; interlaced Elias gamma coding
dzx0s_elias_loop:
        add     a, a
        jr      nz, dzx0s_elias_skip
        ld      a, (hl)                 ; load another group of 8 bits
        inc     hl
        rla
dzx0s_elias_skip:
        ret     c
dzx0s_elias_backtrack:
        add     a, a
        rl      c
        rl      b
        jr      dzx0s_elias_loop
; -----------------------------------------------------------------------------
EOF_COMPRESS
;
    }

    # tape load routine: the ROM's LD_BYTES without its exit through
    # SA/LD-RET, which enables interrupts (#297)
    push @lines, <<'EOF_LDBYTES'
;; Load a tape block with the ROM's LD_BYTES (0x0556) but not through its
;; exit SA/LD-RET (0x053F), which enables interrupts (EI at 0x054F): run its
;; prologue (0x0556-0x055C, less its DI: interrupts are already disabled)
;; and enter it at 0x0562, after its PUSH of SA/LD-RET, so that the ROM
;; returns here with interrupts still disabled.  Arguments as LD_BYTES:
;; A = flag byte, DE = length, IX = destination, carry set = load.  Returns
;; carry set if the block loaded, reset on a tape error or BREAK.
    defc LD_BYTES_ROM = 0x0562	;; ROM LD_BYTES past its prologue
LD_BYTES:
    inc d
    ex af,af'
    dec d
    ld a,0x0f
    out (0xfe),a
    jp LD_BYTES_ROM
EOF_LDBYTES
;

    # output auxiliary function for 128 mode
    push @lines, <<EOF_RETBAS
;; Return to BASIC, only in case of loading errors
to_basic:
    ld sp,(to_basic_sp)
    ei
    ret
to_basic_sp:
    defw 0
EOF_RETBAS
;

    # that's it, output the ASM program
    open my $asm, ">", $asm_loader
        or die "\n** Error: could not open $asm_loader for writing\n";
    foreach my $line ( @lines ) {
        printf $asm "%s\n", $line;
    }
}

##
## Main
##

# parse command options
# -i and -o: input bin dir and output file
# -t: build target, 48 or 128
# -s: add instructions to load an initial SCREEN$ (optional)
# -c: check that the assembled loader fits below the main binary, instead of
#     generating it (#273)
our( $opt_i, $opt_o, $opt_t, $opt_s, $opt_c );
getopts("i:o:t:sc:");
( ( defined( $opt_c ) or ( defined( $opt_i ) and defined( $opt_o ) ) ) and defined( $opt_t ) and ( $opt_t eq '48' or $opt_t eq '128' ) ) or
    die "usage: $0 -i <dataset_bin_dir> -o <output_dir> -t <48|128> [-s]\n" .
        "       $0 -c <asm_loader_bin> -t <48|128>\n";

$zx_target = $opt_t;

if ( defined( $opt_c ) ) {
    check_loader_size( $opt_c );
    exit 0;
}

my $loading_screen = $opt_s;

# if $lowmem_output_dir is not specified, use same as $output_dir
my ( $input_dir, $output_dir ) = ( $opt_i, $opt_o );

my $bank_bins = gather_bank_binaries( $input_dir );
my $sub_bins = gather_sub_binaries( $input_dir );

sanity_check_sub_binaries( $sub_bins ) or
    die "** Error: some SUB consistency checks failed\n";

generate_assembler_loader( $bank_bins, $sub_bins, $output_dir );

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

# jdspp.pl - JNEXT debugger script (.jds) preprocessor (TEST-PLAN.md 3.6, 3.10)
#
# usage: jdspp.pl --target 48|128 --map main.map [--banked-map banked_code.map]
#                 [--codeset-map N=codeset_N.map ...] [--bank-bins bank_bins.cfg]
#                 [--offsets offsets.c.lis] [--isr-lis interrupts.c.lis]
#                 [--guards u|i] [-I dir ...] [-o output.jds] input.jds
#
# 1. Expands '#include "file"' lines (recursively). Files are searched in the
#    -I directories in the order given (scenario directory first, then the
#    SHARED= directory); with no -I, in the directory of input.jds. A missing
#    file, a malformed include or any '#include' left over (JNEXT would take
#    it as a comment) is an error.
#
# 2. Replaces placeholders. Syntax:
#
#      @@[opt:][KIND:]SYM[+OFF][:FIELD]@@        and        @@isr_reti@@
#
#    KIND is 'banked' (banked engine code) or 'codesetN' (codeset N); without
#    it the symbol comes from main.map. On 48K both kinds resolve from main.map
#    (they are linked into the main binary). On 128K, 'banked' resolves from
#    the banked code map, in bank ENGINE_CODE_MEMORY_BANK (memory.h), and
#    'codesetN' from codeset N's map, in the bank bank_bins.cfg gives it.
#    SYM is the C name (no leading underscore) or the exact map name.
#    +OFF (decimal or 0x hex) is added to the symbol address.
#    FIELD selects what is written:
#      (none)  the address; on 128K for banked/codeset also ' page P', i.e. an
#              event filter ('on execute @@banked:hero_animate_and_move@@ do')
#      addr    the address only
#      page    the 8K page only (128K banked/codeset only): bank N at 0xC000 is
#              page 2N for 0xC000-0xDFFF and 2N+1 for 0xE000-0xFFFF, computed on
#              the final address (so SYM+OFF at or above 0xE000 is page 2N+1)
#    On 128K a home symbol at 0xC000 or above is in bank 0 (pages 0 and 1)
#    and is treated like a banked one: it gets the page filter too, since
#    banked code and codesets run at the same addresses in other banks.
#      end     the last address of function SYM
#      range   'START..END' of function SYM (plus ' page P' on 128K for
#              banked/codeset). A function ends just before the next function
#              symbol (a name starting with '_') of section code_compiler in
#              the same map; other labels ('l_' locals, inline asm labels) are
#              skipped; the last function ends at __code_compiler_tail - 1
#    opt:      if the symbol does not exist (or the codeset does not), the whole
#              rule holding the placeholder is dropped, and so is every
#              'enable LABEL' / 'disable LABEL' naming that rule's label. A
#              missing symbol without opt: is an error.
#    @@isr_reti@@ is the address of the RETI of the RAGE1 ISR: the address of
#              service_interrupt plus the RETI offset read from its listing.
#
#    Placeholders are replaced in rules, variable declarations and strings
#    (for ${...} interpolations), never in comments.
#
# 3. Prepends 'var OFF_x = N' / 'var SIZE_x = N' for every constant found in
#    the offsets listing (tests/lib/offsets.c compiled by offsets.sh).
#
# 4. With --guards, prepends the standard guards (TEST-PLAN.md 3.7), all
#    'disabled' and enabled by one rule at the first execution of
#    interrupt_enable_periodic_isr_tasks (the last call of init_program):
#      guard_panic   execute debug_panic -> stop (--guards u only: tier U builds
#                    have RAGE1_DEBUG=1 and a DEBUG_AREA; tier I runs games as
#                    shipped, --guards i)
#      guard_iv      write into the IM2 vector table, IV..IV+0x100 -> stop; the
#                    stack grows down towards it on every target, so this is
#                    also the stack overflow guard. IV: 128K iv_table_addr of
#                    etc/rage1-config.yml; 48K the IV_ADDR of
#                    engine/src/interrupts.c whose ISR_ADDR is the build's
#                    REGISTER_SP (as buildcheck.pl does)
#      guard_code_N  write into a code section of main.map (__code_*_head/_tail
#                    and __CODE_head/_tail, except code_crt_common, which holds
#                    variables) -> stop; on 128K the parts at 0xC000 and above
#                    get the page filter of bank 0; the self-modifying bytes of
#                    @smc_allow are left out
#      guard_jump0   execute 0x0000 -> stop
#
# 5. Fails when an 'on execute' symbol (@sym, or a placeholder without offset)
#    shares its address with l_ret or another '_' symbol, one of the two a C
#    function (#492, TEST-PLAN.md 3.6): the hook would also fire for that
#    function. A comment line '; alias-ok: NAME ...' ('*': any) right before
#    the rule allows the names it lists.
#
# Errors are reported as 'jdspp: FILE:LINE: message' and exit status 1.

use strict;
use warnings;
use utf8;

use Getopt::Long;
use File::Basename;
use File::Spec;
use FindBin;
use Cwd ();

my ( $target, $main_map_file, $banked_map_file, @codeset_map_args, $bank_bins_file,
    $offsets_file, $isr_lis_file, @include_dirs, $output_file, $guards );

GetOptions(
    'target=s'      => \$target,
    'map=s'         => \$main_map_file,
    'banked-map=s'  => \$banked_map_file,
    'codeset-map=s' => \@codeset_map_args,
    'bank-bins=s'   => \$bank_bins_file,
    'offsets=s'     => \$offsets_file,
    'isr-lis=s'     => \$isr_lis_file,
    'I=s'           => \@include_dirs,
    'o=s'           => \$output_file,
    'guards=s'      => \$guards,
) or usage();

usage() if ( scalar( @ARGV ) != 1 );
my $input_file = $ARGV[0];
defined( $target ) and ( $target eq '48' or $target eq '128' )
    or fatal( "--target must be 48 or 128" );
defined( $main_map_file ) or fatal( "--map is required" );
!defined( $guards ) or $guards eq 'u' or $guards eq 'i'
    or fatal( "--guards must be u (tier U: with the panic guard) or i (tier I: without it)" );

my %codeset_map_file;
foreach my $arg ( @codeset_map_args ) {
    $arg =~ /^(\d+)=(.+)$/ or fatal( "--codeset-map must be N=FILE, not '$arg'" );
    $codeset_map_file{ $1 } = $2;
}

sub usage {
    print STDERR "usage: jdspp.pl --target 48|128 --map main.map [--banked-map FILE] [--codeset-map N=FILE ...]\n"
        . "                 [--bank-bins FILE] [--offsets FILE] [--isr-lis FILE] [--guards u|i] [-I DIR ...]\n"
        . "                 [-o OUT] INPUT.jds\n";
    exit 1;
}

sub fatal {
    my $msg = shift;
    print STDERR "jdspp: $msg\n";
    exit 1;
}

######################################################################
# Map files
######################################################################

# a z88dk map line:
# _name = $ABCD ; addr, public, , module, section, file:line
sub read_map {
    my $file = shift;
    open( my $fh, '<', $file ) or fatal( "cannot open map file $file: $!" );
    my %sym;        # name => { addr, section, type, name } (undef value: ambiguous)
    my %cname;      # C name (no leading underscore) => same
    my @functions;  # code_compiler function symbols: [ addr, name ]
    my $tail;       # __code_compiler_tail
    my @all;        # every entry, in map order (names may repeat)
    while ( my $line = <$fh> ) {
        $line =~ /^(\S+)\s*=\s*\$([0-9A-Fa-f]{1,8})\s*;\s*(.*)$/ or next;
        my ( $name, $addr, $rest ) = ( $1, hex( $2 ), $3 );
        my @f = map { s/^\s+|\s+$//gr } split( /,/, $rest, -1 );
        my ( $type, $module, $section, $where ) = ( $f[0] // '', $f[3] // '', $f[4] // '', $f[5] // '' );
        $tail = $addr if ( $name eq '__code_compiler_tail' );
        my $entry = { addr => $addr, section => $section, type => $type, name => $name, module => $module, where => $where };
        push @all, $entry;
        add_sym( \%sym, $name, $entry );
        # C symbols are also written without their leading underscore
        add_sym( \%cname, substr( $name, 1 ), $entry ) if ( $name =~ /^_/ and $where =~ /\.c:\d+$/ );
        push @functions, [ $addr, $name ]
            if ( $type eq 'addr' and $section eq 'code_compiler' and $name =~ /^_/ );
    }
    close $fh;
    # exact map names win over C names
    exists( $sym{ $_ } ) or $sym{ $_ } = $cname{ $_ } foreach keys %cname;
    @functions = sort { $a->[0] <=> $b->[0] } @functions;
    return { file => $file, sym => \%sym, functions => \@functions, tail => $tail, all => \@all };
}

# a name defined twice at different addresses is ambiguous (undef)
sub add_sym {
    my ( $h, $n, $entry ) = @_;
    if ( exists $h->{ $n } ) {
        $h->{ $n } = undef if ( defined( $h->{ $n } ) and $h->{ $n }{'addr'} != $entry->{'addr'} );
        return;
    }
    $h->{ $n } = $entry;
}

my %map_cache;

sub get_map {
    my $file = shift;
    $map_cache{ $file } //= read_map( $file );
    return $map_cache{ $file };
}

# bank_bins.cfg: "<type> <bank_num> <path> <codesets/datasets>"
sub codeset_bank {
    my $num = shift;
    defined( $bank_bins_file ) or return ( undef, "--bank-bins is needed for codeset placeholders on 128K" );
    open( my $fh, '<', $bank_bins_file ) or fatal( "cannot open $bank_bins_file: $!" );
    while ( my $line = <$fh> ) {
        next if ( $line =~ /^\s*(#|$)/ );
        my ( $type, $bank, $path, @items ) = split( ' ', $line );
        next unless ( defined( $type ) and $type eq 'codeset' );
        if ( grep { $_ eq $num } @items ) {
            close $fh;
            return ( $bank, undef );
        }
    }
    close $fh;
    return ( undef, "codeset $num is not in $bank_bins_file" );
}

sub engine_code_bank {
    my $h = File::Spec->catfile( $FindBin::Bin, '..', '..', 'engine', 'include', 'rage1', 'memory.h' );
    open( my $fh, '<', $h ) or fatal( "cannot open $h: $!" );
    while ( my $line = <$fh> ) {
        if ( $line =~ /^\s*#\s*define\s+ENGINE_CODE_MEMORY_BANK\s+(\d+)/ ) {
            close $fh;
            return $1;
        }
    }
    close $fh;
    fatal( "ENGINE_CODE_MEMORY_BANK not found in $h" );
}

######################################################################
# ISR RETI offset and offsets listing
######################################################################

# listing line: "   989  0048  ed4d              	reti"
sub isr_reti_offset {
    defined( $isr_lis_file ) or return ( undef, "--isr-lis is needed for \@\@isr_reti\@\@" );
    open( my $fh, '<', $isr_lis_file ) or fatal( "cannot open $isr_lis_file: $!" );
    my ( $in_isr, $start );
    while ( my $line = <$fh> ) {
        if ( $line =~ /^\s*\d+\s+_service_interrupt:\s*$/ ) {
            $in_isr = 1;
            next;
        }
        next unless $in_isr;
        last if ( $line =~ /^\s*\d+\s+\w+:\s*$/ );    # next label: no RETI found
        next unless ( $line =~ /^\s*\d+\s+([0-9a-f]{4})\s+([0-9a-f]+)\s+(\w+)/ );
        my ( $addr, $mnemonic ) = ( hex( $1 ), lc( $3 ) );
        $start //= $addr;
        if ( $mnemonic eq 'reti' ) {
            close $fh;
            return ( $addr - $start, undef );
        }
    }
    close $fh;
    return ( undef, "no RETI found after _service_interrupt in $isr_lis_file" );
}

# listing lines: "_OFF_HERO_LIVES:" followed by "  784  000c  2900   DEFW +0x0029"
sub read_offsets {
    my $file = shift;
    open( my $fh, '<', $file ) or fatal( "cannot open offsets listing $file: $!" );
    my ( @vars, $pending );
    while ( my $line = <$fh> ) {
        if ( $line =~ /^\s*\d+\s+_((?:OFF|SIZE)_\w+):\s*$/ ) {
            fatal( "$file: no DEFW after _$pending" ) if defined $pending;
            $pending = $1;
            next;
        }
        if ( defined( $pending ) and $line =~ /\bDEFW\s+\+?(0x[0-9A-Fa-f]+|\d+)\s*$/i ) {
            my $v = $1;
            push @vars, [ $pending, ( $v =~ /^0x/i ? hex( $v ) : $v ) ];
            undef $pending;
        }
    }
    close $fh;
    fatal( "$file: no DEFW after _$pending" ) if defined $pending;
    fatal( "$file: no OFF_/SIZE_ constants found" ) unless @vars;
    return @vars;
}

######################################################################
# #include expansion
######################################################################

my @src_lines;    # [ text, file, line ]

sub find_include {
    my ( $name, $from ) = @_;
    return ( -f $name ? $name : undef ) if File::Spec->file_name_is_absolute( $name );
    my @dirs = @include_dirs ? @include_dirs : ( dirname( $input_file ) );
    foreach my $d ( @dirs ) {
        my $p = File::Spec->catfile( $d, $name );
        return $p if -f $p;
    }
    return undef;
}

sub expand_file {
    my ( $file, $stack ) = @_;
    my $real = Cwd::abs_path( $file ) // $file;
    fatal( "#include loop: " . join( ' -> ', @$stack, $file ) ) if grep { $_ eq $real } map { Cwd::abs_path( $_ ) // $_ } @$stack;
    open( my $fh, '<', $file ) or fatal( "cannot open $file: $!" );
    my $n = 0;
    while ( my $line = <$fh> ) {
        $n++;
        $line =~ s/\r?\n$//;
        if ( $line =~ /^\s*#\s*include\b/ ) {
            $line =~ /^\s*#include\s+"([^"]+)"\s*$/
                or fatal( "$file:$n: malformed #include (expected #include \"file\")" );
            my $name = $1;
            my $path = find_include( $name, $file )
                // fatal( "$file:$n: #include file \"$name\" not found in " . join( ', ', @include_dirs ? @include_dirs : dirname( $input_file ) ) );
            expand_file( $path, [ @$stack, $file ] );
            next;
        }
        push @src_lines, [ $line, $file, $n ];
    }
    close $fh;
}

expand_file( $input_file, [] );

my $text = join( '', map { $_->[0] . "\n" } @src_lines );

# position -> "file:line" for error messages
my @line_starts;
{
    my $pos = 0;
    foreach my $l ( @src_lines ) {
        push @line_starts, $pos;
        $pos += length( $l->[0] ) + 1;
    }
}

sub where {
    my $pos = shift;
    my ( $lo, $hi ) = ( 0, $#line_starts );
    while ( $lo < $hi ) {
        my $mid = int( ( $lo + $hi + 1 ) / 2 );
        if ( $line_starts[ $mid ] <= $pos ) { $lo = $mid } else { $hi = $mid - 1 }
    }
    return $src_lines[ $lo ][1] . ':' . $src_lines[ $lo ][2];
}

sub error_at {
    my ( $pos, $msg ) = @_;
    fatal( where( $pos ) . ": $msg" );
}

######################################################################
# Tokenizer
######################################################################

# token: { type => word|sym|num|punct|ph, text, start, end }
# strings and comments produce no tokens, except placeholders inside strings
my @tokens;
{
    my $len = length( $text );
    pos( $text ) = 0;
    while ( pos( $text ) < $len ) {
        my $start = pos( $text );
        if ( $text =~ /\G\s+/gc ) {
            next;
        }
        if ( $text =~ /\G(;|\/\/|#)([^\n]*)/gc ) {
            error_at( $start, "#include left in the output (malformed or not at the start of a line)" )
                if ( $1 eq '#' and $2 =~ /^\s*include\b/ );
            next;
        }
        if ( $text =~ /\G"([^"\n]*)("?)/gc ) {
            my ( $body, $body_start ) = ( $1, $start + 1 );
            while ( $body =~ /(\@\@.*?\@\@)/g ) {
                push @tokens, { type => 'ph', text => $1,
                    start => $body_start + $-[1], end => $body_start + $+[1] };
            }
            next;
        }
        if ( $text =~ /\G\@\@/gc ) {
            $text =~ /\G([^\s\@]*)\@\@/gc
                or error_at( $start, "unterminated placeholder" );
            push @tokens, { type => 'ph', text => "\@\@$1\@\@", start => $start, end => pos( $text ) };
            next;
        }
        if ( $text =~ /\G(\@[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*)/gc ) {
            push @tokens, { type => 'sym', text => $1, start => $start, end => pos( $text ) };
            next;
        }
        if ( $text =~ /\G([A-Za-z_][A-Za-z0-9_]*)/gc ) {
            push @tokens, { type => 'word', text => $1, start => $start, end => pos( $text ) };
            next;
        }
        if ( $text =~ /\G(0x[0-9A-Fa-f]+|0b[01]+|\$[0-9A-Fa-f]+|\d+)/gc ) {
            push @tokens, { type => 'num', text => $1, start => $start, end => pos( $text ) };
            next;
        }
        if ( $text =~ /\G(\.\.|==|!=|<=|>=|<<|>>|.)/gcs ) {
            push @tokens, { type => 'punct', text => $1, start => $start, end => pos( $text ) };
            next;
        }
    }
}

######################################################################
# Top-level structure: variable declarations and rules
######################################################################

sub is_word { my ( $i, $w ) = @_; return ( $i <= $#tokens and $tokens[$i]{type} eq 'word' and $tokens[$i]{text} eq $w ) }
sub is_label_start { my $i = shift; return ( $i < $#tokens and $tokens[$i]{type} eq 'word' and $tokens[$i+1]{type} eq 'punct' and $tokens[$i+1]{text} eq ':' ) }

# items: { kind => 'var'|'rule', first, last (token indexes), label }
my @items;
{
    my $i = 0;
    while ( $i <= $#tokens ) {
        my $first = $i;
        if ( is_word( $i, 'var' ) ) {
            $i++;
            while ( $i <= $#tokens and not( is_word( $i, 'var' ) or is_word( $i, 'disabled' )
                    or is_word( $i, 'on' ) or is_label_start( $i ) ) ) {
                $i++;
            }
            push @items, { kind => 'var', first => $first, last => $i - 1 };
            next;
        }
        my $label;
        $i++ if is_word( $i, 'disabled' );
        if ( is_label_start( $i ) ) {
            $label = $tokens[$i]{text};
            $i += 2;
        }
        is_word( $i, 'on' )
            or error_at( $tokens[$i]{start} // length( $text ), "expected 'var' or a rule, found '" . ( $tokens[$i]{text} // 'end of file' ) . "'" );
        $i++ while ( $i <= $#tokens and not is_word( $i, 'do' ) );
        $i <= $#tokens or error_at( $tokens[$first]{start}, "rule without 'do'" );
        my $depth = 1;
        $i++;
        while ( $i <= $#tokens ) {
            $depth++ if is_word( $i, 'if' );
            $depth-- if is_word( $i, 'end' );
            last if ( $depth == 0 );
            $i++;
        }
        $i <= $#tokens or error_at( $tokens[$first]{start}, "rule without 'end'" );
        push @items, { kind => 'rule', first => $first, last => $i, label => $label };
        $i++;
    }
}

######################################################################
# Placeholder resolution
######################################################################

my ( $engine_bank, $isr_reti );
my %hook_sym;    # token start => [ map, entry ] of a placeholder naming a symbol's start

# returns ( replacement text ) or ( undef, reason ) when the symbol is missing;
# dies on errors that opt: never hides
sub resolve {
    my ( $ph, $pos ) = @_;
    if ( $ph eq '@@isr_reti@@' ) {
        if ( not defined $isr_reti ) {
            my ( $off, $err ) = isr_reti_offset();
            defined( $off ) or error_at( $pos, $err );
            my $s = get_map( $main_map_file )->{sym}{'service_interrupt'}
                or error_at( $pos, "service_interrupt not found in $main_map_file" );
            $isr_reti = $s->{addr} + $off;
        }
        return ( sprintf( '0x%04X', $isr_reti ) );
    }
    $ph =~ /^\@\@(opt:)?(?:(banked|codeset(\d+)):)?(\w+)(?:\+(0x[0-9A-Fa-f]+|\d+))?(?::(addr|page|end|range))?\@\@$/
        or error_at( $pos, "malformed placeholder $ph" );
    my ( $opt, $kind, $codeset, $name, $off, $field ) = ( $1, $2 // 'home', $3, $4, $5, $6 // '' );
    $off = defined( $off ) ? ( $off =~ /^0x/i ? hex( $off ) : $off ) : 0;
    error_at( $pos, "$ph: an offset cannot be used with :$field" ) if ( $off and ( $field eq 'end' or $field eq 'range' ) );

    # which map, which bank
    my ( $map_file, $bank );
    if ( $kind eq 'home' or $target eq '48' ) {
        $map_file = $main_map_file;
    } elsif ( $kind eq 'banked' ) {
        defined( $banked_map_file ) or error_at( $pos, "$ph: --banked-map is needed on 128K" );
        $map_file = $banked_map_file;
        $bank = ( $engine_bank //= engine_code_bank() );
    } else {
        $map_file = $codeset_map_file{ $codeset };
        return ( undef, "codeset $codeset has no map" ) unless defined $map_file;
        my $err;
        ( $bank, $err ) = codeset_bank( $codeset );
        defined( $bank ) or error_at( $pos, "$ph: $err" );
    }
    my $map = get_map( $map_file );
    exists( $map->{sym}{ $name } ) or return ( undef, "symbol $name not in $map_file" );
    my $s = $map->{sym}{ $name } // error_at( $pos, "$ph: symbol $name is ambiguous in $map_file" );
    $hook_sym{ $pos } = [ $map, $s ] if ( not $off and ( $field eq '' or $field eq 'addr' or $field eq 'range' ) );
    my $addr = $s->{addr} + $off;
    error_at( $pos, "$ph: address beyond 0xFFFF" ) if ( $addr > 0xFFFF );
    # 128K home code and data at 0xC000 and above live in bank 0, the bank
    # paged in at 0xC000 while home code runs; banked code and codesets run at
    # the same addresses in other banks, so these need the page filter too
    $bank = 0 if ( $target eq '128' and $kind eq 'home' and $addr >= 0xC000 );

    my $page_of = sub {
        my $a = shift;
        error_at( $pos, sprintf( "%s: address 0x%04X is not in the 0xC000 window", $ph, $a ) ) if ( $a < 0xC000 );
        return 2 * $bank + ( $a - 0xC000 >= 0x2000 ? 1 : 0 );
    };

    my $end;
    if ( $field eq 'end' or $field eq 'range' ) {
        $s->{section} eq 'code_compiler'
            or error_at( $pos, "$ph: $s->{name} is not a function of section code_compiler" );
        my ( $next ) = grep { $_->[0] > $addr } @{ $map->{functions} };
        if ( defined $next ) {
            $end = $next->[0] - 1;
        } else {
            defined( $map->{tail} ) or error_at( $pos, "$ph: __code_compiler_tail not in $map_file" );
            $end = $map->{tail} - 1;
        }
    }

    if ( $field eq 'addr' ) {
        return ( sprintf( '0x%04X', $addr ) );
    } elsif ( $field eq 'page' ) {
        defined( $bank ) or error_at( $pos, "$ph: :page needs a banked or codeset symbol, or a home symbol at 0xC000 or above, on 128K" );
        return ( $page_of->( $addr ) );
    } elsif ( $field eq 'end' ) {
        return ( sprintf( '0x%04X', $end ) );
    } elsif ( $field eq 'range' ) {
        my $r = sprintf( '0x%04X..0x%04X', $addr, $end );
        if ( defined $bank ) {
            my $p = $page_of->( $addr );
            $p == $page_of->( $end )
                or error_at( $pos, sprintf( "%s: function 0x%04X..0x%04X crosses 0xE000 (two pages)", $ph, $addr, $end ) );
            $r .= " page $p";
        }
        return ( $r );
    }
    return ( defined( $bank ) ? sprintf( '0x%04X page %d', $addr, $page_of->( $addr ) ) : sprintf( '0x%04X', $addr ) );
}

my @edits;    # [ start, end, replacement ]
my %dropped_labels;

foreach my $item ( @items ) {
    my @phs = grep { $tokens[$_]{type} eq 'ph' } ( $item->{first} .. $item->{last} );
    my ( @item_edits, $drop_reason );
    foreach my $t ( @phs ) {
        my $tok = $tokens[$t];
        my ( $rep, $missing ) = resolve( $tok->{text}, $tok->{start} );
        if ( not defined $rep ) {
            error_at( $tok->{start}, "$tok->{text}: $missing" ) unless ( $tok->{text} =~ /^\@\@opt:/ );
            error_at( $tok->{start}, "$tok->{text}: \@\@opt: is only allowed inside rules ($missing)" )
                if ( $item->{kind} eq 'var' );
            $drop_reason = $missing;
            last;
        }
        push @item_edits, [ $tok->{start}, $tok->{end}, $rep ];
    }
    if ( defined $drop_reason ) {
        $item->{dropped} = 1;
        $dropped_labels{ $item->{label} } = 1 if defined $item->{label};
        push @edits, [ $tokens[ $item->{first} ]{start}, $tokens[ $item->{last} ]{end},
            "; jdspp: rule " . ( $item->{label} // '' ) . " dropped ($drop_reason)\n" ];
    } else {
        push @edits, @item_edits;
    }
}

# drop "enable L" / "disable L" naming a dropped rule
foreach my $item ( grep { $_->{kind} eq 'rule' and not $_->{dropped} } @items ) {
    for ( my $i = $item->{first}; $i < $item->{last}; $i++ ) {
        next unless ( is_word( $i, 'enable' ) or is_word( $i, 'disable' ) );
        my $l = $tokens[ $i + 1 ];
        next unless ( $l->{type} eq 'word' and $dropped_labels{ $l->{text} } );
        push @edits, [ $tokens[$i]{start}, $l->{end}, '' ];
    }
}

######################################################################
# Aliased execute hooks (#492)
######################################################################

# other symbols at the address of map entry $s that make an execute hook on
# it fire for unrelated code: l_ret, or a '_' symbol when either of the two
# is a C function (z88dk 2.5 gives every empty C function the address of
# l_ret, and a function that only tail-calls another the address of that
# one); pairs of asm labels (asm_x / _x_fastcall entry points of one library
# function) are not reported
sub hook_aliases {
    my ( $map, $s ) = @_;
    my $is_c = sub { $_[0]{name} =~ /^_/ and $_[0]{where} =~ /\.c:\d+$/ };
    my %seen;
    return grep { !$seen{ $_ }++ } map { $_->{name} } grep {
        $_->{addr} == $s->{addr} and $_->{type} eq 'addr' and $_->{name} ne $s->{name}
            and ( $_->{name} eq 'l_ret' or ( $_->{name} =~ /^_/ and ( $is_c->( $s ) or $is_c->( $_ ) ) ) )
    } @{ $map->{all} };
}

{
    my $prev_end = 0;
    foreach my $item ( @items ) {
        my ( $first, $last ) = ( $item->{first}, $item->{last} );
        my $before = substr( $text, $prev_end, $tokens[ $first ]{start} - $prev_end );
        $prev_end = $tokens[ $last ]{end};
        next if ( $item->{kind} ne 'rule' or $item->{dropped} );
        my $i = $first;
        $i++ until is_word( $i, 'on' );
        next unless is_word( $i + 1, 'execute' );
        # '; alias-ok: NAME ...' (or '*') in the comments before the rule
        my %ok;
        $ok{ $_ } = 1 foreach map { split ' ' } $before =~ /^\s*;\s*alias-ok:([^\n]*)$/mg;
        for ( $i += 2; $i <= $last and not( is_word( $i, 'once' ) or is_word( $i, 'when' ) or is_word( $i, 'do' ) ); $i++ ) {
            my $tok = $tokens[ $i ];
            my ( $map, $s );
            if ( $tok->{type} eq 'ph' ) {
                ( $map, $s ) = @{ $hook_sym{ $tok->{start} } // next };
            } elsif ( $tok->{type} eq 'sym' and $tok->{text} =~ /^\@(\w+)$/ ) {
                # resolved by JNEXT in main.map
                $map = get_map( $main_map_file );
                $s = $map->{sym}{ $1 } // $map->{sym}{ "_$1" } // next;
            } else {
                next;
            }
            my @bad = grep { !( $ok{'*'} or $ok{ $_ } or $ok{ s/^_//r } ) } hook_aliases( $map, $s );
            error_at( $tok->{start}, sprintf( "execute hook %s: %s shares its address 0x%04X with %s in %s, so the hook also fires"
                . " when they run (#492): filter its callers or hook another symbol; if harmless, list them in a"
                . " '; alias-ok: NAME ...' comment before the rule", $tok->{text}, $s->{name}, $s->{addr},
                join( ', ', @bad ), $map->{file} ) ) if @bad;
        }
    }
}


######################################################################
# Standard guards (TEST-PLAN.md 3.7)
######################################################################

# Self-modifying code allowed to write into code sections: [ module, label,
# offset, length ] of the patched bytes; a label instead of a length ends the
# range just before that label of the same module. A listed module that is
# linked but lacks the label is an error (the list is stale).
my @smc_allow = (
    [ 'jsp_dtt_asm', 'smc_bit_set_res_bit',     1, 1 ],    # add a,N: N selects SET/RES/BIT
    [ 'jsp_dtt_asm', 'smc_bit_number',          1, 1 ],    # set b,(hl): second opcode byte
    [ 'jsp_ftt_asm', 'ftt_smc_bit_set_res_bit', 1, 1 ],
    [ 'jsp_ftt_asm', 'ftt_smc_bit_number',      1, 1 ],
);

sub repo_file { return File::Spec->catfile( $FindBin::Bin, '..', '..', @_ ) }

sub slurp {
    my $f = shift;
    open( my $fh, '<', $f ) or fatal( "cannot open $f: $!" );
    local $/;
    my $c = <$fh>;
    close $fh;
    return $c;
}

sub map_const {
    my ( $map, $name ) = @_;
    my ( $e ) = grep { $_->{name} eq $name } @{ $map->{all} };
    defined( $e ) or fatal( "guards: $name not found in $map->{file}" );
    return $e->{addr};
}

sub iv_table_addr {
    my $map = shift;
    if ( $target eq '128' ) {
        require YAML;
        my $cfg_file = repo_file( 'etc', 'rage1-config.yml' );
        my $cfg = eval { YAML::LoadFile( $cfg_file ) } or fatal( "guards: cannot read $cfg_file: $@" );
        my $iv = $cfg->{'interrupts_128'}{'iv_table_addr'} // fatal( "guards: no interrupts_128.iv_table_addr in $cfg_file" );
        return ( $iv =~ /^0x/i ? hex( $iv ) : $iv );
    }
    # 48K: no build output states it; interrupts.c defines one IV_ADDR/ISR_ADDR
    # pair per sprite engine, and the stack top (REGISTER_SP) is the ISR address
    my $sp  = map_const( $map, 'REGISTER_SP' );
    my $src_file = repo_file( 'engine', 'src', 'interrupts.c' );
    my $src = slurp( $src_file );
    my $ptr = qr/\(\s*\(\s*unsigned char\s*\*\s*\)\s*(0x[0-9a-fA-F]+)\s*\)/;
    my @iv  = $src =~ /^\s*#define\s+IV_ADDR\s+$ptr/mg;
    my @isr = $src =~ /^\s*#define\s+ISR_ADDR\s+$ptr/mg;
    my @match = grep { hex( $isr[$_] ) == $sp } 0 .. $#isr;
    ( @iv == @isr and @match == 1 )
        or fatal( sprintf( "guards: no unique 48K IV_ADDR/ISR_ADDR pair for REGISTER_SP 0x%04X in %s", $sp, $src_file ) );
    return hex( $iv[ $match[0] ] );
}

# [ lo, hi ] inclusive ranges minus the allowed bytes
sub subtract_bytes {
    my ( $lo, $hi, @bytes ) = @_;
    my @r;
    foreach my $b ( sort { $a <=> $b } grep { $_ >= $lo and $_ <= $hi } @bytes ) {
        push @r, [ $lo, $b - 1 ] if ( $b > $lo );
        $lo = $b + 1;
    }
    push @r, [ $lo, $hi ] if ( $lo <= $hi );
    return @r;
}

# '0xA..0xB' plus the page filter on 128K at 0xC000+, one item per page
sub range_filters {
    my ( $lo, $hi ) = @_;
    return ( sprintf( '0x%04X..0x%04X', $lo, $hi ) ) if ( $target eq '48' );
    my @f;
    foreach my $cut ( [ 0x0000, 0xBFFF, undef ], [ 0xC000, 0xDFFF, 0 ], [ 0xE000, 0xFFFF, 1 ] ) {
        my ( $a, $b ) = ( ( $lo > $cut->[0] ? $lo : $cut->[0] ), ( $hi < $cut->[1] ? $hi : $cut->[1] ) );
        next if ( $a > $b );
        push @f, sprintf( '0x%04X..0x%04X', $a, $b ) . ( defined( $cut->[2] ) ? " page $cut->[2]" : '' );
    }
    return @f;
}

# an execute filter for one home address: bank 0 page filter at 0xC000+ on 128K
sub home_addr_filter {
    my $a = shift;
    return sprintf( '0x%04X', $a ) . ( ( $target eq '128' and $a >= 0xC000 ) ? ' page ' . ( $a >= 0xE000 ? 1 : 0 ) : '' );
}

sub guard_rules {
    my $map = get_map( $main_map_file );
    my $sym_addr = sub {
        my $n = shift;
        my $s = $map->{sym}{ $n } or fatal( "guards: $n not found (or ambiguous) in $main_map_file" . ( shift // '' ) );
        return $s->{addr};
    };
    my ( @rules, @labels );
    my $rule = sub {
        my ( $label, $event, $log, $stop ) = @_;
        push @labels, $label;
        push @rules, "disabled $label: on $event do\n    log \"GUARD $log\"\n    stop \"guard: $stop\"\nend\n";
    };

    if ( $guards eq 'u' ) {
        my $p = $sym_addr->( 'debug_panic', ': tier U builds need RAGE1_DEBUG=1 and a DEBUG_AREA' );
        $rule->( 'guard_panic', 'execute ' . home_addr_filter( $p ),
            'debug_panic code=${stack[1] & 0xFF} called from ${stack[0]:x4}', 'engine panic (debug_panic)' );
    }

    my $iv = iv_table_addr( $map );
    my $sp = map_const( $map, 'REGISTER_SP' );
    ( $sp > $iv + 0x101 and $sp <= $iv + 0x200 )
        or fatal( sprintf( "guards: stack top 0x%04X does not grow down onto the IV table 0x%04X..0x%04X", $sp, $iv, $iv + 0x100 ) );
    $rule->( 'guard_iv', sprintf( 'write 0x%04X..0x%04X', $iv, $iv + 0x100 ),
        'IV table write ${ADDR:x4} <- ${VALUE:x2} PC=${PC:x4} SP=${SP:x4}',
        'write into the IM2 vector table (corruption or stack overflow)' );

    # allowed self-modifying bytes
    my @allowed;
    foreach my $a ( @smc_allow ) {
        my ( $module, $label, $off, $len ) = @$a;
        next unless grep { $_->{module} eq $module } @{ $map->{all} };
        my ( $e ) = grep { $_->{module} eq $module and $_->{name} eq $label } @{ $map->{all} };
        defined( $e ) or fatal( "guards: SMC label $label of module $module not found in $main_map_file" );
        if ( $len !~ /^\d+$/ ) {
            my ( $end ) = grep { $_->{module} eq $module and $_->{name} eq $len } @{ $map->{all} };
            defined( $end ) or fatal( "guards: SMC label $len of module $module not found in $main_map_file" );
            $len = $end->{addr} - $e->{addr} - $off;
        }
        push @allowed, map { $e->{addr} + $off + $_ } 0 .. $len - 1;
    }

    my ( %head, %tail );
    foreach my $e ( @{ $map->{all} } ) {
        $head{ $1 } = $e->{addr} if ( $e->{name} =~ /^__(code_\w+|CODE)_head$/ );
        $tail{ $1 } = $e->{addr} if ( $e->{name} =~ /^__(code_\w+|CODE)_tail$/ );
    }
    my @sections = sort { $head{ $a } <=> $head{ $b } or $a cmp $b }
        grep { $_ ne 'code_crt_common' and defined( $tail{ $_ } ) and $tail{ $_ } > $head{ $_ } } keys %head;
    @sections or fatal( "guards: no code sections in $main_map_file" );
    my $n = 0;
    foreach my $sec ( @sections ) {
        foreach my $r ( subtract_bytes( $head{ $sec }, $tail{ $sec } - 1, @allowed ) ) {
            foreach my $f ( range_filters( @$r ) ) {
                $rule->( 'guard_code_' . ( ++$n ), "write $f",
                    "code write $sec \${ADDR:x4} <- \${VALUE:x2} PC=\${PC:x4} PAGE=\${PAGE}", "write into code section $sec" );
            }
        }
    }

    $rule->( 'guard_jump0', 'execute 0x0000', 'execution at 0x0000 SP=${SP:x4} stack=${stack[0]:x4}', 'jump to 0x0000' );

    my $arm = $sym_addr->( 'interrupt_enable_periodic_isr_tasks' );
    return "; standard guards (TEST-PLAN.md 3.7), armed at interrupt_enable_periodic_isr_tasks\n"
        . join( '', @rules )
        . 'on execute ' . home_addr_filter( $arm ) . " once do\n"
        . join( '', map { "    enable $_\n" } @labels )
        . "end\n";
}

######################################################################
# Output
######################################################################

my $out = $text;
foreach my $e ( sort { $b->[0] <=> $a->[0] } @edits ) {
    substr( $out, $e->[0], $e->[1] - $e->[0] ) = $e->[2];
}

my $header = "; generated by jdspp.pl from $input_file - do not edit\n";
if ( defined $offsets_file ) {
    $header .= "var $_->[0] = $_->[1]\n" foreach read_offsets( $offsets_file );
}
$header .= guard_rules() if defined $guards;

my $ofh;
if ( defined $output_file ) {
    open( $ofh, '>', $output_file ) or fatal( "cannot write $output_file: $!" );
} else {
    $ofh = \*STDOUT;
}
print $ofh $header, $out;
close $ofh if defined $output_file;
exit 0;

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

# T-lib-03 (TEST-PLAN.md 5.6): tests/lib/jdspp.pl on fixture maps.
#
# Fixtures in fixtures/lib-03/<target>/ come from real builds
# (make clean build target_game=games/<game> RAGE1_DEBUG=1):
# 48-sp1 = minimal, 48-jsp = minimal_jsp, 128-sp1 = default,
# 128-jsp = default_jsp. To keep them small they are trimmed, never edited:
#   *.map            lines of section code_compiler, the __code_compiler_head/
#                    size/tail constants and the data symbols _game_state,
#                    _current_time, _canary, _codeset_functions; for the
#                    standard guards (task 5) also the __<section>_head/_tail
#                    constants of every code section (__code_*, __CODE) and
#                    REGISTER_SP, appended from a rebuild whose maps hold every
#                    line above unchanged
#   interrupts.c.lis engine/src/interrupts.c.lis from the IM2_DEFINE_ISR line
#                    to the _init_interrupts label
#   offsets.c.lis    tests/lib/offsets.sh output: the _OFF_/_SIZE_ labels and
#                    their DEFW lines
#   bank_bins.cfg    build/generated/bank_bins.cfg (128K)

use strict;
use warnings;

use Test::More;
use File::Temp qw( tempdir );
use File::Spec;
use File::Path qw( make_path );
use FindBin;

my $jdspp = File::Spec->catfile( $FindBin::Bin, '..', 'lib', 'jdspp.pl' );
my $fix   = File::Spec->catfile( $FindBin::Bin, 'fixtures', 'lib-03' );
my $tmp   = tempdir( CLEANUP => 1 );

# jdspp arguments for a fixture target
sub fixture_args {
    my $t = shift;
    my $d = "$fix/$t";
    my @a = ( '--target', ( $t =~ /^128/ ? 128 : 48 ), '--map', "$d/main.map",
        '--isr-lis', "$d/interrupts.c.lis" );
    push @a, '--banked-map', "$d/banked_code.map", '--codeset-map', "0=$d/codeset_0.map",
        '--bank-bins', "$d/bank_bins.cfg" if ( $t =~ /^128/ );
    return @a;
}

my $nscript = 0;

# run jdspp on a script text; returns ( exit status, stdout, stderr )
sub jdspp {
    my ( $script, @args ) = @_;
    my $in = "$tmp/s" . ( ++$nscript ) . ".jds";
    write_file( $in, $script );
    return run_jdspp( @args, $in );
}

sub run_jdspp {
    my @args = @_;
    my ( $out, $err ) = ( "$tmp/out", "$tmp/err" );
    my $pid = fork() // die;
    if ( $pid == 0 ) {
        open( STDOUT, '>', $out ) or die;
        open( STDERR, '>', $err ) or die;
        exec( $^X, $jdspp, @args ) or die;
    }
    waitpid( $pid, 0 );
    return ( $? >> 8, read_file( $out ), read_file( $err ) );
}

sub write_file {
    my ( $f, $c ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!";
    print $fh $c;
    close $fh;
}

sub read_file {
    my $f = shift;
    open( my $fh, '<', $f ) or die "$f: $!";
    local $/;
    my $c = <$fh>;
    close $fh;
    return $c;
}

# the output of a one-line script, without the header comment and comments
sub body {
    my $out = shift;
    return join( "\n", grep { !/^(;|var (OFF|SIZE)_)/ and /\S/ } split( /\n/, $out ) );
}

# expect jdspp to turn "PLACEHOLDER" into EXPECTED inside a log string
sub resolves_to {
    my ( $t, $ph, $want, $name ) = @_;
    my ( $rc, $out, $err ) = jdspp( "on frame 1 do log \"\${$ph}\" end\n", fixture_args( $t ) );
    is( $rc, 0, "$name: exit 0" ) or diag( $err );
    is( body( $out ), "on frame 1 do log \"\${$want}\" end", "$name: $ph -> $want" );
}

sub fails_with {
    my ( $t, $script, $re, $name, @extra ) = @_;
    my ( $rc, $out, $err ) = jdspp( $script, fixture_args( $t ), @extra );
    is( $rc, 1, "$name: exit 1" );
    like( $err, $re, "$name: message" );
}

######################################################################
# page numbers: bank N at 0xC000 is page 2N / 2N+1, P+1 at offset 0x2000
######################################################################

foreach my $t ( '128-sp1', '128-jsp' ) {
    # banked engine code: bank 4 (ENGINE_CODE_MEMORY_BANK)
    my ( $rc, $out, $err ) = jdspp( "on execute \@\@banked:hero_animate_and_move\@\@ do log \"x\" end\n", fixture_args( $t ) );
    is( body( $out ), 'on execute 0xDBA3 page 8 do log "x" end', "$t: banked filter, page 2N" ) or diag( $err );
    resolves_to( $t, '@@banked:hero_animate_and_move:addr@@', '0xDBA3', "$t banked addr" );
    resolves_to( $t, '@@banked:hero_animate_and_move:page@@', '8', "$t banked page" );
    resolves_to( $t, '@@banked:hero_animate_and_move+0x45C:page@@', '8', "$t 0xDFFF is page 2N" );
    resolves_to( $t, '@@banked:hero_animate_and_move+0x45D:page@@', '9', "$t 0xE000 is page 2N+1" );
    resolves_to( $t, '@@banked:hero_animate_and_move+1117@@', '0xE000 page 9', "$t decimal offset, filter on P+1" );
    # codeset 0: bank 6 in bank_bins.cfg
    resolves_to( $t, '@@codeset0:canary@@', '0xC046 page 12', "$t codeset filter" );
    resolves_to( $t, '@@codeset0:canary+0x1FBA:page@@', '13', "$t codeset P+1" );
    resolves_to( $t, '@@codeset0:my_user_game_loop:addr@@', '0xC03F', "$t codeset function addr" );
}

# 48K: banked code and codesets are in the main binary, no page filter
resolves_to( '48-sp1', '@@banked:hero_animate_and_move@@', '0x895F', '48-sp1 banked from main.map' );
resolves_to( '48-jsp', '@@banked:hero_animate_and_move@@', '0x9FF1', '48-jsp banked from main.map' );
resolves_to( '48-sp1', '@@codeset0:main@@', '0x7AC0', '48-sp1 codeset from main.map' );
fails_with( '48-sp1', "on frame 1 do log \"\${\@\@banked:hero_animate_and_move:page\@\@}\" end\n",
    qr/:page needs a banked or codeset symbol, or a home symbol at 0xC000 or above, on 128K/, '48K :page' );
fails_with( '128-sp1', "on frame 1 do log \"\${\@\@main:page\@\@}\" end\n",
    qr/:page needs a banked or codeset symbol/, 'home :page' );
fails_with( '128-sp1', "on frame 1 do log \"\${\@\@game_state:page\@\@}\" end\n",
    qr/:page needs/, 'home data :page' );

# 128K home symbols at 0xC000 and above are in bank 0: page filter too
# (banked code and codesets run at the same addresses in other banks)
resolves_to( '128-jsp', '@@jsp_register_sprite@@', '0xC090 page 0', '128K home at 0xC000+: page 0 filter' );
resolves_to( '128-jsp', '@@jsp_register_sprite:range@@', '0xC090..0xC0BB page 0', '128K home range at 0xC000+' );
resolves_to( '128-jsp', '@@_SP1Mask2RBRotate:page@@', '0', '128K home asm symbol page' );
resolves_to( '128-jsp', '@@jsp_register_sprite+0x1F70:page@@', '1', '128K home at 0xE000: page 1' );
resolves_to( '128-jsp', '@@main@@', '0xAFD0', '128K home below 0xC000: no page filter' );

# codeset banks: the bank of the codeset line listing that codeset (dataset
# lines and other codeset lines never match)
{
    my $d = "$fix/128-sp1";
    my $bb = "$tmp/bank_bins_2cs.cfg";
    write_file( $bb, "# <type> <bank_num> <path> <codesets/datasets>\n"
        . "dataset 1 build/generated/bank_1.bin 0 1 2\n"
        . "codeset 6 build/generated/bank_6.bin 0\n"
        . "codeset 7 build/generated/bank_7.bin 1 2\n" );
    my @a = ( '--target', 128, '--map', "$d/main.map", '--bank-bins', $bb,
        map { ( '--codeset-map', "$_=$d/codeset_0.map" ) } 0 .. 3 );
    my ( $rc, $out, $err ) = jdspp( "on frame 1 do log \"\${\@\@codeset0:canary:page\@\@} \${\@\@codeset1:canary:page\@\@} \${\@\@codeset2:canary:page\@\@}\" end\n", @a );
    is( body( $out ), 'on frame 1 do log "${12} ${14} ${14}" end', 'codeset bank chosen by its own codeset line' ) or diag( $err );
    ( $rc, $out, $err ) = jdspp( "on execute \@\@codeset3:canary\@\@ do end\n", @a );
    is( $rc, 1, 'codeset missing from bank_bins.cfg fails' );
    like( $err, qr/codeset 3 is not in/, 'codeset missing from bank_bins.cfg: message' );
}

# a name defined at two addresses is ambiguous, with or without opt:
{
    my $m = "$tmp/ambiguous.map";
    write_file( $m, join( '', map { "$_\n" }
        'loop                            = $8000 ; addr, local, , a_c, code_compiler, a.c:1',
        'loop                            = $8010 ; addr, local, , b_c, code_compiler, b.c:1',
        'same                            = $8020 ; addr, local, , a_c, code_compiler, a.c:2',
        'same                            = $8020 ; addr, local, , b_c, code_compiler, b.c:2' ) );
    my ( $rc, $out, $err ) = jdspp( "on execute \@\@loop\@\@ do end\n", '--target', 48, '--map', $m );
    is( $rc, 1, 'ambiguous symbol fails' );
    like( $err, qr/symbol loop is ambiguous/, 'ambiguous symbol: message' );
    ( $rc, $out, $err ) = jdspp( "on execute \@\@opt:loop\@\@ do end\n", '--target', 48, '--map', $m );
    like( $err, qr/symbol loop is ambiguous/, 'ambiguous symbol is not hidden by opt:' );
    ( $rc, $out, $err ) = jdspp( "on execute \@\@same\@\@ do end\n", '--target', 48, '--map', $m );
    is( body( $out ), 'on execute 0x8020 do end', 'same name at the same address is not ambiguous' );
}

# home symbols: C names without underscore, asm names exact
resolves_to( '48-sp1', '@@game_state@@', '0x660B', 'C data symbol' );
resolves_to( '48-sp1', '@@_game_state@@', '0x660B', 'C symbol by its map name' );
resolves_to( '48-sp1', '@@_current_time@@', '0x5F0C', 'asm symbol by its map name' );
fails_with( '48-sp1', "on frame 1 do log \"\${\@\@current_time\@\@}\" end\n",
    qr/symbol current_time not in/, 'asm symbol without underscore' );
resolves_to( '128-jsp', '@@game_state+0x29@@', '0x92A7', 'home symbol + offset' );

######################################################################
# function ranges
######################################################################

# next code_compiler function symbol, skipping l_ labels
resolves_to( '48-sp1', '@@main:range@@', '0x7AC0..0x7ACA', '48-sp1 range skips l_main_00102' );
resolves_to( '48-sp1', '@@main:end@@', '0x7ACA', '48-sp1 end' );
resolves_to( '128-sp1', '@@main:range@@', '0xAB86..0xABAC', '128-sp1 home range' );
resolves_to( '128-jsp', '@@main:range@@', '0xAFD0..0xAFF6', '128-jsp home range' );
# the last function ends at __code_compiler_tail - 1
resolves_to( '48-sp1', '@@hero_animate_and_move:range@@', '0x895F..0x8D84', '48-sp1 last function' );
resolves_to( '48-jsp', '@@hero_animate_and_move:end@@', '0xA416', '48-jsp last function' );
resolves_to( '128-sp1', '@@banked:hero_animate_and_move:end@@', '0xE05F', '128-sp1 last banked function' );
# banked: page filter
resolves_to( '128-sp1', '@@banked:init_main_shared_data:range@@', '0xC04C..0xC05F page 8', '128-sp1 banked range' );
# inline asm labels (PLY_AKG_*) inside a function are skipped too
resolves_to( '128-jsp', '@@banked:_ply_akg_playsoundeffect:end@@', '0xC17D', 'inline asm labels skipped' );
resolves_to( '128-sp1', '@@codeset0:my_user_game_loop:range@@', '0xC03F..0xC03F page 12', 'last codeset function' );
fails_with( '128-sp1', "on execute \@\@banked:hero_animate_and_move:range\@\@ do end\n",
    qr/crosses 0xE000/, 'range across two pages' );
fails_with( '48-sp1', "on frame 1 do log \"\${\@\@game_state:end\@\@}\" end\n",
    qr/not a function of section code_compiler/, 'range of a data symbol' );
fails_with( '48-sp1', "on frame 1 do log \"\${\@\@main+1:end\@\@}\" end\n",
    qr/offset cannot be used with :end/, 'offset with :end' );

######################################################################
# ISR RETI from the listing
######################################################################

my %reti = ( '48-sp1' => '0x7A6F', '48-jsp' => '0x7E5A', '128-sp1' => '0xAA3A', '128-jsp' => '0xAE83' );
foreach my $t ( sort keys %reti ) {
    resolves_to( $t, '@@isr_reti@@', $reti{ $t }, "$t RETI = service_interrupt + 10" );
}
{
    my ( $rc, $out, $err ) = jdspp( "on execute \@\@isr_reti\@\@ do end\n", '--target', 48, '--map', "$fix/48-sp1/main.map" );
    is( $rc, 1, 'isr_reti without --isr-lis fails' );
    like( $err, qr/--isr-lis is needed/, 'isr_reti without --isr-lis: message' );
    my $lis = "$tmp/noreti.lis";
    write_file( $lis, join( '', grep { !/reti/ } split( /^/, read_file( "$fix/48-sp1/interrupts.c.lis" ) ) ) );
    ( $rc, $out, $err ) = jdspp( "on execute \@\@isr_reti\@\@ do end\n", '--target', 48, '--map', "$fix/48-sp1/main.map", '--isr-lis', $lis );
    like( $err, qr/no RETI found after _service_interrupt/, 'listing without RETI fails' );
    # the scan stops at the next label: a later function's RETI is never taken
    write_file( $lis, read_file( $lis )
        . "  2000                          _later_function:\n"
        . "  2001  0100  ed4d              \treti\n" );
    ( $rc, $out, $err ) = jdspp( "on execute \@\@isr_reti\@\@ do end\n", '--target', 48, '--map', "$fix/48-sp1/main.map", '--isr-lis', $lis );
    is( $rc, 1, 'RETI of a later function is not taken' );
    like( $err, qr/no RETI found after _service_interrupt/, 'RETI of a later function: message' );
}

######################################################################
# offsets variables
######################################################################

foreach my $t ( '48-sp1', '48-jsp', '128-sp1', '128-jsp' ) {
    my $lis = "$fix/$t/offsets.c.lis";
    my %want;
    my $label;
    foreach ( split( /\n/, read_file( $lis ) ) ) {
        $label = $1 if /_((?:OFF|SIZE)_\w+):/;
        $want{ $label } = hex( $1 ) if ( /DEFW \+(0x[0-9a-f]+)/ and $label );
    }
    my ( $rc, $out, $err ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( $t ), '--offsets', $lis );
    my %got = $out =~ /^var ((?:OFF|SIZE)_\w+) = (\d+)$/mg;
    is_deeply( \%got, \%want, "$t: one var per offsets.c constant" );
    ok( scalar( keys %got ) >= 30, "$t: all constants found" );
    like( $out, qr/\A; generated by jdspp\.pl[^\n]*\n(var \w+ = \d+\n)+on frame 1/, "$t: vars prepended" );
}
{
    my ( $rc, $out ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( '48-sp1' ), '--offsets', "$fix/48-sp1/offsets.c.lis" );
    like( $out, qr/^var OFF_HERO_LIVES = 41$/m, '48-sp1 OFF_HERO_LIVES' );
    like( $out, qr/^var OFF_FLAGS = 58$/m, '48-sp1 OFF_FLAGS' );
    ( $rc, $out ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( '128-sp1' ), '--offsets', "$fix/128-sp1/offsets.c.lis" );
    like( $out, qr/^var OFF_FLAGS = 57$/m, '128-sp1 OFF_FLAGS differs (layout depends on features)' );
    my $bad = "$tmp/bad-offsets.lis";
    write_file( $bad, "   765                          _OFF_X:\n" );
    ( $rc, $out, my $err ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( '48-sp1' ), '--offsets', $bad );
    is( $rc, 1, 'offsets label without DEFW fails' );
    like( $err, qr/no DEFW after _OFF_X/, 'offsets label without DEFW: message' );
}

######################################################################
# @@opt:
######################################################################

{
    my $script = <<'EOF';
var hits = 0
guard: on execute @@opt:no_such_function@@ do log "never" end
disabled g2: on execute @@opt:banked:no_such_banked@@ when hits > 0 do
    if hits == 1 then log "nested" end
end
on execute @@opt:codeset3:foo@@ do log "no codeset 3" end
keep: on execute @@opt:main@@ do set hits = hits + 1 enable guard end
on execute @@banked:hero_animate_and_move@@ do
    disable guard
    if hits == 2 then enable g2 else disable keep end
    log "banked ${@@opt:banked:init_tracker:addr@@}"
end
on frame 5 do enable guard disable g2 enable keep end  ; enable guard stays in this comment
EOF
    my ( $rc, $out, $err ) = jdspp( $script, fixture_args( '128-sp1' ) );
    is( $rc, 0, 'opt: exit 0' ) or diag( $err );
    unlike( $out, qr/never|nested|no codeset 3/, 'opt: rules with a missing symbol are dropped' );
    like( $out, qr/; jdspp: rule guard dropped \(symbol no_such_function not in/, 'opt: dropped rule noted' );
    like( $out, qr/; jdspp: rule  dropped \(codeset 3 has no map\)/, 'opt: missing codeset map drops the rule' );
    like( $out, qr/keep: on execute 0xAB86 do set hits = hits \+ 1  end/, 'opt: present symbol resolved, enable of dropped rule removed' );
    like( $out, qr/do\s+if hits == 2 then  else disable keep end\s+log "banked \$\{0xC060\}"/, 'opt: enable/disable of dropped rules removed, others kept' );
    like( $out, qr/on frame 5 do   enable keep end  ; enable guard stays in this comment/, 'opt: removal in a one-line rule, comment untouched' );
    unlike( join( "\n", map { s/;.*//r } split( /\n/, $out ) ), qr/\b(enable|disable) (guard|g2)\b/, 'opt: no enable/disable names a dropped rule' );
}
fails_with( '48-sp1', "on execute \@\@no_such_function\@\@ do end\n", qr/s\d+\.jds:1: \@\@no_such_function\@\@: symbol no_such_function not in/, 'missing symbol without opt:' );
fails_with( '48-sp1', "var x = \@\@opt:no_such_function\@\@\n", qr/\@\@opt: is only allowed inside rules/, 'opt: in a var' );
fails_with( '48-sp1', "var x = 1\n\non frame 1 do log \"\${\@\@main:bad\@\@}\" end\n", qr/s\d+\.jds:3: malformed placeholder \@\@main:bad\@\@/, 'malformed placeholder' );
fails_with( '48-sp1', "on frame 1 do log \"x\" end \@\@main\n", qr/unterminated placeholder/, 'unterminated placeholder' );
{
    my ( $rc, $out ) = jdspp( "; \@\@no_such\@\@ in a comment\nvar r = \@\@isr_reti\@\@\non execute \@main do end\n", fixture_args( '48-sp1' ) );
    is( $rc, 0, 'comments and plain @sym untouched: exit 0' );
    like( $out, qr/; \@\@no_such\@\@ in a comment\nvar r = 0x7A6F\non execute \@main do end/, 'comments and plain @sym untouched, var resolved' );
}

######################################################################
# #include
######################################################################

{
    my $scn = "$tmp/inc/scenario";
    my $shr = "$tmp/inc/shared";
    make_path( $scn, $shr );
    write_file( "$scn/top.jds", "var a = 1\n#include \"both.jds\"\n  #include \"shared-only.jds\"\non frame 1 do exit 0 end\n" );
    write_file( "$scn/both.jds", "var from_scenario = \@\@main\@\@\n" );
    write_file( "$shr/both.jds", "var from_shared = 1\n" );
    write_file( "$shr/shared-only.jds", "var nested = 1\n#include \"leaf.jds\"\n" );
    write_file( "$shr/leaf.jds", "on execute \@\@opt:nothing\@\@ do end\n" );
    my ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, '-I', $shr, "$scn/top.jds" );
    is( $rc, 0, 'include: exit 0' ) or diag( $err );
    like( $out, qr/var a = 1\nvar from_scenario = 0x7AC0\nvar nested = 1\n; jdspp: rule  dropped[^\n]*\n\non frame 1 do exit 0 end/,
        'include: scenario dir first, then SHARED dir, nested, placeholders expanded' );
    unlike( $out, qr/from_shared|#include/, 'include: shared copy shadowed, no #include left' );

    # without -I: the input file's directory
    ( $rc, $out ) = run_jdspp( fixture_args( '48-sp1' ), "$scn/top.jds" );
    is( $rc, 1, 'include: without -I only the input directory is searched' );

    write_file( "$scn/missing.jds", "#include \"nope.jds\"\n" );
    ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, '-I', $shr, "$scn/missing.jds" );
    is( $rc, 1, 'include: missing file fails' );
    like( $err, qr/missing\.jds:1: #include file "nope\.jds" not found in \Q$scn\E, \Q$shr\E/, 'include: missing file message' );

    write_file( "$scn/malformed.jds", "#include nope.jds\n" );
    ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, "$scn/malformed.jds" );
    like( $err, qr/malformed\.jds:1: malformed #include/, 'include: malformed include fails' );

    write_file( "$scn/midline.jds", "on frame 1 do exit 0 end #include \"both.jds\"\n" );
    ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, "$scn/midline.jds" );
    is( $rc, 1, 'include: #include not at line start fails' );
    like( $err, qr/midline\.jds:1: #include left in the output/, 'include: left-over #include message' );

    write_file( "$scn/loop1.jds", "#include \"loop2.jds\"\n" );
    write_file( "$scn/loop2.jds", "#include \"loop1.jds\"\n" );
    ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, "$scn/loop1.jds" );
    like( $err, qr/#include loop/, 'include: loop fails' );

    write_file( "$shr/err.jds", "var ok = 1\non frame 1 do log \"\${\@\@nothing\@\@}\" end\n" );
    write_file( "$scn/errtop.jds", "var t = 1\n#include \"err.jds\"\n" );
    ( $rc, $out, $err ) = run_jdspp( fixture_args( '48-sp1' ), '-I', $scn, '-I', $shr, "$scn/errtop.jds" );
    like( $err, qr/err\.jds:2: \@\@nothing\@\@: symbol nothing not in/, 'include: errors name the included file and line' );
}

######################################################################
# standard guards (--guards u|i, TEST-PLAN.md 3.7)
######################################################################

# "label: event filter" of every guard rule, in order
sub guard_filters {
    my $out = shift;
    return [ map { "$_->[0]: $_->[1]" } ( map { [ $_ =~ /^disabled (guard_\w+): on (.*) do$/ ] } grep { /^disabled guard_/ } split( /\n/, $out ) ) ];
}

my %want_guards = (
    '48-sp1' => [
        'guard_panic: execute 0x7158', 'guard_iv: write 0xD000..0xD100',
        'guard_code_1: write 0x5F00..0x5F03', 'guard_code_2: write 0x5F04..0x5F06', 'guard_code_3: write 0x5F07..0x5F0B',
        'guard_code_4: write 0x5F1C..0x5F3E', 'guard_code_5: write 0x5F3F..0x5F70', 'guard_code_6: write 0x5F71..0x5F74',
        'guard_code_7: write 0x5F75..0x5FCF', 'guard_code_8: write 0x5FD0..0x601D', 'guard_code_9: write 0x601E..0x6044',
        'guard_code_10: write 0x6A18..0x8D84', 'guard_code_11: write 0x8D85..0x8E4C', 'guard_code_12: write 0x8E4D..0x8E5C',
        'guard_code_13: write 0x8E5D..0x8E90', 'guard_code_14: write 0x8E91..0x8F62', 'guard_code_15: write 0x8F63..0x9045',
        'guard_code_16: write 0x9046..0x9FCD', 'guard_code_17: write 0x9FCE..0x9FEC', 'guard_jump0: execute 0x0000' ],
    # JSP: the self-modifying bytes 0x8D38, 0x8D3E (jsp_dtt.asm), 0x8E9A, 0x8EA0 (jsp_ftt.asm) are left out
    '48-jsp' => [
        'guard_panic: execute 0x74F7', 'guard_iv: write 0xE600..0xE700',
        'guard_code_1: write 0x5F00..0x5F03', 'guard_code_2: write 0x5F04..0x5F06', 'guard_code_3: write 0x5F07..0x5F0B',
        'guard_code_4: write 0x5F1C..0x5F3C', 'guard_code_5: write 0x5F3D..0x5F83', 'guard_code_6: write 0x5F84..0x5F87',
        'guard_code_7: write 0x5F88..0x5FC2', 'guard_code_8: write 0x5FC3..0x6010', 'guard_code_9: write 0x6011..0x6037',
        'guard_code_10: write 0x6E0B..0x8D37', 'guard_code_11: write 0x8D39..0x8D3D', 'guard_code_12: write 0x8D3F..0x8E99',
        'guard_code_13: write 0x8E9B..0x8E9F', 'guard_code_14: write 0x8EA1..0xA416', 'guard_code_15: write 0xA417..0xA43F',
        'guard_code_16: write 0xA440..0xA46E', 'guard_code_17: write 0xA46F..0xA4A2', 'guard_code_18: write 0xA4A3..0xA574',
        'guard_code_19: write 0xA575..0xA657', 'guard_code_20: write 0xA658..0xA676', 'guard_jump0: execute 0x0000' ],
    # 128K: code at 0xC000 and above in bank 0 (page 0); code_temp_sp1 is split there
    '128-sp1' => [
        'guard_panic: execute 0x9CC3', 'guard_iv: write 0x8000..0x8100',
        'guard_code_1: write 0x8184..0x8187', 'guard_code_2: write 0x8188..0x818A', 'guard_code_3: write 0x818B..0x818F',
        'guard_code_4: write 0x81AF..0x81D1', 'guard_code_5: write 0x81D2..0x820B', 'guard_code_6: write 0x820C..0x8210',
        'guard_code_7: write 0x8211..0x826B', 'guard_code_8: write 0x826C..0x82B9', 'guard_code_9: write 0x82BA..0x8305',
        'guard_code_10: write 0x8306..0x832C', 'guard_code_11: write 0x832D..0x834E', 'guard_code_12: write 0x9269..0xB88E',
        'guard_code_13: write 0xB88F..0xB956', 'guard_code_14: write 0xB957..0xB966', 'guard_code_15: write 0xB967..0xB99A',
        'guard_code_16: write 0xB99B..0xBB12', 'guard_code_17: write 0xBB13..0xBFFF', 'guard_code_18: write 0xC000..0xCAB0 page 0',
        'guard_code_19: write 0xCAB1..0xCACF page 0', 'guard_jump0: execute 0x0000' ],
    '128-jsp' => [
        'guard_panic: execute 0xA0A7', 'guard_iv: write 0x8000..0x8100',
        'guard_code_1: write 0x8184..0x8187', 'guard_code_2: write 0x8188..0x818A', 'guard_code_3: write 0x818B..0x818F',
        'guard_code_4: write 0x81AF..0x81CF', 'guard_code_5: write 0x81D0..0x821E', 'guard_code_6: write 0x821F..0x8223',
        'guard_code_7: write 0x8224..0x825E', 'guard_code_8: write 0x825F..0x82AC', 'guard_code_9: write 0x82AD..0x82F8',
        'guard_code_10: write 0x82F9..0x831F', 'guard_code_11: write 0x8320..0x8341', 'guard_code_12: write 0x9671..0xBFFF',
        'guard_code_13: write 0xC000..0xC7EB page 0', 'guard_code_14: write 0xC7ED..0xC7F1 page 0',
        'guard_code_15: write 0xC7F3..0xC94D page 0', 'guard_code_16: write 0xC94F..0xC953 page 0',
        'guard_code_17: write 0xC955..0xCFAD page 0', 'guard_code_18: write 0xCFAE..0xCFD6 page 0',
        'guard_code_19: write 0xCFD7..0xD005 page 0', 'guard_code_20: write 0xD006..0xD039 page 0',
        'guard_code_21: write 0xD03A..0xD1B1 page 0', 'guard_code_22: write 0xD1B2..0xD1D0 page 0',
        'guard_jump0: execute 0x0000' ],
);
my %want_arm = ( '48-sp1' => '0x7A60', '48-jsp' => '0x7E4B', '128-sp1' => '0xAA2B', '128-jsp' => '0xAE74' );

foreach my $t ( sort keys %want_guards ) {
    my ( $rc, $out, $err ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( $t ), '--guards', 'u', '--offsets', "$fix/$t/offsets.c.lis" );
    is( $rc, 0, "$t guards: exit 0" ) or diag( $err );
    is_deeply( guard_filters( $out ), $want_guards{ $t }, "$t guards: rules and ranges" );
    my @labels = map { /^(guard_\w+):/ } @{ $want_guards{ $t } };
    like( $out, qr/^on execute $want_arm{ $t } once do\n${\ join( '', map { "    enable $_\\n" } @labels ) }end\non frame 1 do exit 0 end\n\z/m,
        "$t guards: armed at interrupt_enable_periodic_isr_tasks, all enabled, before the script" );
    like( $out, qr/\A; generated by jdspp\.pl[^\n]*\n(var \w+ = \d+\n)+; standard guards/, "$t guards: after the offsets vars" );
    like( $out, qr/^disabled guard_code_1: on write \S+ do\n    log "GUARD code write CODE \$\{ADDR:x4\} <- \$\{VALUE:x2\} PC=\$\{PC:x4\} PAGE=\$\{PAGE\}"\n    stop "guard: write into code section CODE"\nend$/m,
        "$t guards: a code guard logs and stops" );
    unlike( $out, qr/code_crt_common/, "$t guards: code_crt_common (variables) not guarded" );

    ( $rc, $out, $err ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( $t ), '--guards', 'i' );
    is_deeply( guard_filters( $out ), [ grep { !/^guard_panic/ } @{ $want_guards{ $t } } ], "$t guards i: no panic guard" );
    unlike( $out, qr/guard_panic/, "$t guards i: guard_panic neither declared nor enabled" );
}

# guard failure modes, on edited copies of the fixture maps
sub map_without {
    my ( $t, $re, $add ) = @_;
    my $m = "$tmp/guard-$t-" . ( ++$nscript ) . '.map';
    write_file( $m, join( '', grep { !/$re/ } split( /^/, read_file( "$fix/$t/main.map" ) ) ) . ( $add // '' ) );
    return $m;
}
sub guards_with_map {
    my ( $t, $map, @extra ) = @_;
    my @a = fixture_args( $t );
    $a[3] = $map;
    return jdspp( "on frame 1 do exit 0 end\n", @a, @extra );
}
{
    my ( $rc, $out, $err ) = guards_with_map( '48-sp1', map_without( '48-sp1', qr/^_debug_panic / ), '--guards', 'u' );
    is( $rc, 1, 'guards u without debug_panic fails' );
    like( $err, qr/debug_panic not found .*RAGE1_DEBUG=1 and a DEBUG_AREA/, 'guards u without debug_panic: message' );
    ( $rc, $out, $err ) = guards_with_map( '48-sp1', map_without( '48-sp1', qr/^_debug_panic / ), '--guards', 'i' );
    is( $rc, 0, 'guards i needs no debug_panic' );

    ( $rc, $out, $err ) = guards_with_map( '48-sp1', map_without( '48-sp1', qr/^REGISTER_SP / ), '--guards', 'u' );
    like( $err, qr/REGISTER_SP not found/, '48K guards need REGISTER_SP' );
    ( $rc, $out, $err ) = guards_with_map( '48-sp1', map_without( '48-sp1', qr/^REGISTER_SP /,
        "REGISTER_SP                     = \$C1C1 ; const, local, , zx_crt_asm_m4, , zx_crt.asm.m4:25\n" ), '--guards', 'u' );
    like( $err, qr/no unique 48K IV_ADDR\/ISR_ADDR pair for REGISTER_SP 0xC1C1/, '48K IV table from the ISR matching REGISTER_SP' );
    ( $rc, $out, $err ) = guards_with_map( '128-sp1', map_without( '128-sp1', qr/^REGISTER_SP /,
        "REGISTER_SP                     = \$9000 ; const, local, , zx_crt_asm_m4, , zx_crt.asm.m4:25\n" ), '--guards', 'u' );
    like( $err, qr/stack top 0x9000 does not grow down onto the IV table 0x8000\.\.0x8100/, 'stack must grow down onto the IV table' );

    ( $rc, $out, $err ) = guards_with_map( '48-jsp', map_without( '48-jsp', qr/^smc_bit_number / ), '--guards', 'u' );
    is( $rc, 1, 'stale SMC allow-list fails' );
    like( $err, qr/SMC label smc_bit_number of module jsp_dtt_asm not found/, 'stale SMC allow-list: message' );

    ( $rc, $out, $err ) = guards_with_map( '48-sp1', map_without( '48-sp1', qr/^__(code_\w+|CODE)_(head|tail) / ), '--guards', 'u' );
    like( $err, qr/no code sections/, 'map without code sections fails' );

    # 128K: a code range across 0xE000 gets pages 0 and 1; home functions at
    # 0xC000+ get the page filter
    ( $rc, $out, $err ) = guards_with_map( '128-sp1', map_without( '128-sp1', qr/^_debug_panic /,
        "__code_fake_head                = \$DFF0 ; const, public, def, , ,\n"
        . "__code_fake_tail                = \$E010 ; const, public, def, , ,\n"
        . "_debug_panic                    = \$E123 ; addr, public, , debug_c, code_compiler, engine/src/debug.c:72\n" ), '--guards', 'u' );
    is( $rc, 0, '128K synthetic map: exit 0' ) or diag( $err );
    my $f = guard_filters( $out );
    is( $f->[0], 'guard_panic: execute 0xE123 page 1', '128K home function at 0xE000+: page 1 filter' );
    is_deeply( [ grep { /0xDFF0|0xE000/ } @$f ], [ 'guard_code_20: write 0xDFF0..0xDFFF page 0', 'guard_code_21: write 0xE000..0xE00F page 1' ],
        '128K code range across 0xE000 split into pages 0 and 1' );

    ( $rc, $out, $err ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( '48-sp1' ), '--guards', 'x' );
    is( $rc, 1, 'bad --guards value fails' );
    like( $err, qr/--guards must be u .* or i/, 'bad --guards value: message' );
}

######################################################################
# execute hooks aliased to other functions (#492)
######################################################################

{
    # z88dk 2.5: empty C functions get l_ret's address; a C function that
    # only tail-calls another gets that one's address (empty section)
    my $m = "$tmp/alias.map";
    write_file( $m, join( '', map { "$_\n" }
        '_empty_a                        = $8000 ; addr, public, , a_c, code_compiler, a.c:10',
        '_empty_b                        = $8000 ; addr, public, , b_c, code_compiler, b.c:20',
        'l_ret                           = $8000 ; addr, public, , l_ret, code_l_sccz80, l_ret.asm:14',
        '_target                         = $8010 ; addr, public, , a_c, code_compiler, a.c:30',
        '_tail                           = $8010 ; addr, public, , b_c, , b.c:40',
        'inline_label                    = $8010 ; addr, local, , a_c, code_compiler, a.c:31',
        '_lib_fastcall                   = $8020 ; addr, public, , lib_fastcall, code_lib, lib_fastcall.asm:11',
        'asm_lib                         = $8020 ; addr, public, , asm_lib, code_lib, asm_lib.asm:19',
        '_alone                          = $8030 ; addr, public, , a_c, code_compiler, a.c:50',
        '_banked_f                       = $C000 ; addr, public, , a_c, code_compiler, a.c:60' ) );
    my $bm = "$tmp/alias-banked.map";
    write_file( $bm, '_banked_f                       = $C000 ; addr, public, , c_c, code_compiler, c.c:1' . "\n" );
    my $alias = sub { my ( $script, @a ) = @_; return jdspp( $script, '--target', 48, '--map', $m, @a ) };

    my ( $rc, $out, $err ) = $alias->( "on execute \@\@empty_a\@\@ do end\n" );
    is( $rc, 1, 'alias: hook on an empty function fails' );
    like( $err, qr/:1: execute hook \@\@empty_a\@\@: _empty_a shares its address 0x8000 with _empty_b, l_ret in \S+alias\.map, so the hook also fires .*\(#492\)/,
        'alias: message names the other functions and l_ret' );
    ( $rc, $out, $err ) = $alias->( "on execute \@empty_a once when A == 1 do end\n" );
    like( $err, qr/execute hook \@empty_a: _empty_a shares its address 0x8000/, 'alias: JNEXT \@sym hooks are checked too' );
    ( $rc, $out, $err ) = $alias->( "on execute \@\@empty_a:range\@\@ do end\n" );
    is( $rc, 1, 'alias: :range hooks are checked' );
    ( $rc, $out, $err ) = $alias->( "; why\n; alias-ok: empty_b\non execute \@\@empty_a\@\@ do end\n" );
    like( $err, qr/with l_ret in/, 'alias: alias-ok names only what it lists' );
    ( $rc, $out, $err ) = $alias->( "; alias-ok: _empty_b l_ret\non execute \@\@empty_a\@\@ do end\n" );
    is( $rc, 0, 'alias: alias-ok with every alias (map or C names) passes' ) or diag( $err );
    ( $rc, $out, $err ) = $alias->( "; alias-ok: *\non execute \@\@empty_a\@\@ when mem16[SP] > 1 do end\n" );
    is( $rc, 0, 'alias: alias-ok * passes' ) or diag( $err );
    ( $rc, $out, $err ) = $alias->( "; alias-ok: *\non frame 1 do end\non execute \@\@empty_a\@\@ do end\n" );
    is( $rc, 1, 'alias: alias-ok applies to the next rule only' );

    ( $rc, $out, $err ) = $alias->( "on execute \@\@target\@\@ do end\n" );
    like( $err, qr/_target shares its address 0x8010 with _tail in/, 'alias: tail-call alias reported, inline label not' );
    ( $rc, $out, $err ) = $alias->( "on execute \@\@tail\@\@ do end\n" );
    like( $err, qr/_tail shares its address 0x8010 with _target in/, 'alias: hook on the tail-calling function reported' );

    foreach my $ok ( "on execute \@\@asm_lib\@\@ do end\n", "on execute \@_lib_fastcall do end\n",
        "on execute \@\@alone\@\@ do end\n", "on execute \@\@empty_a+1\@\@ do end\n",
        "on write \@\@empty_a\@\@ do end\n", "on frame when PC == \@\@empty_a\@\@ do end\n",
        "on execute \@\@opt:missing\@\@ do end\n", "on execute 0x8000 do end\n" ) {
        ( $rc, $out, $err ) = $alias->( $ok );
        is( $rc, 0, "alias: not reported: " . ( $ok =~ s/\n//r ) ) or diag( $err );
    }

    # 128K: a banked symbol is checked in the banked map only
    ( $rc, $out, $err ) = jdspp( "on execute \@\@banked:banked_f\@\@ do end\n", '--target', 128, '--map', $m, '--banked-map', $bm );
    is( $rc, 0, 'alias: banked symbol checked in its own map' ) or diag( $err );
}

######################################################################
# output file and configuration errors
######################################################################

{
    my $o = "$tmp/out.jds";
    my ( $rc ) = jdspp( "on frame 1 do exit 0 end\n", fixture_args( '48-sp1' ), '-o', $o );
    is( $rc, 0, '-o: exit 0' );
    like( read_file( $o ), qr/on frame 1 do exit 0 end/, '-o writes the output file' );
    fails_with( '128-sp1', "on frame 1 do exit 0 end\n", qr/--target must be 48 or 128/, 'bad target', '--target', '64' );
    my ( $rc2, $out2, $err2 ) = jdspp( "on execute \@\@banked:x\@\@ do end\n", '--target', 128, '--map', "$fix/128-sp1/main.map" );
    like( $err2, qr/--banked-map is needed on 128K/, '128K banked without --banked-map' );
}

done_testing();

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
#                    _current_time, _canary, _codeset_functions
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

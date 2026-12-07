#!/usr/bin/env perl
# T-lib-01: result accounting of tests/lib/testlib.sh (doc/testing/TEST-PLAN.md §3.3, §5.6)
#
# Each directory tests/tools/fixtures/lib-01/sNN-*/ is one run: "args" holds
# "<variant> <target> <jnext exit status>" ("-" for an empty variant/target, or
# for "no emulator run" as status), run.log / magic.out are the run's JNEXT
# artifacts, any other file is extra CASE output (build checks, scrcmp.pl,
# POSTCHECK), test.conf (optional) replaces the shared one, and "expected" is
# the exact accounting output.

use strict;
use warnings;
use FindBin;
use File::Spec;
use Test::More;

my $root    = File::Spec->rel2abs( "$FindBin::Bin/../.." );
my $testlib = "$root/tests/lib/testlib.sh";
my $fixdir  = "$FindBin::Bin/fixtures/lib-01";

# runs a bash snippet with testlib.sh sourced; returns (output, exit status)
sub tl {
    my ( $script, @args ) = @_;
    open( my $fh, '-|', 'bash', '-c', "set -euo pipefail; . '$testlib'; { $script; } 2>&1", 'bash', @args )
        or die "bash: $!";
    local $/;
    my $out = <$fh> // '';
    close( $fh );
    return ( $out, $? >> 8 );
}

sub slurp {
    my $f = shift;
    open( my $fh, '<', $f ) or die "$f: $!";
    local $/;
    return scalar <$fh>;
}

# --- accounting scenarios ---------------------------------------------------

opendir( my $dh, $fixdir ) or die "$fixdir: $!";
my @scenarios = sort grep { /^s\d\d-/ && -d "$fixdir/$_" } readdir( $dh );
closedir( $dh );
ok( scalar @scenarios >= 35, 'scenarios found' );

for my $s ( @scenarios ) {
    my $dir  = "$fixdir/$s";
    my $conf = -f "$dir/test.conf" ? "$dir/test.conf" : "$fixdir/test.conf";
    my ( $variant, $target, $status ) = split ' ', slurp( "$dir/args" );
    $variant = '' if $variant eq '-';
    $target  = '' if $target eq '-';
    opendir( my $sd, $dir ) or die "$dir: $!";
    my @extra = map { "$dir/$_" }
        sort grep { !/^(\.|\.\.|args|expected|test\.conf|run\.log|magic\.out)$/ } readdir( $sd );
    closedir( $sd );
    my ( $out ) = tl( 'tl_conf_load "$1"; shift; tl_account "$@"',
        $conf, $variant, $target, $status, $dir, @extra );
    is( $out, slurp( "$dir/expected" ), "accounting: $s" );
}

# --- summary and exit status over several runs ------------------------------

my $two_runs = 'tl_conf_load "$1"; d="$2"; tl_account plain 48:sp1 0 "$d/s01-pass" "$d/s01-pass/build.out" "$d/s01-pass/scr.out" >/dev/null; '
    . 'tl_account hang 48:sp1 3 "$d/s13-exit3-xfail" "$d/s13-exit3-xfail/build.out" >/dev/null; ';
my ( $out, $st ) = tl( $two_runs . 'tl_summary', "$fixdir/test.conf", $fixdir );
is( $st, 0, 'summary: PASS run + XFAIL run exits 0' );
like( $out, qr/^SUMMARY: 7 PASS, 0 FAIL, 1 XFAIL, 0 XPASS, 0 MISSING, 0 SKIP, 0 ERROR; runs: 2 ok, 0 failed\nRESULT: PASS$/m,
    'summary: counts' );
( $out, $st ) = tl( $two_runs . 'tl_account known 48:sp1 0 "$d/s04-xpass" >/dev/null; tl_summary', "$fixdir/test.conf", $fixdir );
is( $st, 1, 'summary: one failed run makes it exit 1' );
like( $out, qr/runs: 2 ok, 1 failed\nRESULT: FAIL$/, 'summary: failed run counted' );
( $out, $st ) = tl( 'tl_conf_load "$1"; tl_account plain 48:sp1 0 "$2/s39-guest-xfail" >/dev/null; tl_summary', "$fixdir/test.conf", $fixdir );
is( $st, 0, 'summary: a run with an in-guest XFAIL exits 0' );
like( $out, qr/^SUMMARY: 2 PASS, 0 FAIL, 1 XFAIL, 0 XPASS, 0 MISSING, 0 SKIP, 0 ERROR; runs: 1 ok, 0 failed$/m,
    'summary: an in-guest XFAIL counted as XFAIL' );
( $out, $st ) = tl( 'tl_summary' );
is( $st, 1, 'summary: nothing run exits 1' );
( $out, $st ) = tl( 'tl_conf_load "$1"; tl_account plain 48:sp1 0 "$2/s09-skip" >/dev/null; echo "$TL_LAST_RUN"', "$fixdir/test.conf", $fixdir );
is( $out, "PASS\n", 'TL_LAST_RUN set' );

# --- EV lines (extracted for POSTCHECK, not accounted) ----------------------

my $evdir = "$root/tests/results/T-lib-01/ev";
system( 'mkdir', '-p', $evdir ) == 0 or die "mkdir $evdir";
open( my $evf, '>', "$evdir/run.log" ) or die;
print $evf "[2026-12-05 10:00:00.000] [debugger] [info] [jds F:500 C:280000000] EV SCREEN 2 [client 2]\n"
    . "[2026-12-05 10:00:00.000] [debugger] [info] [jds F:501 C:280560000] CASE U-x-01 PASS [client 2]\n";
close( $evf );
open( $evf, '>', "$evdir/magic.out" ) or die;
print $evf "EV 3 1\nEVENT not an EV line\nCASE U-x-02 PASS\n";
close( $evf );
( $out ) = tl( 'tl_ev_lines "$1/run.log" "$1/magic.out"', $evdir );
is( $out, "EV SCREEN 2\nEV 3 1\n", 'EV lines extracted from run.log and magic.out' );

# --- test.conf parsing -------------------------------------------------------

( $out, $st ) = tl( 'tl_conf_load "$1"; tl_conf_pairs; echo --; tl_conf_pairs 1', "$fixdir/test.conf" );
is( $out, "plain 48:sp1\nknown 48:sp1\nhang 48:sp1\n--\nplain 48:sp1\nplain 128:sp1\nknown 48:sp1\nknown 128:sp1\nhang 48:sp1\n",
    'pairs: PRIMARY and full matrix' );
( $out ) = tl( 'tl_conf_load "$1"; tl_conf_cases plain 48:sp1 | tr "\n" " "; echo; tl_conf_cases plain 128:sp1 | tr "\n" " "', "$fixdir/test.conf" );
is( $out, "U-x-01 U-x-02.scr U-x-07 \nU-x-01 U-x-02.scr U-x-07 U-x-03 ", 'cases: @target suffix' );
( $out ) = tl( 'tl_conf_load "$1"; echo "$FRAMES $MUTATES $AUDIO_LOG"', "$fixdir/test.conf" );
is( $out, "3000 0 0\n", 'FRAMES, MUTATES and AUDIO_LOG (default 0)' );

my @xfail_keys = (
    [ 'U-x-04', 'known', '48:sp1',  '#901' ],    # <case>@<variant>
    [ 'U-x-04', 'known', '128:sp1', '#901' ],
    [ 'U-x-04', 'plain', '48:sp1',  undef ],
    [ 'U-x-05', 'hang',  '48:sp1',  '#902' ],    # <case>@<variant>@<target>
    [ 'U-x-05', 'hang',  '128:sp1', undef ],
    [ 'U-x-06', 'known', '128:sp1', 'D-12' ],    # <case>@<target>, D-nn
    [ 'U-x-06', 'plain', '48:sp1',  undef ],
    [ 'U-x-0',  'known', '48:sp1',  undef ],     # no prefix match
);
for my $k ( @xfail_keys ) {
    my ( $c, $v, $t, $want ) = @$k;
    my ( $o, $s ) = tl( 'tl_conf_load "$1"; tl_xfail_issue "$2" "$3" "$4"', "$fixdir/test.conf", $c, $v, $t );
    if ( defined $want ) {
        is( "$s $o", "0 $want\n", "xfail key: $c $v $t" );
    } else {
        is( $s, 1, "xfail key: $c $v $t not listed" );
    }
}
( $out, $st ) = tl( 'tl_conf_load "$1"; tl_xfail_issue I-x-boot.scr "" ""', "$fixdir/s28-tier-i/test.conf" );
is( "$st $out", "0 #905\n", 'xfail key: bare <case>, tier I' );

my $tmp = "$root/tests/results/T-lib-01";
system( 'mkdir', '-p', $tmp ) == 0 or die "mkdir $tmp";
my @bad = (
    [ 'unknown target',             qq{VARIANTS="a\@48:sp2"\nCASES_a="U-x-01"\n} ],
    [ 'variant without target',     qq{VARIANTS="a"\nCASES_a="U-x-01"\n} ],
    [ 'variant without CASES',      qq{VARIANTS="a\@48:sp1"\n} ],
    [ 'variant listed twice',       qq{VARIANTS="a\@48:sp1 a\@128:sp1"\nCASES_a="U-x-01"\n} ],
    [ 'PRIMARY not in VARIANTS',    qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nPRIMARY="b\@48:sp1"\n} ],
    [ 'PRIMARY target not in VARIANTS', qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nPRIMARY="a\@128:sp1"\n} ],
    [ 'case with unknown target',   qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01\@48-sp1"\n} ],
    [ 'XFAIL without issue',        qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nXFAIL="U-x-01"\n} ],
    [ 'XFAIL with bad issue',       qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nXFAIL="U-x-01:#nnn"\n} ],
    [ 'FRAMES not a number',        qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nFRAMES=3k\n} ],
    [ 'MUTATES not 0/1',            qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nMUTATES=2\n} ],
    [ 'AUDIO_LOG not 0/1',          qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nAUDIO_LOG=yes\n} ],
    [ 'empty VARIANTS target list', qq{VARIANTS="a\@"\nCASES_a="U-x-01"\n} ],
    [ 'empty PRIMARY target list',  qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01"\nPRIMARY="a\@"\n} ],
    [ 'empty case target list',     qq{VARIANTS="a\@48:sp1"\nCASES_a="U-x-01\@"\n} ],
    [ 'missing file',               undef ],
);
for my $b ( @bad ) {
    my ( $name, $text ) = @$b;
    my $f = "$tmp/bad.conf";
    unlink $f;
    if ( defined $text ) {
        open( my $fh, '>', $f ) or die "$f: $!";
        print $fh $text;
        close( $fh );
    }
    my ( $o, $s ) = tl( 'tl_conf_load "$1"', $f );
    ok( $s != 0 && $o =~ /^ERROR: /m, "bad test.conf rejected: $name" );
}
# a valid conf after a bad one: CASES_ variables of the previous conf are gone
( $out, $st ) = tl( 'tl_conf_load "$1" || true; tl_conf_load "$2"; tl_conf_cases plain 48:sp1',
    "$fixdir/test.conf", "$fixdir/s28-tier-i/test.conf" );
is( "$st $out", "0 ", 'reload clears the previous conf' );

done_testing();

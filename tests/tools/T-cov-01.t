#!/usr/bin/env perl
# T-cov-01: mechanical coverage (doc/testing/TEST-PLAN.md §2, §5.5).
#
# REPORT-ONLY until task 38: the uncovered items are printed (diag) and do
# not fail the test.  The test fails only on its own errors: an unparsable
# tests/coverage/keywords.txt or a malformed / nonexistent owner, a datagen
# line regex it cannot extract a keyword from, or a tier U staging or datagen
# failure.
#
# (a) BUILD_FEATURE_* referenced in engine/ (*.c, *.h, *.asm, *.inc) that no
#     tier U features.h defines (allow-list: SPRITE_ENGINE_ALT).  Every
#     program x variant x target of tests/units/*/test.conf (VARIANTS, the
#     full matrix) is staged with tests/lib/stage.sh into a temporary
#     directory and datagen runs there as "make config data" would run it
#     (same file order, -t <target>; no build, and the shared build/ is never
#     touched, so this test can run concurrently with a build).
# (b) keywords: extracted from the line regexes of datagen.pl's
#     read_input_data (/^KEYWORD/ and /^(A|B|...)/), keyed by the parser state
#     (block) they are in: NONE, BTILE, SPRITE, SCREEN, HERO, GAME_CONFIG,
#     RULE.  Options are listed by hand in keywords.txt (datagen parses them
#     generically).  Reported: keywords missing from keywords.txt, keyword
#     entries datagen no longer has, entries without an owner (UNOWNED), and
#     entries that appear in no tier U .gdata (staged, as built), no tier T
#     fixture (tests/tools/fixtures/**/*.gdata) and no line of the owning
#     tier T test (tests/tools/<owner>.t holds the keyword, and the option,
#     as words: the T-datagen tests write most gdata inline, some of it built
#     from tables).
# (c) flow CHECK / DO names (RULE_CHECK_* / RULE_ACTION_* in
#     engine/include/rage1/flow.h) used in no tier U .gdata rule.
#
# keywords.txt: one entry per line, "<block> <keyword> <option|-> <owner>";
# owner is UNOWNED or an existing test: T-<x>-<nn> (tests/tools/<owner>.t)
# or U-<x>-<nn> (listed in a tests/units/*/test.conf).

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Find;
use File::Temp qw( tempdir );
use Test::More;

my $root     = abs_path( "$FindBin::Bin/../.." );
my $keywords = "$root/tests/coverage/keywords.txt";
my @ALLOW    = qw( SPRITE_ENGINE_ALT );

sub slurp_lines {
    my $f = shift;
    open( my $fh, '<', $f ) or die "$f: $!\n";
    my @l = <$fh>;
    close( $fh );
    chomp @l;
    return @l;
}

# files under $dir whose name matches $re, sorted
sub find_files {
    my ( $dir, $re ) = @_;
    my @f;
    find( { no_chdir => 1, wanted => sub { push @f, $_ if -f $_ && /$re/ } }, $dir ) if -d $dir;
    return sort @f;
}

# gdata_scan( $file, $seen ): records what a .gdata uses, block-aware and
# with datagen's line handling (blanks, // comments, '\' continuations):
# "<block> <keyword>", "<block> <keyword> <option>" (OPTION=value tokens,
# not for CHECK/DO) and "CHECK <name>" / "DO <name>"
sub gdata_scan {
    my ( $file, $seen ) = @_;
    my ( $state, $pending ) = ( 'NONE', undef );
    for my $line ( slurp_lines( $file ) ) {
        $line =~ s/^\s*//;
        $line =~ s/\/\/.*$//;
        $line =~ s/\s*$//;
        next if $line eq '';
        if ( defined( $pending ) ) { $line = $pending . $line; $pending = undef; }
        if ( $line =~ s/\\$// ) { $pending = $line; next; }
        my ( $kw, $rest ) = $line =~ /^([A-Z][A-Z0-9_]*)\s*(.*)$/ or next;
        $seen->{"$state $kw"} = 1;
        if ( $state eq 'RULE' and ( $kw eq 'CHECK' or $kw eq 'DO' ) ) {
            $seen->{"$kw $1"} = 1 if $rest =~ /^(\w+)/;
        } else {
            $seen->{"$state $kw $_"} = 1 for $rest =~ /(?:^|\s)([A-Z][A-Z0-9_]*)=/g;
        }
        if ( $state eq 'NONE' ) {
            if ( $kw =~ /^BEGIN_(\w+)$/ ) { $state = $1 } elsif ( $kw eq 'PATCH_SCREEN' ) { $state = 'SCREEN' }
        } elsif ( $kw =~ /^END_/ ) {
            $state = 'NONE';
        }
    }
}

######## (b) keywords from datagen.pl

my ( %dg_kw, @dg_errors );
{
    my ( $in, $state, $n ) = ( 0, undef, 0 );
    for my $l ( slurp_lines( "$root/tools/datagen.pl" ) ) {
        $n++;
        if ( $l =~ /^sub read_input_data\b/ ) { $in = 1; next; }
        next unless $in;
        last if $l =~ /^}/;
        if ( $l =~ /\$state\s+eq\s+'(\w+)'/ ) { $state = $1; next; }
        next unless defined( $state );
        while ( $l =~ m{\$line\s*=~\s*/([^/]*)/}g ) {
            my $re = $1;
            if ( $re =~ /^\^(?:\(([A-Z][A-Z0-9_]*(?:\|[A-Z][A-Z0-9_]*)*)\)|([A-Z][A-Z0-9_]*))(?:\\s|\$)/ ) {
                $dg_kw{"$state $_"} = 1 for split( /\|/, $1 // $2 );
            } else {
                push @dg_errors, "datagen.pl:$n: no keyword in line regex /$re/";
            }
        }
    }
    push @dg_errors, 'datagen.pl: no sub read_input_data' unless $in;
}
ok( !@dg_errors && keys( %dg_kw ) > 50, sprintf( 'datagen.pl: %d keywords extracted from its line regexes', scalar( keys %dg_kw ) ) )
    or diag( join( "\n", @dg_errors ) );

######## keywords.txt

my %conf_cases;	# case IDs listed in tier U test.conf files
for my $conf ( find_files( "$root/tests/units", qr{/test\.conf$} ) ) {
    $conf_cases{ $_ } = 1 for map { /\b(U-[\w-]+)/g } grep { /^\s*CASES/ } slurp_lines( $conf );
}

my ( %entry, @kw_errors );	# "<block> <kw>" or "<block> <kw> <opt>" => owner
{
    my $n = 0;
    for my $l ( slurp_lines( $keywords ) ) {
        $n++;
        $l =~ s/#.*$//;
        next if $l =~ /^\s*$/;
        my @f = split( ' ', $l );
        if ( @f != 4 or grep( { !/^[A-Z][A-Z0-9_]*$/ } @f[ 0, 1 ] ) or $f[2] !~ /^(-|[A-Z][A-Z0-9_]*)$/ ) {
            push @kw_errors, "keywords.txt:$n: not '<block> <keyword> <option|-> <owner>': '$l'";
            next;
        }
        my ( $block, $kw, $opt, $owner ) = @f;
        if ( $owner eq 'T-cov-01' ) {
            push @kw_errors, "keywords.txt:$n: T-cov-01 cannot own an entry";
        } elsif ( $owner =~ /^T-[a-z0-9]+-\d\d$/ ) {
            -f "$root/tests/tools/$owner.t" or push @kw_errors, "keywords.txt:$n: owner $owner: no tests/tools/$owner.t";
        } elsif ( $owner =~ /^U-[a-z0-9_]+-\d\d[\w-]*$/ ) {
            $conf_cases{ $owner } or push @kw_errors, "keywords.txt:$n: owner $owner: not a case of any tests/units/*/test.conf";
        } elsif ( $owner ne 'UNOWNED' ) {
            push @kw_errors, "keywords.txt:$n: malformed owner '$owner' (T-<x>-<nn>, U-<x>-<nn>... or UNOWNED)";
        }
        my $key = $opt eq '-' ? "$block $kw" : "$block $kw $opt";
        if ( exists( $entry{ $key } ) ) { push @kw_errors, "keywords.txt:$n: duplicate entry '$key'"; next; }
        $entry{ $key } = $owner;
    }
    for my $key ( grep { tr/ // == 2 } keys %entry ) {
        my ( $block, $kw ) = split( ' ', $key );
        exists( $entry{ "$block $kw" } ) or push @kw_errors, "keywords.txt: option entry '$key' has no keyword entry '$block $kw'";
    }
}
ok( !@kw_errors && keys( %entry ), sprintf( 'keywords.txt: %d entries parsed, owners valid', scalar( keys %entry ) ) )
    or diag( join( "\n", sort @kw_errors ) );

######## tier U: stage and run datagen for every program x variant x target

my ( %u_feat, %u_seen );
my $tmp = tempdir( 'cov-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
my @programs = map { m{/([^/]+)/$} } grep { !m{/common/$} } glob( "$root/tests/units/*/" );
ok( scalar( @programs ), 'tier U programs found: ' . join( ' ', @programs ) );
for my $prog ( @programs ) {
    my $conf = "$root/tests/units/$prog/test.conf";
    my @pairs = `bash -c '. "\$1/tests/lib/testlib.sh" && tl_conf_load "\$2" && tl_conf_pairs 1' _ '$root' '$conf' 2>&1`;
    if ( $? != 0 or !@pairs ) { fail( "$prog: test.conf pairs" ); diag( @pairs ); next; }
    for my $pair ( @pairs ) {
        chomp $pair;
        my ( $v, $t ) = split( ' ', $pair );
        my $name = "$prog $v\@$t";
        my $dir  = "$tmp/$prog-$v-" . ( $t =~ s/:/-/r );
        mkdir( $dir ) or die "$dir: $!\n";
        if ( system( "'$root/tests/lib/stage.sh' '$prog' '$v' '$t' '$dir/build' >'$dir/stage.log' 2>&1" ) != 0 ) {
            fail( "$name: staged" );
            diag( join( "\n", slurp_lines( "$dir/stage.log" ) ) );
            next;
        }
        my @files;
        for my $d ( qw( game_config btiles sprites map heroes flow patches/map patches/flow ) ) {
            push @files, map { s/^\Q$dir\E\///r } sort glob( "$dir/build/game_data/$d/*.gdata" );
        }
        system( 'mkdir', '-p', map { "$dir/build/generated/$_" } qw( datasets codesets banked/128 banked/common asmloader subs ) );
        my ( $zx, $engine ) = split( /:/, $t );
        my $st = system( "cd '$dir' && '$^X' '$root/tools/datagen.pl' -t $zx -d build/generated @files >datagen.log 2>&1" );
        my @feat = map { /^#define BUILD_FEATURE_(\w+)$/ ? $1 : () }
            ( -f "$dir/build/generated/features.h" ? slurp_lines( "$dir/build/generated/features.h" ) : () );
        my %f = map { $_ => 1 } @feat;
        if ( $st != 0 or !$f{"ZX_TARGET_$zx"} or !$f{ 'SPRITE_ENGINE_' . uc( $engine ) } ) {
            fail( "$name: datagen" );
            diag( join( "\n", slurp_lines( "$dir/datagen.log" ) ) );
            next;
        }
        pass( "$name: staged, datagen ok" );
        $u_feat{ $_ } = 1 for @feat;
        gdata_scan( $_, \%u_seen ) for find_files( "$dir/build/game_data", qr/\.gdata$/ );
    }
}

######## (a) features

my %eng_feat;
for my $f ( grep { !/\.c\.asm$/ } find_files( "$root/engine", qr/\.(c|h|asm|inc)$/ ) ) {
    $eng_feat{ $_ } = 1 for map { /\bBUILD_FEATURE_(\w+)/g } slurp_lines( $f );
}
ok( keys( %eng_feat ) > 20, sprintf( 'engine/: %d BUILD_FEATURE_* referenced', scalar( keys %eng_feat ) ) );
delete @eng_feat{ @ALLOW };
my @a = sort grep { !$u_feat{ $_ } } keys %eng_feat;

######## (b) report

my %t_seen;
gdata_scan( $_, \%t_seen ) for find_files( "$root/tests/tools/fixtures", qr/\.gdata$/ );
my %t_text;	# owner => text of its .t
sub in_owner_test {
    my ( $owner, $key ) = @_;
    return 0 unless $owner =~ /^T-/ and -f "$root/tests/tools/$owner.t";
    $t_text{ $owner } //= join( "\n", slurp_lines( "$root/tests/tools/$owner.t" ) );
    my ( undef, $kw, $opt ) = split( ' ', $key );
    return $t_text{ $owner } =~ /\b$kw\b/ && ( !defined( $opt ) || $t_text{ $owner } =~ /\b$opt\b/ );
}
my @b_missing  = sort grep { !exists( $entry{ $_ } ) } keys %dg_kw;
my @b_stale    = sort grep { tr/ // == 1 and !$dg_kw{ $_ } } keys %entry;
my @b_unowned  = sort grep { $entry{ $_ } eq 'UNOWNED' } keys %entry;
my @b_nowhere  = sort grep { !$u_seen{ $_ } and !$t_seen{ $_ } and !in_owner_test( $entry{ $_ }, $_ ) } keys %entry;

######## (c) flow checks and actions

my @flow;
for ( slurp_lines( "$root/engine/include/rage1/flow.h" ) ) {
    push @flow, ( $1 eq 'CHECK' ? 'CHECK' : 'DO' ) . " $2" if /^#define\s+RULE_(CHECK|ACTION)_(\w+)\s+\d+/ and $2 ne 'MAX';
}
ok( @flow > 40, sprintf( 'flow.h: %d CHECK/ACTION names', scalar( @flow ) ) );
my @c = sort grep { !$u_seen{ $_ } } @flow;

######## report (not enforced until task 38)

sub report {
    my ( $title, @items ) = @_;
    diag( sprintf( "T-cov-01 %s: %d", $title, scalar( @items ) ) );
    diag( "    $_" ) for @items;
}
report( '(a) BUILD_FEATURE_* in engine/, in no tier U features.h', map { "BUILD_FEATURE_$_" } @a );
report( '(b) datagen keywords missing from keywords.txt', @b_missing );
report( '(b) keywords.txt keywords not in datagen.pl', @b_stale );
report( '(b) keywords.txt entries UNOWNED', @b_unowned );
report( '(b) keywords.txt entries in no tier U .gdata, tier T fixture or owning test', @b_nowhere );
report( '(c) flow CHECK/DO names in no tier U .gdata', @c );
diag( sprintf( 'T-cov-01 summary (report-only): (a) %d, (b) %d missing + %d stale + %d unowned + %d nowhere, (c) %d',
    scalar( @a ), scalar( @b_missing ), scalar( @b_stale ), scalar( @b_unowned ), scalar( @b_nowhere ), scalar( @c ) ) );

done_testing();

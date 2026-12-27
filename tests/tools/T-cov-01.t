#!/usr/bin/env perl
# T-cov-01: mechanical coverage (doc/testing/TEST-PLAN.md §2, §5.5).
#
# Enforcing (task 38): every uncovered item below fails the test; so do its
# own errors: an unparsable tests/coverage/keywords.txt or a malformed /
# nonexistent owner, a datagen.pl ^KEYWORD match it cannot classify, or a
# tier U staging or datagen failure.
#
# (a) BUILD_FEATURE_* referenced in engine/ (*.c, *.h, *.asm, *.inc) that no
#     tier U features.h, and no features.h of a CPC build of tier B, defines
#     (allow-list: GFX_BACKEND_ALT; the CPC features are all made by the
#     CPC builds since the cpc6128 ones, #426; a name followed by
#     { or *, as in a comment's BUILD_FEATURE_PLATFORM_ZX{48,128}, is a
#     pattern, not a macro).  Every
#     program x variant x target of tests/units/*/test.conf and of the CPC
#     tier U programs, tests/cpcunits/*/test.conf (§6a, #438) (VARIANTS, the
#     full matrix) is staged with tests/lib/stage.sh into a temporary
#     directory and datagen runs there as "make config data" would run it
#     (same file order, -t <target>, or -p cpc464 for a CPC target; no
#     build, and the shared build/ is never touched, so this test can run
#     concurrently with a build).  The CPC
#     builds are tier B's CPC_GAMES (<game>@<platform>, read from
#     tests/build/run.sh): games/<game> with its <platform>/ overlay, staged
#     as "make config PLATFORM=<platform>" does, and datagen run as "make
#     data-<platform>" runs it (-p <platform>).
# (b) keywords: extracted from the regexes datagen's read_input_data
#     (lib/RAGE/Datagen/Parser.pm) matches $line against ($line =~
#     /^KEYWORD/, /^(A|B|...)/, also written m/.../, m{...}, m!...!),
#     keyed by the parser state (block) they are in: NONE, BTILE, SPRITE,
#     SCREEN, HERO, GAME_CONFIG, CPC_COLOR_MAP, RULE.  Any other ^KEYWORD
#     match in tools/datagen.pl or lib/RAGE/Datagen/*.pm (another variable,
#     a helper sub, outside a parser state) is an error unless it matches
#     $check / $action (flow names: part (c)), so a keyword read some new
#     way is never missed silently.  Exempt: an INK_(...) pattern matched
#     against $color (check_ink_color, #510), a value and not a gdata line.
#     Options are listed by hand in
#     keywords.txt (datagen parses them generically).  Fails on: keywords
#     missing from keywords.txt, keyword entries datagen no longer has,
#     entries without an owner
#     (UNOWNED), and entries that appear in no tier U .gdata (staged, as
#     built), no tier T fixture (tests/tools/fixtures/**/*.gdata) and no
#     .gdata the owning tier T test feeds datagen (the T-datagen tests write
#     most gdata inline: the owner runs with T_COV_CAPTURE set, which makes
#     tests/tools/lib/DatagenTest.pm keep a copy of every run's .gdata, and
#     those are parsed block-aware like the others).  Entries whose owner is
#     ALLOWED (with a reason) are exempt: datagen accepts them, nothing
#     reads them.
# (c) flow CHECK / DO names (RULE_CHECK_* / RULE_ACTION_* in
#     engine/include/rage1/flow.h) used in no tier U .gdata rule.
#
# keywords.txt: one entry per line, "<block> <keyword> <option|-> <owner>";
# owner is UNOWNED, ALLOWED (followed by "# <reason>") or an existing test:
# T-<x>-<nn> (tests/tools/<owner>.t) or U-<x>-<nn> (listed in a
# tests/units/*/test.conf).

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Find;
use File::Temp qw( tempdir );
use Test::More;

my $root     = abs_path( "$FindBin::Bin/../.." );
my $keywords = "$root/tests/coverage/keywords.txt";
# the CPC features (the AY audio backends, the 6128 platform ones) were
# allowed until tier B built a cpc6128 game with music (#426).  The cell maps (#530) are
# in the -cellmaps cases of the tiers I and C
my @ALLOW    = qw( GFX_BACKEND_ALT CELL_MAPS CELL_MAPS_CHAIN );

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
            if ( $kw =~ /^(?:BEGIN|PATCH)_(\w+)$/ ) { $state = $1 }
        } elsif ( $state eq 'GAME_CONFIG' and $kw eq 'BEGIN_CPC_COLOR_MAP' ) {
            $state = 'CPC_COLOR_MAP';	# the one block inside another
        } elsif ( $state eq 'CPC_COLOR_MAP' and $kw eq 'END_CPC_COLOR_MAP' ) {
            $state = 'GAME_CONFIG';
        } elsif ( $kw =~ /^END_/ ) {
            $state = 'NONE';
        }
    }
}

######## (b) keywords from datagen.pl

# the regexes a line of code matches $<var> against: $var =~ /re/, m/re/,
# m{re}, m!re!...
sub var_regexes {
    my ( $l, $var ) = @_;
    my @re;
    while ( $l =~ m{\$$var\s*=~\s*(?:m\s*([^\w\s])|/)}g ) {
        my $open  = $1 // '/';
        my $close = { '{' => '}', '(' => ')', '[' => ']', '<' => '>' }->{ $open } // $open;
        push @re, $1 if substr( $l, pos( $l ) ) =~ /^((?:\\.|(?!\Q$close\E).)*)\Q$close\E/;
    }
    return @re;
}

# number of ^KEYWORD anchors (^FOO, ^(FOO|..., ^\s*FOO) in a string
sub anchors { my $n = () = $_[0] =~ /\^(?:\\s[*+?]?)?\(?[A-Z][A-Z0-9_]/g; return $n }

my ( %dg_kw, @dg_errors );
my $seen = 0;
# datagen's code: tools/datagen.pl and its modules, lib/RAGE/Datagen/*.pm
# (read_input_data is in Parser.pm; ColorTokens.pm and CpcColours.pm match
# colour value tokens, FG_*/BG_* and INK_*/PAPER_*, not gdata lines)
for my $file ( "$root/tools/datagen.pl", grep { !m{/(ColorTokens|CpcColours)\.pm$} } find_files( "$root/lib/RAGE/Datagen", qr/\.pm$/ ) ) {
    my $name = $file =~ s{^\Q$root\E/}{}r;
    my ( $in, $state, $n ) = ( 0, undef, 0 );
    for my $l ( slurp_lines( $file ) ) {
        $n++;
        next if $l =~ /^\s*#/;
        if ( $l =~ /^sub read_input_data\b/ ) { ( $in, $seen ) = ( 1, 1 ) } elsif ( $l =~ /^}/ ) { $in = 0 }
        $state = $1 if $in and $l =~ /\$state\s+eq\s+'(\w+)'/;
        my $classified = 0;	# ^KEYWORD anchors on this line accounted for
        if ( $in and defined( $state ) ) {
            for my $re ( var_regexes( $l, 'line' ) ) {
                if ( $re =~ /^\^(?:\(([A-Z][A-Z0-9_]*(?:\|[A-Z][A-Z0-9_]*)*)\)|([A-Z][A-Z0-9_]*))(?:\\s|\$)/ ) {
                    $dg_kw{"$state $_"} = 1 for split( /\|/, $1 // $2 );
                } elsif ( $state eq 'CPC_COLOR_MAP' and $re =~ /^\^\(\\w\+\)/ ) {
                    # the block's entry lines, "<colour> FW=<n>": data, not a keyword
                } else {
                    push @dg_errors, "$name:$n: no keyword in line regex /$re/";
                }
                $classified += anchors( $re );
            }
        }
        $classified += anchors( $_ ) for var_regexes( $l, 'check' ), var_regexes( $l, 'action' );	# flow names: (c)
        $classified += anchors( $_ ) for grep { /^\^INK_\(/ } var_regexes( $l, 'color' );	# an INK_* colour value (#510)
        push @dg_errors, "$name:$n: ^KEYWORD match not classified (not \$line =~ /^KEYWORD/ in a parser state of read_input_data): $l"
            if anchors( $l ) > $classified;
    }
}
push @dg_errors, 'datagen: no sub read_input_data' unless $seen;
ok( !@dg_errors && keys( %dg_kw ) > 50, sprintf( 'datagen.pl: %d keywords extracted from its line regexes', scalar( keys %dg_kw ) ) )
    or diag( join( "\n", @dg_errors ) );

######## keywords.txt

my %conf_cases;	# case IDs listed in tier U test.conf files
for my $conf ( find_files( "$root/tests/units", qr{/test\.conf$} ) ) {
    $conf_cases{ $_ } = 1 for map { /\b(U-[\w-]+)/g } grep { /^\s*CASES/ } slurp_lines( $conf );
}

my ( %entry, %allowed, @kw_errors );	# "<block> <kw>" or "<block> <kw> <opt>" => owner; ALLOWED => reason
{
    my $n = 0;
    for my $l ( slurp_lines( $keywords ) ) {
        $n++;
        my $reason = $l =~ s/#\s*(.*?)\s*$// ? $1 : '';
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
        } elsif ( $owner eq 'ALLOWED' ) {
            $reason ne '' or push @kw_errors, "keywords.txt:$n: ALLOWED without a reason ('# <reason>' on the same line)";
        } elsif ( $owner ne 'UNOWNED' ) {
            push @kw_errors, "keywords.txt:$n: malformed owner '$owner' (T-<x>-<nn>, U-<x>-<nn>..., UNOWNED or ALLOWED)";
        }
        my $key = $opt eq '-' ? "$block $kw" : "$block $kw $opt";
        if ( exists( $entry{ $key } ) ) { push @kw_errors, "keywords.txt:$n: duplicate entry '$key'"; next; }
        $entry{ $key } = $owner;
        $allowed{ $key } = $reason if $owner eq 'ALLOWED';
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
# the ZX programs (tests/units/) and the CPC ones (tests/cpcunits/, §6a,
# #438), each <dir>/<program>
my @programs = map { m{/(units|cpcunits)/([^/]+)/$} ? "$1/$2" : () } grep { !m{/units/common/$} }
    glob( "$root/tests/units/*/" ), glob( "$root/tests/cpcunits/*/" );
ok( scalar( @programs ), 'tier U programs found: ' . join( ' ', @programs ) );
# the CPC programs' targets, as tests/lib/run-cpc-units.sh sets them for
# tl_conf_load (testlib.sh's default is the ZX ones)
my ( $cpc_targets ) = map { /^TL_TARGETS="([^"]*)"$/ ? $1 : () } slurp_lines( "$root/tests/lib/run-cpc-units.sh" );
ok( defined( $cpc_targets ), 'CPC tier U targets (TL_TARGETS in tests/lib/run-cpc-units.sh): ' . ( $cpc_targets // '' ) );
for my $pdir ( @programs ) {
    my ( $prog ) = $pdir =~ m{/(.*)$};
    my $conf = "$root/tests/$pdir/test.conf";
    my $targets = $pdir =~ m{^cpcunits/} ? 'TL_TARGETS="$3"; ' : '';
    my @pairs = `bash -c '. "\$1/tests/lib/testlib.sh" && ${targets}tl_conf_load "\$2" && tl_conf_pairs 1' _ '$root' '$conf' '@{[ $cpc_targets // '' ]}' 2>&1`;
    if ( $? != 0 or !@pairs ) { fail( "$prog: test.conf pairs" ); diag( @pairs ); next; }
    for my $pair ( @pairs ) {
        chomp $pair;
        my ( $v, $t ) = split( ' ', $pair );
        my $name = "$prog $v\@$t";
        my $dir  = "$tmp/" . ( $pdir =~ s{/}{-}r ) . "-$v-" . ( $t =~ s/:/-/r );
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
        # a CPC target (cpc464:mono, cpc464:m1): JSP on that platform, as
        # make data-cpc464 runs datagen (-p)
        my ( $opt, $want ) = $zx =~ /^cpc/
            ? ( "-p $zx", [ 'PLATFORM_' . uc( $zx ), 'SPRITE_ENGINE_JSP' ] )
            : ( "-t $zx", [ "ZX_TARGET_$zx", 'SPRITE_ENGINE_' . uc( $engine ) ] );
        my $st = system( "cd '$dir' && '$^X' '$root/tools/datagen.pl' $opt -d build/generated @files >datagen.log 2>&1" );
        my @feat = map { /^#define BUILD_FEATURE_(\w+)$/ ? $1 : () }
            ( -f "$dir/build/generated/features.h" ? slurp_lines( "$dir/build/generated/features.h" ) : () );
        my %f = map { $_ => 1 } @feat;
        if ( $st != 0 or grep { !$f{ $_ } } @$want ) {
            fail( "$name: datagen" );
            diag( join( "\n", slurp_lines( "$dir/datagen.log" ) ) );
            next;
        }
        pass( "$name: staged, datagen ok" );
        $u_feat{ $_ } = 1 for @feat;
        gdata_scan( $_, \%u_seen ) for find_files( "$dir/build/game_data", qr/\.gdata$/ );
    }
}

######## CPC builds of tier B: stage and run datagen as make config / data-<platform>

my ( $cpc_line ) = grep { /^CPC_GAMES=/ } slurp_lines( "$root/tests/build/run.sh" );
my @cpc_builds = defined( $cpc_line ) ? ( $cpc_line =~ /^CPC_GAMES="([^"]*)"/ ? split( ' ', $1 ) : () ) : ();
ok( scalar( @cpc_builds ), 'tier B CPC builds (CPC_GAMES in tests/build/run.sh): ' . join( ' ', @cpc_builds ) );
for my $b ( @cpc_builds ) {
    my ( $game, $platform ) = split( /@/, $b );
    my $dir = "$tmp/cpc-$game-$platform";
    my $src = "$root/games/$game";
    my $ok = defined( $platform ) && -d "$src/game_data";
    if ( $ok ) {
        system( 'mkdir', '-p', "$dir/build/game_data", "$dir/build/game_src",
            map { "$dir/build/generated/$_" } qw( datasets codesets banked/128 banked/common asmloader subs ) );
        for my $from ( "$src/game_data", ( -d "$src/$platform/game_data" ? "$src/$platform/game_data" : () ) ) {
            system( 'cp', '-r', "$from/.", "$dir/build/game_data/" ) == 0 or $ok = 0;
        }
    }
    if ( !$ok ) { fail( "CPC $b: staged" ); next; }
    my @files;
    for my $d ( qw( game_config btiles sprites map heroes flow
                    patches/map patches/flow patches/game_config patches/btiles patches/sprites patches/heroes ) ) {
        push @files, map { s/^\Q$dir\E\///r } sort glob( "$dir/build/game_data/$d/*.gdata" );
    }
    my $st = system( "cd '$dir' && '$^X' '$root/tools/datagen.pl' -p $platform -d build/generated @files >datagen.log 2>&1" );
    my @feat = map { /^#define BUILD_FEATURE_(\w+)$/ ? $1 : () }
        ( -f "$dir/build/generated/features.h" ? slurp_lines( "$dir/build/generated/features.h" ) : () );
    if ( $st != 0 or !grep { $_ eq 'PLATFORM_' . uc( $platform ) } @feat ) {
        fail( "CPC $b: datagen" );
        diag( join( "\n", slurp_lines( "$dir/datagen.log" ) ) );
        next;
    }
    pass( "CPC $b: staged, datagen ok" );
    $u_feat{ $_ } = 1 for @feat;
}

######## (a) features

my %eng_feat;
for my $f ( grep { !/\.c\.asm$/ } find_files( "$root/engine", qr/\.(c|h|asm|inc)$/ ) ) {
    $eng_feat{ $_ } = 1 for map { /\bBUILD_FEATURE_(\w+)\b(?![{*])/g } slurp_lines( $f );
}
ok( keys( %eng_feat ) > 20, sprintf( 'engine/: %d BUILD_FEATURE_* referenced', scalar( keys %eng_feat ) ) );
delete @eng_feat{ @ALLOW };
my @a = sort grep { !$u_feat{ $_ } } keys %eng_feat;

######## (b) coverage

my %t_seen;
gdata_scan( $_, \%t_seen ) for find_files( "$root/tests/tools/fixtures", qr/\.gdata$/ );

# what the owning tier T test feeds datagen: the owner runs once with
# T_COV_CAPTURE set (DatagenTest.pm copies every run's .gdata there; its own
# result does not matter here) and the copies are parsed block-aware
my %o_seen;	# owner => { gdata_scan keys }
sub in_owner_test {
    my ( $owner, $key ) = @_;
    return 0 unless $owner =~ /^T-/;
    unless ( $o_seen{ $owner } ) {
        my $cap = "$tmp/capture-$owner";
        mkdir( $cap ) or die "$cap: $!\n";
        local $ENV{'T_COV_CAPTURE'} = $cap;
        system( "'$^X' '$root/tests/tools/$owner.t' >'$cap.log' 2>&1" );
        $o_seen{ $owner } = {};
        gdata_scan( $_, $o_seen{ $owner } ) for find_files( $cap, qr/\.gdata$/ );
    }
    return $o_seen{ $owner }{ $key };
}
my @b_missing  = sort grep { !exists( $entry{ $_ } ) } keys %dg_kw;
my @b_stale    = sort grep { tr/ // == 1 and !$dg_kw{ $_ } } keys %entry;
my @b_unowned  = sort grep { $entry{ $_ } eq 'UNOWNED' } keys %entry;
my @b_nowhere  = map { "$_ (owner $entry{ $_ })" } sort grep {
    $entry{ $_ } ne 'ALLOWED' and !$u_seen{ $_ } and !$t_seen{ $_ } and !in_owner_test( $entry{ $_ }, $_ ) } keys %entry;

######## (c) flow checks and actions

my @flow;
for ( slurp_lines( "$root/engine/include/rage1/flow.h" ) ) {
    push @flow, ( $1 eq 'CHECK' ? 'CHECK' : 'DO' ) . " $2" if /^#define\s+RULE_(CHECK|ACTION)_(\w+)\s+\d+/ and $2 ne 'MAX';
}
ok( @flow > 40, sprintf( 'flow.h: %d CHECK/ACTION names', scalar( @flow ) ) );
my @c = sort grep { !$u_seen{ $_ } } @flow;

######## enforced: nothing uncovered

sub none {
    my ( $name, @items ) = @_;
    ok( !@items, sprintf( '%s: %d', $name, scalar( @items ) ) ) or diag( join( "\n", map { "    $_" } @items ) );
}
none( 'T-cov-01-a: BUILD_FEATURE_* in engine/, in no tier U features.h', map { "BUILD_FEATURE_$_" } @a );
none( 'T-cov-01-b: datagen keywords missing from keywords.txt', @b_missing );
none( 'T-cov-01-b: keywords.txt keywords not in datagen.pl', @b_stale );
none( 'T-cov-01-b: keywords.txt entries UNOWNED', @b_unowned );
none( 'T-cov-01-b: keywords.txt entries in no tier U .gdata, tier T fixture or owning test input', @b_nowhere );
none( 'T-cov-01-c: flow CHECK/DO names in no tier U .gdata', @c );
note( sprintf( 'ALLOWED (not enforced): %s: %s', $_, $allowed{ $_ } ) ) for sort keys %allowed;

done_testing();

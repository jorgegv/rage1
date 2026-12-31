#!/usr/bin/env perl
# T-bincmp-01: binary-compare.sh's reference-build cache, BC_REF_CACHE
# (#384; doc/testing/TEST-PLAN.md §5.6)
#
# tools/binary-compare runs here in a temporary git tree with a fake Makefile
# and a stub zcc on PATH that prints only a banner: 'make build-<game>' logs "<ref|tree> <game>" to a file, copies
# games/<game>/data to build/<game>.tap and fails when games/<game>/fail
# exists.  The reference commit has three games: 'same' (as in the tree),
# 'chg' (other data) and 'bad' (with 'fail': its reference build fails).
#   -nocache   without BC_REF_CACHE: every game built at ref and in the tree
#   -fill      with an empty cache: the same stdout and files as -nocache;
#              'same' and 'chg' stored, 'bad' (failed) not, no temporary left
#   -hit       again with the same ref: only 'bad' is built at ref, the other
#              two come from the cache (stderr says so); stdout, cmp-*.txt
#              and out/ref/ are the same as -nocache
#   -toolchain the cache key starts with a hash of zcc's resolved path and
#              banner line: a changed banner (same path) misses the cache; the
#              same zcc through a symlink elsewhere hits; a copy of it at
#              another path misses
#   -platform  without game arguments (#389): the ZX games are compared, and
#              not 'mode1', whose name has no cpc pattern but whose
#              game_config declares 'PLATFORM CPC464'; 'zxgame' (PLATFORM
#              zx48) and the games without a PLATFORM line are compared
#   -race      another run stores the entry while this one builds (the fake
#              make writes it): the other run's entry stays, this run's
#              temporary is removed, its own output is unaffected

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use Digest::SHA qw( sha1_hex );
use Test::More;

my $root = abs_path( "$FindBin::Bin/../.." );
my $tmp  = abs_path( tempdir( 'bincmp-XXXXXX', TMPDIR => 1, CLEANUP => 1 ) );

sub write_file {
    my ( $f, $content ) = @_;
    open( my $fh, '>', $f ) or die "$f: $!\n";
    print $fh $content;
    close( $fh ) or die "$f: $!\n";
}
sub read_file {
    my ( $f ) = @_;
    open( my $fh, '<', $f ) or return '';
    local $/;
    return scalar <$fh>;
}

$ENV{'GIT_CONFIG_NOSYSTEM'} = 1;
$ENV{'GIT_CONFIG_GLOBAL'}   = '/dev/null';
$ENV{'LANG'}                = 'C';
delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL GIT_DIR GIT_WORK_TREE RUN BC_REF_CACHE BC_TEST_RACE ) };

sub sh {
    my ( $cmd ) = @_;
    my $out = `$cmd 2>&1`;
    die "'$cmd' failed:\n$out" if $?;
    chomp( $out );
    return $out;
}
my $git = 'git -c user.name=T -c user.email=t@example.invalid';

# the tree: the binary-compare scripts, a fake Makefile, three games
my $tree = "$tmp/tree";
my $log  = "$tmp/builds.log";
make_path( "$tree/tools/binary-compare", map { "$tree/games/$_" } qw( same chg bad ) );
sh( "cp '$root'/tools/binary-compare/* '$tree/tools/binary-compare/'" );
sh( "cp '$root/tools/detect-platform.sh' '$tree/tools/'" );
write_file( "$tree/Makefile", <<'EOF' );
clean:
	rm -rf build
build-%:
	@echo "$(notdir $(CURDIR)) $*" >> $(BC_TEST_LOG)
	@if [ -n "$(BC_TEST_RACE)" ] && [ $(notdir $(CURDIR)) = ref ]; then mkdir -p $(BC_TEST_RACE)/$* && echo other > $(BC_TEST_RACE)/$*/x; fi
	@test ! -e games/$*/fail
	@mkdir -p build && cp games/$*/data build/$*.tap
EOF
write_file( "$tree/games/same/data", "same\n" );
write_file( "$tree/games/chg/data",  "a\n" );
write_file( "$tree/games/bad/data",  "bad\n" );
write_file( "$tree/games/bad/fail",  "" );
make_path( map { "$tree/games/$_/game_data/game_config" } qw( mode1 zxgame ) );
write_file( "$tree/games/mode1/data",  "mode1\n" );
write_file( "$tree/games/mode1/game_data/game_config/Game.gdata", "BEGIN_GAME_CONFIG\n\tNAME M\n  PLATFORM\tCPC464  \nEND_GAME_CONFIG\n" );
write_file( "$tree/games/zxgame/data", "zx\n" );
write_file( "$tree/games/zxgame/game_data/game_config/Game.gdata", "BEGIN_GAME_CONFIG\n\tNAME Z\n\tPLATFORM zx48\nEND_GAME_CONFIG\n" );
# external/jsp: binary-compare copies it at the commit of the gitlink
make_path( "$tmp/jsp" );
write_file( "$tmp/jsp/jsp.h", "// jsp.h\n" );
sh( "$git init -q '$tmp/jsp' && $git -C '$tmp/jsp' add -A && $git -C '$tmp/jsp' commit -q -m jsp" );
sh( "$git init -q '$tree' && git clone -q '$tmp/jsp' '$tree/external/jsp'" );
my $jsp = sh( "git -C '$tmp/jsp' rev-parse HEAD" );
sh( "$git -C '$tree' update-index --add --cacheinfo 160000,$jsp,external/jsp" );
sh( "$git -C '$tree' add games tools Makefile && $git -C '$tree' commit -q -m ref" );
my $sha = sh( "git -C '$tree' rev-parse HEAD" );
write_file( "$tree/games/chg/data", "b\n" );
sh( "$git -C '$tree' rm -q games/bad/fail && $git -C '$tree' commit -q -a -m tree" );
$ENV{'BC_TEST_LOG'} = $log;

# the stub zcc, run without arguments as binary-compare does: like z88dk's,
# the banner on stderr and an empty first stdout line; it exits non-zero
# (the host's v23854 exits 0: the key must not depend on either)
# key( <zcc path>, <banner> ): the toolchain level of the cache
sub zcc { make_path( $_[0] ); write_file( "$_[0]/zcc", "#!/bin/sh\necho '$_[1]' >&2\necho\necho 'Options:'\nexit 1\n" ); chmod( 0755, "$_[0]/zcc" ) }
sub key { substr( sha1_hex( "$_[0]\n$_[1]\n" ), 0, 12 ) }
zcc( "$tmp/bin", 'zcc - fake v1' );
$ENV{'PATH'} = "$tmp/bin:$ENV{'PATH'}";
my $key = key( "$tmp/bin/zcc", 'zcc - fake v1' );

# bc( <workdir>, <cache or undef>, games... ): ( exit status, stdout with the
# workdir as WD, stderr, ref builds logged, tree builds logged )
sub bc {
    my ( $wd, $cache, @games ) = @_;
    unlink( $log );
    local $ENV{'BC_REF_CACHE'} = $cache if defined $cache;
    system( "'$tree/tools/binary-compare/binary-compare.sh' $sha '$wd' @games >'$tmp/out' 2>'$tmp/err'" );
    my $st = $? >> 8;
    ( my $out = read_file( "$tmp/out" ) ) =~ s/\Q$wd\E/WD/g;
    my @b = split /\n/, read_file( $log );
    return ( $st, $out, read_file( "$tmp/err" ),
             join( ' ', sort map { /^ref (\S+)/ ? $1 : () } @b ),
             join( ' ', sort map { /^tree (\S+)/ ? $1 : () } @b ) );
}
# same( <workdir a>, <workdir b> ): diff -r of out/ref and the cmp-*.txt files
sub same {
    my ( $a, $b ) = @_;
    my $d = `diff -r '$a/out/ref' '$b/out/ref' 2>&1; for f in '$a'/cmp-*.txt; do diff "\$f" '$b'/"\${f##*/}" 2>&1; done`;
    return ( $d eq '', $d );
}

my $expect = "same: IDENTICAL\nchg: DIFFERS ./build/chg.tap \nbad: BUILD FAILED (ref rc=2, tree rc=0)\n";
my @games = qw( same chg bad );

my ( $st0, $out0, $err0, $ref0, $tree0 ) = bc( "$tmp/w0", undef, @games );
ok( $st0 == 1 && $out0 =~ /\Q$expect\E\z/ && $ref0 eq 'bad chg same' && $tree0 eq 'bad chg same',
    'T-bincmp-01-nocache: every game built at ref and in the tree' )
    or diag( "rc $st0\n$out0${err0}refs: $ref0\ntrees: $tree0" );

my $cache = "$tmp/cache";
my ( $st, $out, $err, $ref, $tr ) = bc( "$tmp/w1", $cache, @games );
my ( $eq, $d ) = same( "$tmp/w0", "$tmp/w1" );
my @entries = sort map { s#.*/##r } glob( "$cache/$key/$sha/* $cache/$key/$sha/.*[!.]" );
ok( $st == $st0 && $out eq $out0 && $ref eq 'bad chg same' && $eq,
    'T-bincmp-01-fill: an empty cache, every game built, the same output as without it' )
    or diag( "rc $st\n$out${err}\nrefs: $ref\n$d" );
ok( "@entries" eq 'chg same' && !-d "$cache/$key/$sha/bad"
    && `diff -r '$cache/$key/$sha/same' '$tmp/w0/out/ref/same'` eq '' && -f "$cache/$key/$sha/chg/tree/build/chg.tap",
    'T-bincmp-01-fill: the successful reference builds stored whole, the failed one not, no temporary left' )
    or diag( "entries: @entries" );

( $st, $out, $err, $ref, $tr ) = bc( "$tmp/w2", $cache, @games );
( $eq, $d ) = same( "$tmp/w0", "$tmp/w2" );
ok( $ref eq 'bad' && $tr eq 'bad chg same',
    'T-bincmp-01-hit: the same ref again, only the failed game is built at ref' )
    or diag( "refs: $ref\ntrees: $tr" );
ok( $err =~ m{^same: reference build from cache \Q$cache/$key/$sha/same\E\n}m
    && $err =~ m{^chg: reference build from cache }m && $err !~ /^bad: /m,
    'T-bincmp-01-hit: the cache hits are reported on stderr' ) or diag( $err );
ok( $st == $st0 && $out eq $out0 && $eq,
    'T-bincmp-01-hit: stdout, cmp-*.txt and out/ref the same as without the cache' )
    or diag( "rc $st\n$out\n$d" );

# -toolchain: game 'same' only
( $st, $out, $err, $ref, $tr ) = do { zcc( "$tmp/bin", 'zcc - fake v2' ); bc( "$tmp/w4", $cache, 'same' ) };
my $key2 = key( "$tmp/bin/zcc", 'zcc - fake v2' );
ok( $st == 0 && $ref eq 'same' && $err eq '' && -f "$cache/$key2/$sha/same/rc" && $key2 ne $key,
    'T-bincmp-01-toolchain: another zcc banner misses the cache and fills its own' )
    or diag( "rc $st\n$out${err}refs: $ref" );
zcc( "$tmp/bin", 'zcc - fake v1' );
make_path( "$tmp/link" );
symlink( "$tmp/bin/zcc", "$tmp/link/zcc" ) or die "symlink: $!\n";
( $st, $out, $err, $ref, $tr ) = do { local $ENV{'PATH'} = "$tmp/link:$ENV{'PATH'}"; bc( "$tmp/w5", $cache, 'same' ) };
ok( $st == 0 && $ref eq '' && $err =~ m{^same: reference build from cache \Q$cache/$key/$sha/same\E\n}m,
    'T-bincmp-01-toolchain: the same zcc through a symlink hits (its resolved path is the key)' )
    or diag( "rc $st\n$out${err}refs: $ref" );
zcc( "$tmp/other", 'zcc - fake v1' );
( $st, $out, $err, $ref, $tr ) = do { local $ENV{'PATH'} = "$tmp/other:$ENV{'PATH'}"; bc( "$tmp/w6", $cache, 'same' ) };
ok( $st == 0 && $ref eq 'same' && $err eq '' && -f "$cache/" . key( "$tmp/other/zcc", 'zcc - fake v1' ) . "/$sha/same/rc",
    'T-bincmp-01-toolchain: a zcc with the same banner at another path misses the cache' )
    or diag( "rc $st\n$out${err}refs: $ref" );

( $st, $out, $err, $ref, $tr ) = bc( "$tmp/w7", undef );
ok( $st == 1 && $ref eq 'bad chg same zxgame' && $tr eq 'bad chg same zxgame' && $out !~ /mode1/
    && $out =~ /^zxgame: IDENTICAL$/m,
    'T-bincmp-01-platform: a game declaring a CPC PLATFORM is skipped, whatever its name' )
    or diag( "rc $st\n$out${err}refs: $ref\ntrees: $tr" );

my $cache2 = "$tmp/cache2";
{
    local $ENV{'BC_TEST_RACE'} = "$cache2/$key/$sha";
    ( $st, $out, $err, $ref, $tr ) = bc( "$tmp/w3", $cache2, 'same' );
}
@entries = sort map { s#.*/##r } glob( "$cache2/$key/$sha/* $cache2/$key/$sha/.*[!.]" );
ok( $st == 0 && $out =~ /\nsame: IDENTICAL\n\z/ && $ref eq 'same'
    && `diff -r '$tmp/w3/out/ref/same' '$tmp/w0/out/ref/same'` eq ''
    && "@entries" eq 'same' && `ls -A '$cache2/$key/$sha/same'` eq "x\n"
    && read_file( "$cache2/$key/$sha/same/x" ) eq "other\n",
    'T-bincmp-01-race: an entry stored meanwhile by another run stays, no temporary left' )
    or diag( "rc $st\n$out${err}\nentries: @entries\nin same: " . `ls -A '$cache2/$key/$sha/same'` );

done_testing();

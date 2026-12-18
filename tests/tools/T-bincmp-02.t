#!/usr/bin/env perl
# T-bincmp-02: binary-compare.sh compares the CPC outputs (#410, #428;
# doc/testing/TEST-PLAN.md §5.6)
#
# tools/binary-compare runs here in a temporary git tree with a fake Makefile:
# 'make build-<game>' copies games/<game>/files/ to build/.  Every fake CPC
# game builds the files of a real CPC build, by their real names: the cpc6128
# (map S) boot file GAME and bank file GAME.B4 (#408), the cpc464 disc files
# of a game with SUBs, generated/cpcdisc/MAIN and generated/cpcdisc/SUB1.BIN
# (uppercase .BIN: compare.sh matches .bin in any case), and game.dsk,
# game.cpc and game.cdt; in the tree one of them changes per game, or one is
# added.
#   -same      nothing changed: IDENTICAL
#   -differs   each of the seven changed alone: DIFFERS with that file, and a
#              DIFF line in cmp-<game>.txt
#   -onlytree  a GAME.B5 only in the tree: DIFFERS, ONLY-TREE
#   -zx        a ZX game (main.bin, game.tap) still compared as before

use strict;
use warnings;
use FindBin;
use Cwd qw( abs_path );
use File::Path qw( make_path );
use File::Temp qw( tempdir );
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
delete @ENV{ qw( MAKEFLAGS MFLAGS MAKELEVEL GIT_DIR GIT_WORK_TREE RUN BC_REF_CACHE ) };

sub sh {
    my ( $cmd ) = @_;
    my $out = `$cmd 2>&1`;
    die "'$cmd' failed:\n$out" if $?;
    chomp( $out );
    return $out;
}
my $git = 'git -c user.name=T -c user.email=t@example.invalid';

my $tree = "$tmp/tree";
make_path( "$tree/tools/binary-compare" );
sh( "cp '$root'/tools/binary-compare/* '$tree/tools/binary-compare/'" );
write_file( "$tree/Makefile", <<'EOF' );
clean:
	rm -rf build
build-%:
	@mkdir -p build && cp -r games/$*/files/. build/
EOF
my @cpc = qw( GAME GAME.B4 generated/cpcdisc/MAIN generated/cpcdisc/SUB1.BIN game.dsk game.cpc game.cdt );
my %changed = ( game => 'GAME', bank => 'GAME.B4', main => 'generated/cpcdisc/MAIN',
                sub => 'generated/cpcdisc/SUB1.BIN', dsk => 'game.dsk', cpc => 'game.cpc', cdt => 'game.cdt' );
my @games = ( 'same', sort( keys %changed ), 'onlytree' );
for my $g ( @games ) {
    make_path( "$tree/games/$g/files/generated/cpcdisc" );
    write_file( "$tree/games/$g/files/$_", "$g $_\n" ) for @cpc;
}
make_path( "$tree/games/zx/files" );
write_file( "$tree/games/zx/files/$_", "zx $_\n" ) for qw( main.bin game.tap );
# external/jsp: binary-compare copies it at the commit of the gitlink
make_path( "$tmp/jsp" );
write_file( "$tmp/jsp/jsp.h", "// jsp.h\n" );
sh( "$git init -q '$tmp/jsp' && $git -C '$tmp/jsp' add -A && $git -C '$tmp/jsp' commit -q -m jsp" );
sh( "$git init -q '$tree' && git clone -q '$tmp/jsp' '$tree/external/jsp'" );
my $jsp = sh( "git -C '$tmp/jsp' rev-parse HEAD" );
sh( "$git -C '$tree' update-index --add --cacheinfo 160000,$jsp,external/jsp" );
sh( "$git -C '$tree' add games tools Makefile && $git -C '$tree' commit -q -m ref" );
my $sha = sh( "git -C '$tree' rev-parse HEAD" );
write_file( "$tree/games/$_/files/$changed{$_}", "changed\n" ) for keys %changed;
write_file( "$tree/games/onlytree/files/GAME.B5", "new\n" );
write_file( "$tree/games/zx/files/game.tap", "zx changed\n" );
sh( "$git -C '$tree' add games && $git -C '$tree' commit -q -m tree" );

my $wd = "$tmp/w";
system( "'$tree/tools/binary-compare/binary-compare.sh' $sha '$wd' @games zx >'$tmp/out' 2>'$tmp/err'" );
my $st  = $? >> 8;
my $out = read_file( "$tmp/out" );
my %line = map { /^(\S+): (.*)$/ ? ( $1 => $2 ) : () } split /\n/, $out;
my $diag = "rc $st\n$out" . read_file( "$tmp/err" );

ok( $st == 1, 'T-bincmp-02: exit status 1 (some games differ)' ) or diag( $diag );
is( $line{'same'}, 'IDENTICAL', 'T-bincmp-02-same: the CPC outputs all the same: IDENTICAL' );
for my $g ( sort keys %changed ) {
    my $f = $changed{$g};
    my $cmp = read_file( "$wd/cmp-$g.txt" );
    ok( ( $line{$g} // '' ) eq "DIFFERS ./build/$f " && $cmp =~ m{^DIFF \./build/\Q$f\E \(}m
        && ( () = $cmp =~ /^SAME /mg ) == @cpc - 1,
        "T-bincmp-02-differs: only $f changed: DIFFERS $f" ) or diag( "$g: " . ( $line{$g} // '-' ) . "\n$cmp" );
}
my $cmp = read_file( "$wd/cmp-onlytree.txt" );
ok( ( $line{'onlytree'} // '' ) eq 'DIFFERS ./build/GAME.B5 ' && $cmp =~ m{^ONLY-TREE \./build/GAME\.B5$}m,
    'T-bincmp-02-onlytree: a GAME.B5 only in the tree: DIFFERS' ) or diag( "$diag\n$cmp" );
$cmp = read_file( "$wd/cmp-zx.txt" );
ok( ( $line{'zx'} // '' ) eq 'DIFFERS ./build/game.tap ' && $cmp =~ m{^DIFF \./build/game\.tap \(}m
    && $cmp =~ m{^SAME \./build/main\.bin \(}m,
    'T-bincmp-02-zx: a ZX game compared as before' ) or diag( "$diag\n$cmp" );

done_testing();

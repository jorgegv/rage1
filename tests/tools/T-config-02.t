#!/usr/bin/env perl
# T-config-02: the bank of each codeset comes from one list,
# banking.zx128.codeset_valid_banks in etc/rage1-config.yml (D-29, fixed in #244;
# doc/testing/TEST-PLAN.md §5.2).
#
# datagen.pl and banktool.pl read the config next to themselves
# ($FindBin::Bin/../etc, lib/RAGE/Config.pm), so both run here from a
# temporary root: tools/ holds links to the real scripts, lib links to the
# real lib/, and etc/rage1-config.yml is the real one with the list changed
# to ( 7, 3 ).  Codesets 0 and 1 must then be in banks 7 and 3 in every
# place that names their bank: the .bank_num of each codeset function
# (game_data.c), CODESET_VALID_BANKS (game_data.h), the initializer of the
# engine's codeset_valid_banks[] (engine/src/codeset.c), and bank_bins.cfg
# (banktool).  Before #244 each tool had its own list: datagen's ( 6 )
# rejected codeset 1, banktool's ( 6, 1, 3, 7 ) put the codesets in banks 6
# and 1.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Cwd qw( abs_path );
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use Test::More;
use DatagenTest qw( make_game run_datagen add_lines slurp );
use BankTest qw( make_bank_tree run_banktool write_file );

my $root = abs_path( "$FindBin::Bin/../.." );

# the temporary root
my $alt = tempdir( CLEANUP => 1 );
make_path( "$alt/tools" );
symlink( "$root/tools/$_", "$alt/tools/$_" ) or die "symlink $_: $!" for qw( datagen.pl banktool.pl );
symlink( "$root/lib", "$alt/lib" ) or die "symlink lib: $!";
my $cfg = slurp( "$root/etc/rage1-config.yml" );
$cfg =~ s/^(banking:\n  zx128:\n(?:    .*\n)*?    codeset_valid_banks:)[^\n]*\n/$1 [ 7, 3 ]\n/m
    or die "no banking.zx128.codeset_valid_banks list in etc/rage1-config.yml\n";
write_file( "$alt/etc/rage1-config.yml", $cfg );

# datagen: the banked128 game with a second codeset function in codeset 1
my $t = make_game( '01/banked128/overlay' );
add_lines( $t, 'game_config/Game.gdata', 'END_GAME_CONFIG', 'GAME_FUNCTION	TYPE=CUSTOM NAME=cs1_fn FILE=cs1_fn.c CODESET=1' );
my $res = run_datagen( $t, datagen => "$alt/tools/datagen.pl" );
is( $res->{'status'}, 0, 'datagen accepts codeset 1 with two banks in the list' ) or diag( $res->{'err'} );
my $h = slurp( "$res->{gen}/game_data.h" );
like( $h, qr/^#define\s+CODESET_VALID_BANKS\s+\{ 7, 3 \}\s*$/m, 'game_data.h: CODESET_VALID_BANKS is the list' );
my %index = $h =~ /^#define\s+CODESET_FUNCTION_(\w+)\s+\((\d+)\)\s*$/mg;
my ( $table ) = slurp( "$res->{gen}/game_data.c" ) =~ /\ball_codeset_functions\s*\[[^\]]*\]\s*=\s*\{(.*?)\n\s*\}\s*;/s;
my @bank_num = defined $table ? $table =~ /\.bank_num\s*=\s*(\d+)/g : ();
is( $bank_num[ $index{'MENU_FN'} // 99 ], 7, 'game_data.c: menu_fn (codeset 0) has .bank_num 7' );
is( $bank_num[ $index{'CS1_FN'} // 99 ], 3, 'game_data.c: cs1_fn (codeset 1) has .bank_num 3' );

# engine: codeset N is paged in from codeset_valid_banks[ N ], initialized from CODESET_VALID_BANKS
like( slurp( "$root/engine/src/codeset.c" ), qr/^\s*uint8_t\s+codeset_valid_banks\s*\[\s*\]\s*=\s*CODESET_VALID_BANKS\s*;/m,
    'codeset.c: codeset_valid_banks[] = CODESET_VALID_BANKS' );

# banktool: codesets 0 and 1 in banks 7 and 3
my $tree = make_bank_tree( banked_code => 1000, codesets => { 0 => 100, 1 => 200 }, datasets => { 0 => 300 } );
my $bt = run_banktool( $tree, banktool => "$alt/tools/banktool.pl" );
is( $bt->{'status'}, 0, 'banktool exits 0' ) or diag( $bt->{'err'} );
my %cs_bank = map { /^codeset\s+(\d+)\s+\S+\s+(\d+)\s*$/ ? ( $2 => $1 ) : () } split( /\n/, $bt->{'cfg'} // '' );
is_deeply( \%cs_bank, { 0 => 7, 1 => 3 }, 'bank_bins.cfg: codeset 0 in bank 7, codeset 1 in bank 3' );

done_testing();

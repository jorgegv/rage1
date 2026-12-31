#!/usr/bin/env perl
# T-itemgen-01: tools/itemgen.pl (doc/testing/TEST-PLAN.md §5.4).
#
# itemgen reads one item per line on stdin and writes the patches that put it
# on its screen and, with a destination, the hotzone and the rule that take it
# (the syntax is in the header of the tool).  The expected output is written
# here by hand.  Checked:
#  - an item without destination, and one with it;
#  - comments (// and #), blank lines, leading and trailing blanks are skipped (#540);
#  - missing fields, and positions or sizes that are not integers (#540), stop
#    it with the number of the line.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use File::Temp qw( tempdir );
use Test::More;
use BankTest qw( $ROOT run_tool write_file );

my $tmp = tempdir( CLEANUP => 1 );

# itemgen( $input ): runs itemgen with $input on stdin
sub itemgen {
    write_file( "$tmp/items.txt", shift );
    return run_tool( cwd => $tmp, timeout => 30, cmd => [ 'sh', '-c', '"$0" "$1" < items.txt', $^X, "$ROOT/tools/itemgen.pl" ] );
}

my $KEY = "PATCH_SCREEN NAME=Hall\n\tITEM\tNAME=Key BTILE=KeyTile ROW=3 COL=4\nEND_SCREEN\n\n";
my $GEM = <<'END_GEM';
PATCH_SCREEN NAME=Cave
	ITEM	NAME=Gem BTILE=GemTile ROW=5 COL=6
END_SCREEN

PATCH_SCREEN NAME=Hall
	HOTZONE	NAME=Dropoff_Gem ROW=7 COL=8 WIDTH=2 HEIGHT=1 ACTIVE=1 CAN_CHANGE_STATE=1
END_SCREEN
BEGIN_RULE
	SCREEN	Hall
	WHEN	GAME_LOOP
	CHECK	HERO_OVER_HOTZONE Dropoff_Gem
	CHECK	ITEM_IS_OWNED INVENTORY_ITEM_GEM
	DO	REMOVE_FROM_INVENTORY INVENTORY_ITEM_GEM
	DO	DISABLE_HOTZONE Dropoff_Gem
	// add here your own actions triggered when the item is dropped
END_RULE

END_GEM

my %good = (
    'plain lines' => "Key KeyTile Hall 3 4\nGem GemTile Cave 5 6 Hall 7 8 2 1\n",
    'comments, blank lines and leading blanks' =>
        "# items\n\n  \t\n  Key KeyTile Hall 3 4 // the key\n   // nothing\n\tGem\tGemTile  Cave 5 6 Hall 7 8 2 1 # the gem\n",
);
for my $name ( sort keys %good ) {
    my $res = itemgen( $good{ $name } );
    is( $res->{'status'}, 0, "$name: exit 0" );
    is( $res->{'err'}, '', "$name: nothing on stderr" );
    is( $res->{'out'}, $KEY . $GEM, "$name: output" );
}

my @bad = (
    [ 'Key KeyTile Hall 3',			qr/src_row and src_col are mandatory/ ],
    [ 'Gem GemTile Cave 5 6 Hall 7 8',		qr/hotzone_width and hotzone_height are mandatory/ ],
    [ 'Key KeyTile Hall x 4',			qr/src_row and src_col must be integer values/ ],
    [ 'Key KeyTile Hall 3 -4',			qr/src_row and src_col must be integer values/ ],
    [ 'Gem GemTile Cave 5 6 Hall 7 y 2 1',	qr/dst_row, dst_col, hotzone_width and hotzone_height must be integer values/ ],
    [ 'Gem GemTile Cave 5 6 Hall 7 8 2 0x1',	qr/dst_row, dst_col, hotzone_width and hotzone_height must be integer values/ ],
);
for my $case ( @bad ) {
    my ( $line, $re ) = @$case;
    my $res = itemgen( "# comment\n$line\n" );
    isnt( $res->{'status'}, 0, "'$line': non-zero exit" );
    like( $res->{'err'}, qr/^\*\* Line 2: .*$re/, "'$line': message" );
}

done_testing();

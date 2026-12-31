#!/usr/bin/env perl
# T-banktool-04: tools/banktool.pl -m, the cell maps in what
# the datasets and codesets leave free in the banks (#530, doc/design/CELL-MAPS.md)
#
#   -pieces  the table (cells.tab.zx0) and the string of cells (cells.bin) are
#            in the banks at the addresses of _cell_map_table and
#            _cell_map_pieces, in the largest space first; every cell of the
#            string is whole in the piece that the engine takes it from (the
#            first whose .next is over the offset); the bytes before them in
#            each bank are those without -m; bank_bins.cfg has their bytes
#   -one     a string that fits in one bank: one piece
#   -exact   a string that takes all that is left, to the last byte
#   -full    one byte more is an error that says what is needed, and so is a table
#            that fits in no bank
#   -chain   -C, the cells packed with the Chain: the pieces are cut only between
#            two segments, and the engine finds all of them, in their order: the
#            ones of a piece until a length of 0, that the last one does not
#            have; with all the space used, and one byte more is the error; a
#            segment that leaves no space for the length of 0 goes to the next bank
#   -zero    -m 0, a game with SCREEN_STORE CELLMAP and nothing for the cell
#            maps: the output without -m, and when the datasets do not fit the
#            message names no other SCREEN_STORE
#   -bank4   a dataset in bank 4 of the CPC 6128 (#542): the cell maps go after it,
#            up to the end of the bank, and one byte more is the error

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_bank_tree run_tool slurp write_file );

my $WINDOW = 0x4000;
my %INPUTS = ( banked_code => 14000, codesets => { 0 => 4000 }, datasets => { 0 => 9000, 1 => 9500, 2 => 12000 } );
# what is left: 2384 bytes in bank 4, and the rest in 5, 6 and 7
my $FREE = 4 * 16384 - 14000 - 4000 - 9000 - 9500 - 12000;

sub run {
    my ( $size, $cells, $table, @opts ) = @_;	# $cells: the bytes, or how many
    my $tree = make_bank_tree( %INPUTS );
    my $dir = $tree->{'dir'};
    if ( $size ) {
        write_file( "$dir/out/cell_maps/cells.bin", @opts ? $cells : BankTest::bytes( 7, $cells ) );
        write_file( "$dir/out/cell_maps/cells.tab.zx0", BankTest::bytes( 8, $table ) );
    }
    my $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/banktool.pl", qw( -p cpc-banked -i ds -c cs -o out ), $size ? ( '-m', $size ) : (), @opts ] );
    $res->{'banks'}{ $_ } = -e "$dir/out/bank_$_.bin" ? slurp( "$dir/out/bank_$_.bin" ) : '' foreach 4 .. 7;
    $res->{'tree'} = $tree;
    return $res if $res->{'status'};
    $res->{'cfg'} = slurp( "$dir/out/bank_bins.cfg" );
    my ( $t, $p ) = slurp( "$dir/out/dataset_info.asm" ) =~ /^_cell_map_table:\n(.*?)^_cell_map_pieces:\n(.*)\z/ms;
    my $numbers = sub { return map { /^0x/ ? hex( $_ ) : $_ } $_[0] =~ /^\s*d[bw]\s+(\w+)/mg };
    $res->{'table'} = [ $numbers->( $t // '' ) ];
    my @n = $numbers->( $p // '' );
    push @{ $res->{'pieces'} }, [ splice( @n, 0, @opts ? 2 : 3 ) ] while @n;
    return $res;
}

my $plain = run();
is( $plain->{'status'}, 0, 'without -m: exit 0' ) or diag( $plain->{'err'} );
unlike( slurp( "$plain->{tree}{dir}/out/dataset_info.asm" ), qr/cell_map/, 'without -m: no cell maps in dataset_info.asm' );

# the bytes at an address of the window with a bank paged
sub in_bank { my ( $res, $bank, $address, $n ) = @_; return substr( $res->{'banks'}{ $bank }, $address - $WINDOW, $n ); }

foreach my $case ( [ '-pieces, 16 bytes', 16, 16000, 700, 4 ], [ '-pieces, 8 bytes', 8, 16000, 700, 4 ], [ '-pieces, 32 bytes', 32, 9000, 500, 2 ],
    [ '-one', 16, 5000, 700, 1 ], [ '-exact', 16, $FREE - 700 - 3 * 15, 700, 4 ] ) {
    my ( $name, $size, $cells, $table, $pieces ) = @$case;
    my $res = run( $size, $cells, $table );
    is( $res->{'status'}, 0, "$name: exit 0" ) or diag( $res->{'err'} );
    is( $res->{'err'}, '', "$name: nothing on stderr" );
    is( in_bank( $res, @{ $res->{'table'} }, $table ), BankTest::bytes( 8, $table ), "$name: the table is at its address" );
    is( scalar( @{ $res->{'pieces'} } ), $pieces, "$name: $pieces pieces" );
    my $string = BankTest::bytes( 7, $cells );
    my @bad = grep {
        my $offset = $_;
        my ( $piece ) = grep { $offset < $_->[ 2 ] } @{ $res->{'pieces'} };
        not $piece or in_bank( $res, $piece->[ 0 ], ( $piece->[ 1 ] + $offset ) & 0xffff, $size ) ne substr( $string, $offset, $size );
    } 0 .. $cells - $size;
    is_deeply( [ @bad[ 0 .. ( $#bad > 3 ? 3 : $#bad ) ] ], [], "$name: every cell is whole in its piece" );
    my %added;
    foreach my $bank ( 4 .. 7 ) {
        my $before = $plain->{'banks'}{ $bank };
        is( substr( $res->{'banks'}{ $bank }, 0, length( $before ) ), $before, "$name: bank $bank starts as without -m" );
        cmp_ok( length( $res->{'banks'}{ $bank } ), '<=', 16384, "$name: bank $bank is not over its size" );
        my $n = length( $res->{'banks'}{ $bank } ) - length( $before );
        $added{ $bank } = $n if $n;
    }
    is_deeply( { $res->{'cfg'} =~ m{^cells (\d) out/bank_\1\.bin (\d+)$}mg }, \%added, "$name: the bytes in bank_bins.cfg" );
    is( $res->{'cfg'} =~ s/^cells .*\n//mgr, $plain->{'cfg'}, "$name: the other lines of bank_bins.cfg are the same" );
}

my $res = run( 16, $FREE - 700 - 3 * 15 + 1, 700 );
isnt( $res->{'status'}, 0, '-full: it fails' );
like( $res->{'err'}, qr/the cell maps \(\d+ bytes of cells and 700 of their table\) do not fit in what is left of the banks \($FREE bytes\): 1 bytes too many; try SCREEN_STORE BTILE/, '-full: the message' );
$res = run( 16, 5000, 12500 );
like( $res->{'err'}, qr/the table needs 5616 bytes more in one bank; try SCREEN_STORE BTILE/, '-full: a table larger than any space' );

# segments of these bytes, each one after its length
sub segments { my $n = 0; return map { pack( 'v', $_ ) . BankTest::bytes( ++$n, $_ ) } @_ }
# and some that leave no space in any bank: two in each one, the table in the first
# one and a length of 0 after the others but the last
my @spaces = sort { $b <=> $a } map { 16384 - length( $plain->{'banks'}{ $_ } ) } 4 .. 7;
my @exact = map { ( 100, $spaces[ $_ ] - 104 - ( $_ < 3 ? 2 : 0 ) - ( $_ ? 0 : 700 ) ) } 0 .. 3;
foreach my $case ( [ 'four pieces', [ map { 50 + $_ * 37 % 300 } 1 .. 77 ], 4 ], [ 'one', [ 200, 300, 64 ], 1 ], [ 'exact', \@exact, 4 ],
    [ 'no space for the length of 0', [ 100, $exact[ 1 ] - 42, 41, 50 ], 2 ] ) {
    my ( $name, $lengths, $pieces ) = ( "-chain: $case->[ 0 ]", @$case[ 1, 2 ] );
    my @segments = segments( @$lengths );
    my $res = run( 16, join( '', @segments ), 700, '-C' );
    is( $res->{'status'}, 0, "$name: exit 0" ) or diag( $res->{'err'} );
    is( in_bank( $res, @{ $res->{'table'} }, 700 ), BankTest::bytes( 8, 700 ), "$name: the table is at its address" );
    is( scalar( @{ $res->{'pieces'} } ), $pieces, "$name: $pieces pieces" );
    my @got;
    foreach my $piece ( @{ $res->{'pieces'} } ) {
        my ( $bank, $address ) = @$piece;
        while ( @got < @segments ) {
            my $length = unpack( 'v', in_bank( $res, $bank, $address, 2 ) // '' );
            last if ( $length // die "$name: no length of 0 at the end of bank $bank\n" ) == 0;
            push @got, in_bank( $res, $bank, $address, $length + 2 );
            $address += $length + 2;
        }
    }
    is( scalar( @got ), scalar( @segments ), "$name: all the segments" );
    is( scalar( grep { $got[ $_ ] ne $segments[ $_ ] } 0 .. $#got ), 0, "$name: each one with its bytes" );
    cmp_ok( length( $res->{'banks'}{ $_ } ), '<=', 16384, "$name: bank $_ is not over its size" ) foreach 4 .. 7;
}
$exact[ -1 ]++;
$res = run( 16, join( '', segments( @exact ) ), 700, '-C' );
isnt( $res->{'status'}, 0, '-chain: one byte more: it fails' );
like( $res->{'err'}, qr/do not fit in what is left of the banks \($FREE bytes\): up to @{[ $exact[ -1 ] + 2 ]} bytes too many; try SCREEN_STORE BTILE/, '-chain: one byte more: the message' );

foreach my $m ( [ 'without -m' ], [ '-m 0', '-m', 0 ] ) {
    my ( $name, @opts ) = @$m;
    my @cmd = ( $^X, "$ROOT/tools/banktool.pl", qw( -p cpc-banked -i ds -c cs -o out ), @opts );
    my $dir = ( my $tree = make_bank_tree( %INPUTS ) )->{'dir'};
    is( run_tool( cwd => $dir, cmd => \@cmd )->{'status'}, 0, "-zero: $name: exit 0" );
    is( slurp( "$dir/out/$_" ), slurp( "$plain->{tree}{dir}/out/$_" ), "-zero: $name: $_ without cell maps" ) foreach qw( dataset_info.asm bank_bins.cfg );
    $tree = make_bank_tree( banked_code => 100, datasets => { map { $_ => 16000 } 0 .. 4 } );
    like( run_tool( cwd => $tree->{'dir'}, cmd => \@cmd )->{'err'},
        @opts ? qr/ more than what is free \(65436\)$/ : qr/ more than what is free \(65436\); try SCREEN_STORE CELLMAP \(doc\/manual\/16-MEMORY\.md\)$/, "-zero: $name: the message" );
}

# 10000 of banked code, a dataset of 4000, a table of 700 and the cells
foreach my $cells ( 1684, 1685 ) {
    my $tree = make_bank_tree( banked_code => 10000, datasets => { 0 => 16384, 1 => 16384, 2 => 16384, 3 => 4000 } );
    my $dir = $tree->{'dir'};
    write_file( "$dir/out/cell_maps/cells.bin", BankTest::bytes( 7, $cells ) );
    write_file( "$dir/out/cell_maps/cells.tab.zx0", BankTest::bytes( 8, 700 ) );
    my $res = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/banktool.pl", qw( -p cpc-banked -i ds -c cs -o out -m 16 ) ] );
    if ( $cells == 1684 ) {
        is( $res->{'status'}, 0, '-bank4: exit 0' ) or diag( $res->{'err'} );
        ok( slurp( "$dir/out/bank_4.bin" ) eq join( '', $tree->{'data'}{'banked_code'}, $tree->{'data'}{'dataset 3'}, BankTest::bytes( 8, 700 ), BankTest::bytes( 7, $cells ) ),
            '-bank4: the banked code, the dataset, the table and the cells' );
    } else {
        like( $res->{'err'}, qr/the cell maps .* do not fit in what is left of the banks \(2384 bytes\): 1 bytes too many/, '-bank4: one byte more: the message' );
    }
}

# the same on the ZX 128: other banks, at 0xC000
{
    my $tree = make_bank_tree( banked_code => 14000, codesets => { 0 => 4000 }, datasets => { 0 => 9000, 1 => 9500, 2 => 12000 } );
    my $dir = $tree->{'dir'};
    write_file( "$dir/out/cell_maps/cells.bin", BankTest::bytes( 7, 20000 ) );
    write_file( "$dir/out/cell_maps/cells.tab.zx0", BankTest::bytes( 8, 700 ) );
    my $zx = run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/banktool.pl", qw( -i ds -c cs -o out -m 8 ) ] );
    is( $zx->{'status'}, 0, '-zx128: exit 0' ) or diag( $zx->{'err'} );
    my ( $p ) = slurp( "$dir/out/dataset_info.asm" ) =~ /^_cell_map_pieces:\n(.*)\z/ms;
    my @n = map { /^0x/ ? hex( $_ ) : $_ } $p =~ /^\s*d[bw]\s+(\w+)/mg;
    my ( $string, $start, $bad ) = ( BankTest::bytes( 7, 20000 ), 0, 0 );
    while ( my ( $bank, $base, $next ) = splice( @n, 0, 3 ) ) {
        my $data = slurp( "$dir/out/bank_$bank.bin" );
        my $end = $next == 0xffff ? 20000 - 7 : $next;
        $bad += substr( $data, ( ( $base + $_ ) & 0xffff ) - 0xC000, 8 ) ne substr( $string, $_, 8 ) foreach $start .. $end - 1;
        $start = $end;
    }
    is( "$start $bad", '19993 0', '-zx128: every cell is whole in its piece' );
}

done_testing();

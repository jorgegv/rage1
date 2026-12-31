#!/usr/bin/env perl
# T-loader-07: the loader of the +3DOS disc, tools/loadertool.pl --p3dsk
# (doc/testing/TEST-PLAN.md §5.3, doc/design/BIN-TARGETS.md, #532).
# While +3DOS reads the files it needs bank 7 and the system variables, and
# the loader is in memory: what goes there waits elsewhere, and the program
# waits packed.  For each game, this test runs the plan of the generated
# loader (the reads of each file, the moves, the unpacking in place and the
# tail) on a model of the RAM and checks:
#   - every read writes all of its file, and nothing in bank 7, in the system
#     variables (0x5B00-0x5CB5), in the loader and its stack (0x8000-0x83FF),
#     nor over something already read;
#   - the end is the memory that the tape leaves: each bank, the program and
#     each SUB at its LOAD_ADDRESS, and the loader below the program untouched.
# And that a game that does not fit is rejected with the number of bytes too
# many: exactly that many less in bank 7 fit, and one less does not; or, if the
# room is there but not in one piece, with the size of the piece.  -c checks
# the size of the assembled loader (SKIP without z88dk-z80asm; everything needs
# z88dk-zx0, which the build uses too).

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;
use BankTest qw( $ROOT make_loader_tree run_tool slurp write_file );

plan( skip_all => 'z88dk-zx0 not on PATH' ) if not grep { -x "$_/z88dk-zx0" } split( /:/, $ENV{'PATH'} );
my $z80asm = grep { -x "$_/z88dk-z80asm" } split( /:/, $ENV{'PATH'} );

my $main_start = 0x8184;	# base_code_address of interrupts.zx128, etc/rage1-config.yml

# bytes that do not pack, different for each $seed
sub noise {
    my ( $seed, $n ) = @_;
    srand( $seed );
    return pack( 'C*', map { int( rand( 256 ) ) } 1 .. $n );
}

sub p3dsk {
    my ( $dir, @args ) = @_;
    return run_tool( cwd => $dir, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-t', '128', '--p3dsk', @args ] );
}

# the files of a game: noise bytes of the program, then zeros up to its size
sub game {
    my %o = @_;
    my $dir = make_loader_tree( target => 128, main => 1, banks => $o{'banks'}, subs => $o{'subs'} );
    my $gen = "$dir/build/generated";
    write_file( "$dir/main_CODE.bin", noise( 1, $o{'noise'} ) . "\0" x ( $o{'main'} - $o{'noise'} ) );
    write_file( "$gen/bank_$_.bin", noise( 10 + $_, $o{'banks'}{ $_ } ) ) foreach keys %{ $o{'banks'} };
    my $n = 20;
    foreach my $sub ( @{ $o{'subs'} } ) {
        write_file( "$gen/sub_$sub->{'name'}.bin", noise( $n++, $sub->{'size'} ) );
        write_file( "$gen/sub_$sub->{'name'}.bin.zx0", noise( $n++, $sub->{'zsize'} ) ) if $sub->{'compress'};
    }
    mkdir "$gen/p3dsk";
    return $dir;
}

sub generate {
    return p3dsk( shift, '-i', 'build/generated', '-o', 'build/generated/p3dsk' );
}

# the RAM: a string per bank.  Addresses from 0xC000 are in the bank given
my ( @ram, @read );
sub place {
    my ( $bank, $address ) = @_;
    return ( $address >= 0xC000 ? $bank : $address >= 0x8000 ? 2 : 5, $address & 0x3FFF );
}
sub peek { my ( $b, $o ) = place( @_[ 0, 1 ] ); return ord( substr( $ram[ $b ], $o, 1 ) ) }
sub poke { my ( $b, $o ) = place( @_[ 0, 1 ] ); substr( $ram[ $b ], $o, 1 ) = chr( $_[2] ) }
sub ldir { my ( $bank, $from, $to, $size ) = @_; poke( $bank, $to + $_, peek( $bank, $from + $_ ) ) foreach 0 .. $size - 1 }
sub memory { my ( $bank, $from, $size ) = @_; return pack( 'C*', map { peek( $bank, $from + $_ ) } 0 .. $size - 1 ) }

# dzx0_standard, in that RAM, with bank 0
sub unpack_zx0 {
    my ( $hl, $de ) = @_;
    my ( $offset, $mask, $bits, $last, $backtrack ) = ( 1, 0, 0, 0, 0 );
    my $byte = sub { $hl <= 0xFFFF or die "reads past 0xFFFF\n"; return $last = peek( 0, $hl++ ) };
    my $bit = sub {
        if ( $backtrack ) { $backtrack = 0; return $last & 1 }
        $mask >>= 1;
        if ( not $mask ) { $mask = 128; $bits = $byte->() }
        return $bits & $mask ? 1 : 0;
    };
    my $elias = sub {
        my ( $inverted ) = @_;
        my $value = 1;
        $value = $value << 1 | $bit->() ^ $inverted while not $bit->();
        return $value;
    };
    my $write = sub { $de <= 0xFFFF or die "writes past 0xFFFF\n"; poke( 0, $de++, $_[0] ) };
    my $copy = sub { $write->( peek( 0, $de - $offset ) ) foreach 1 .. $_[0] };
    my $literals = 1;
    while ( 1 ) {
        if ( $literals ) {
            $write->( $byte->() ) foreach 1 .. $elias->( 0 );
            if ( not $bit->() ) {
                $copy->( $elias->( 0 ) );
                next if not $bit->();
            }
        }
        my $high = $elias->( 1 );
        return $de if $high == 256;
        $offset = $high * 128 - ( $byte->() >> 1 );
        $backtrack = 1;
        $copy->( $elias->( 0 ) + 1 );
        $literals = not $bit->();
    }
}

sub num { my $v = shift; return $v =~ /^0x/i ? hex( $v ) : $v }

# runs the plan of a loader; returns what is wrong
sub run_plan {
    my ( $dir, $asm ) = @_;
    my @p;
    $asm =~ s/[ \t]*;.*$//mg;
    @ram = map { chr( 0xA0 + $_ ) x 16384 } 0 .. 7;
    @read = map { "\0" x 16384 } 0 .. 7;
    my %file = map { my ( $name, $address, $file ) = split; ( $name => $file ) } split( /\n/, slurp( "$dir/build/generated/p3dsk/files.txt" ) );

    my ( $files ) = $asm =~ /^p3dsk_files:\n(.*)/ms;
    while ( $files =~ s/^\s*defm "(\w+)",0xFF\n((?:\s*defb \d+\n\s*defw \d+,0x\w+\n)*)\s*defb 0xFF\n// ) {
        my ( $name, $reads ) = ( $1, $2 );
        exists( $file{ $name } ) or return "$name is not in files.txt";
        my $data = slurp( "$dir/" . delete( $file{ $name } ) );
        while ( $reads =~ /defb (\d+)\n\s*defw (\d+),(0x\w+)/g ) {
            my ( $bank, $size, $address ) = ( $1, $2, hex( $3 ) );
            ( $size and $size <= length( $data ) ) or return "$name: a read of $size bytes";
            foreach my $a ( $address .. $address + $size - 1 ) {
                my ( $b, $o ) = place( $bank, $a );
                my $over = $a > 0xFFFF ? 'the end of the memory' : $b == 7 ? 'bank 7' : $a >= 0x5B00 && $a < 0x5CB6 ? 'the system variables'
                    : $a >= 0x8000 && $a < 0x8400 ? 'the loader' : substr( $read[ $b ], $o, 1 ) eq "\1" ? 'another read' : '';
                if ( $over ) {
                    push @p, sprintf( '%s: read over %s at 0x%04X', $name, $over, $a );
                    last;
                }
                substr( $read[ $b ], $o, 1 ) = "\1";
                poke( $bank, $a, ord( substr( $data, $a - $address, 1 ) ) );
            }
            substr( $data, 0, $size, '' );
        }
        push @p, "$name: " . length( $data ) . ' bytes are not read' if length( $data );
    }
    $files =~ /^\s*defb 0xFF\s*$/ or push @p, 'the list of files does not end';
    push @p, "$_ is not read" foreach keys %file;

    my ( $moves ) = $asm =~ /^p3dsk_loaded:\n(.*?)jp p3dsk_run\n/ms;
    while ( $moves =~ /ld a,0x1(\d)\n\s*ld bc,0x7ffd\n\s*out \(c\),a\n\s*ld hl,(\S+)\n\s*ld de,(\S+)\n\s*ld bc,(\S+)\n\s*ldir/g ) {
        ldir( $1, map { num( $_ ) } $2, $3, $4 );
    }
    my ( $run ) = $asm =~ /^p3dsk_run:\n(.*?)jp 0x8184/ms;
    my $loader = memory( 0, 0x8000, 0x184 );
    $run =~ /ld hl,(\S+)\n\s*ld de,(\S+)\n\s*call dzx0_standard/ or return 'the program is not unpacked';
    hex( $2 ) == $main_start or push @p, "the program is unpacked to $2";
    my $end = eval { unpack_zx0( hex( $1 ), hex( $2 ) ) };
    push @p, "unpacking: $@" if $@;
    if ( $run =~ /ld hl,p3dsk_tail\n\s*ld de,(\S+)\n\s*ld bc,(\d+)\n\s*ldir/ ) {
        my ( $to, $size ) = ( hex( $1 ), $2 );
        my ( $tail ) = $asm =~ /^p3dsk_tail: defb ([\d,]+)$/m;
        my @tail = split( /,/, $tail );
        ( @tail == $size and $to == $end ) or push @p, 'the tail is not the rest of the program';
        poke( 0, $to + $_, $tail[ $_ ] ) foreach 0 .. $#tail;
    }
    $loader eq memory( 0, 0x8000, 0x184 ) or push @p, 'the loader is overwritten';
    return @p;
}

# a game that fits: its memory after loading is that of the tape
sub fits {
    my ( $name, $like, %o ) = @_;
    my $dir = game( %o );
    my $gen = "$dir/build/generated";
    my $res = generate( $dir );
    is( $res->{'status'}, 0, "$name: accepted" ) or return diag( $res->{'err'} );
    my $asm = slurp( "$gen/p3dsk/loader.asm" );
    ok( $asm =~ $_, "$name: the case that it tests" ) foreach @$like;
    is_deeply( [ run_plan( $dir, $asm ) ], [], "$name: nothing is read over something in use" );
    my @wrong;
    foreach my $bank ( keys %{ $o{'banks'} } ) {
        push @wrong, "bank $bank" if substr( $ram[ $bank ], 0, $o{'banks'}{ $bank } ) ne slurp( "$gen/bank_$bank.bin" );
    }
    push @wrong, 'program' if memory( 0, $main_start, $o{'main'} ) ne slurp( "$dir/main_CODE.bin" );
    foreach my $sub ( @{ $o{'subs'} } ) {
        my $data = slurp( "$gen/sub_$sub->{'name'}.bin" . ( $sub->{'compress'} ? '.zx0' : '' ) );
        push @wrong, "SUB $sub->{'name'}" if memory( 0, hex( $sub->{'load'} ), length( $data ) ) ne $data;
    }
    is_deeply( \@wrong, [], "$name: the memory of the tape" );
    SKIP: {
        skip( 'z88dk-z80asm not on PATH', 2 ) if not $z80asm;
        my $a = run_tool( cwd => "$gen/p3dsk", cmd => [ 'z88dk-z80asm', '-b', '-m', '-oloader.bin', 'loader.asm' ] );
        is( $a->{'status'}, 0, "$name: assembles" ) or diag( $a->{'out'} . $a->{'err'} );
        my $c = p3dsk( $dir, '-c', 'build/generated/p3dsk/loader.bin' );
        is( $c->{'status'}, 0, "$name: the loader fits" ) or diag( $c->{'err'} );
    }
}

my %all_banks = map { $_ => 16384 } 1, 3, 4, 6;

fits( 'no banks and no SUBs', [], main => 5000, noise => 3000, banks => {}, subs => [] );
fits( 'every kind of SUB', [ qr/call memswap/, qr/;; SUB 'low', over the system variables/ ],
    main => 18000, noise => 9000, banks => { %all_banks, 7 => 500 }, subs => [
        { name => 'high', size => 300, load => '0xD1ED' },
        { name => 'low', size => 900, load => '0x5B00' },
        { name => 'swapped', size => 1000, load => '0x6000', org => '0xD400' },
        { name => 'packed', size => 2000, zsize => 1400, load => '0x6500', org => '0xD400', compress => 1 },
    ] );
fits( 'bank 7 waits in one piece, up to bank 0', [ qr/;; bank 7, from bank 0/ ],
    main => 20000, noise => 9000, banks => { %all_banks, 7 => 16384 }, subs => [] );
fits( 'bank 7 waits in three pieces, among the SUBs', [ qr/defm "BANK7",0xFF\n(?:    defb 0\n    defw \S+\n){3}    defb 0xFF/ ],
    main => 20000, noise => 16200, banks => { %all_banks, 7 => 16384 }, subs => [ { name => 'middle', size => 8000, load => '0x5F00' } ] );
fits( 'a SUB up to 0xFFFF', [ qr/^p3dsk_tail: defb/m ],
    main => 10000, noise => 100, banks => { 1 => 100, 7 => 100 }, subs => [ { name => 'top', size => 0x1000, load => '0xF000' } ] );
fits( 'a SUB from the screen to the loader', [ qr/defm "SUB0",0xFF\n(?:    defb 0\n    defw \S+\n){3}    defb 0xFF/ ],
    main => 10000, noise => 9000, banks => { 7 => 16384 }, subs => [ { name => 'long', size => 0x3000, load => '0x5000' } ] );

# too big: the message has the number of bytes, and it is exact
sub error_of {
    my %o = @_;
    my $res = generate( game( %o ) );
    isnt( $res->{'status'}, 0, "too big, bank 7 with $o{'banks'}{7}: rejected" );
    my ( $over ) = $res->{'err'} =~ /^\*\* Error: p3dsk: the game does not fit in memory while \+3DOS loads it: (\d+) bytes too many$/m;
    ok( $over, 'too big: says how many bytes' ) or diag( $res->{'err'} );
    return $over;
}
my %big = ( main => 20000, noise => 19000, subs => [ { name => 'full', size => 0x2500, load => '0x5B00' } ] );
my $over = error_of( %big, banks => { 7 => 16384 } );
is( error_of( %big, banks => { 7 => 16384 - $over + 1 } ), 1, 'too big: one byte more than what fits' );
fits( 'the biggest that fits', [], %big, banks => { 7 => 16384 - $over } );

# a packed program that alone is too big: what the rest lacks counts too
my %big_main = ( main => 32000, noise => 32000, subs => [] );
my $over_main = error_of( %big_main, banks => { 7 => 0x8000 - 0x5CB6 } );
is( error_of( %big_main, banks => { 7 => 16384 } ), $over_main + 16384 - ( 0x8000 - 0x5CB6 ), 'too big, the program alone: bank 7 counts' );

# there is room, but not in one piece for what goes over the system variables
my @pieces = ( main => 31500, noise => 31500, banks => {} );
my @vars = ( name => 'vars', size => 438, load => '0x5B00' );
my $in_pieces = generate( game( @pieces, subs => [ { @vars }, { name => 'rest', size => 0x8000 - 0x5CB6 - 437, load => sprintf( '0x%04X', 0x5CB6 + 437 ) } ] ) );
isnt( $in_pieces->{'status'}, 0, 'no piece of 438 bytes: rejected' );
like( $in_pieces->{'err'}, qr/: SUB 'vars', over the system variables: 438 bytes that wait in one piece, and the largest free one has 437$/m, 'no piece of 438 bytes: says it' );
fits( 'a piece of 438 bytes', [], @pieces, subs => [ { @vars }, { name => 'rest', size => 0x8000 - 0x5CB6 - 438, load => sprintf( '0x%04X', 0x5CB6 + 438 ) } ] );

# the loader itself: the part below the program, as for the tape
SKIP: {
    skip( 'z88dk-z80asm not on PATH', 3 ) if not $z80asm;
    my $dir = game( main => 1000, noise => 1000, banks => {}, subs => [ map {
        { name => "s$_", size => 10, load => sprintf( '0x%04X', 0x6000 + 32 * $_ ), org => sprintf( '0x%04X', 0xD200 ) } } 1 .. 12 ] );
    is( generate( $dir )->{'status'}, 0, 'twelve swapped SUBs: accepted by the memory plan' );
    run_tool( cwd => "$dir/build/generated/p3dsk", cmd => [ 'z88dk-z80asm', '-b', '-m', '-oloader.bin', 'loader.asm' ] );
    my $res = p3dsk( $dir, '-c', 'build/generated/p3dsk/loader.bin' );
    isnt( $res->{'status'}, 0, 'twelve swapped SUBs: the loader is too big' );
    like( $res->{'err'}, qr/^\*\* Error: p3dsk: the part of the loader that runs the SUBs does not fit below the main binary: \d+ bytes too many$/m,
        'twelve swapped SUBs: says it' );
}

my $res = run_tool( cwd => $ROOT, cmd => [ $^X, "$ROOT/tools/loadertool.pl", '-t', '48', '--p3dsk', '-i', '.', '-o', '.' ] );
like( $res->{'err'}, qr/^usage: /, 'only for zx128' );

done_testing();

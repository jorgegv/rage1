package DatagenTest;

# Helpers shared by the T-datagen-* tests (doc/testing/TEST-PLAN.md §5.1).
#
# Every test works on a fresh temporary copy of a fixture game, laid out like
# the repository after "make config": <tmp>/build/game_data, <tmp>/build/game_src
# and empty <tmp>/build/generated/banked/{128,common} (as make config).  datagen runs with <tmp> as
# its working directory and the same arguments as "make data" (without -c),
# so it never touches the worktree's build/ directory.

use strict;
use warnings;
use Exporter qw( import );
use File::Basename qw( dirname );
use File::Path qw( make_path );
use File::Spec;
use File::Temp qw( tempdir );

our @EXPORT_OK = qw( $FIXDIR make_game run_datagen add_lines edit_file write_file slurp features gen_files gen_diff cell_map_cells btile_pointers );

use Cwd qw( abs_path );
my $root      = abs_path( dirname( __FILE__ ) . "/../../.." );
my $datagen   = "$root/tools/datagen.pl";
our $FIXDIR   = "$root/tests/tools/fixtures/datagen";

# make_game( @overlays ): a temporary game tree made of the base fixture with
# each overlay directory (relative to $FIXDIR, or absolute) copied on top
# (files with the same path replace the base ones); returns the tree's root
sub make_game {
    my @overlays = @_;
    my $tmp = tempdir( 'datagen-XXXXXX', TMPDIR => 1, CLEANUP => 1 );
    make_path( "$tmp/build/generated/banked/128", "$tmp/build/generated/banked/common", "$tmp/build/game_src" );
    for my $src ( 'base', @overlays ) {
        my $dir = File::Spec->file_name_is_absolute( $src ) ? $src : "$FIXDIR/$src";
        -d $dir or die "no fixture directory $dir\n";
        system( 'cp', '-r', "$dir/.", "$tmp/build/" ) == 0 or die "cp $dir failed\n";
    }
    return $tmp;
}

# run_datagen( $tmp, target => 48|128, platform => <-p>, files => [ ... ] ): runs datagen like
# "make data" (game_config, btiles, sprites, map, heroes, flow, patches/map,
# patches/flow, patches/game_config, patches/btiles, patches/sprites,
# patches/heroes, sorted within each directory) unless files gives the list
# (paths relative to $tmp); dump => 1 adds -c (build/generated/internal_state.dmp),
# args => [ ... ] adds more datagen arguments,
# seed => N sets PERL_HASH_SEED (default 0), datagen => path runs that script
# instead of tools/datagen.pl; returns { status, out, err, gen }.
# With T_COV_CAPTURE set (T-cov-01, §5.5), the .gdata files of each run are
# also copied to $T_COV_CAPTURE/<pid>-<n>/, so T-cov-01 can parse the gdata
# an owning test really feeds datagen
my $capture_n = 0;
sub run_datagen {
    my ( $tmp, %opt ) = @_;
    my @files;
    if ( $opt{'files'} ) {
        @files = @{ $opt{'files'} };
    } else {
        for my $d ( qw( game_config btiles sprites map heroes flow
                        patches/map patches/flow patches/game_config patches/btiles patches/sprites patches/heroes ) ) {
            push @files, map { s/^\Q$tmp\E\///r } sort glob( "$tmp/build/game_data/$d/*.gdata" );
        }
    }
    my @args = ( '-d', 'build/generated' );
    push @args, '-t', $opt{'target'} if defined $opt{'target'};
    push @args, '-p', $opt{'platform'} if defined $opt{'platform'};
    push @args, '-c' if $opt{'dump'};
    push @args, @{ $opt{'args'} } if $opt{'args'};

    if ( $ENV{'T_COV_CAPTURE'} ) {
        my $dir = sprintf( '%s/%d-%d', $ENV{'T_COV_CAPTURE'}, $$, $capture_n++ );
        for my $f ( grep { /\.gdata$/ } @files ) {
            make_path( dirname( "$dir/$f" ) );
            system( 'cp', "$tmp/$f", "$dir/$f" ) == 0 or die "cp $tmp/$f failed\n";
        }
    }

    my $pid = fork() // die "fork: $!";
    if ( $pid == 0 ) {
        chdir( $tmp ) or die "chdir $tmp: $!";
        open( STDOUT, '>', 'datagen.out' ) or die "datagen.out: $!";
        open( STDERR, '>', 'datagen.err' ) or die "datagen.err: $!";
        $ENV{'PERL_HASH_SEED'} = $opt{'seed'} // 0;	# fixed, so runs are comparable (§5.1)
        exec( $^X, $opt{'datagen'} // $datagen, @args, @files ) or die "exec: $!";
    }
    waitpid( $pid, 0 );
    return {
        status	=> $? >> 8,
        out	=> slurp( "$tmp/datagen.out" ),
        err	=> slurp( "$tmp/datagen.err" ),
        gen	=> "$tmp/build/generated",
    };
}

# add_lines( $tmp, $file, $before, @lines ): inserts @lines before the first
# line matching $before (a regex) in build/game_data/$file
sub add_lines {
    my ( $tmp, $file, $before, @lines ) = @_;
    my $text = slurp( "$tmp/build/game_data/$file" );
    $text =~ s/^(?=\s*$before)/join( '', map { "\t$_\n" } @lines )/me
        or die "add_lines: no line matching $before in $file\n";
    write_file( $tmp, $file, $text );
}

# edit_file( $tmp, $file, $from, $to ): replaces the first match of $from (a
# regex) with $to in build/game_data/$file
sub edit_file {
    my ( $tmp, $file, $from, $to ) = @_;
    my $text = slurp( "$tmp/build/game_data/$file" );
    $text =~ s/$from/$to/m or die "edit_file: no match for $from in $file\n";
    write_file( $tmp, $file, $text );
}

# write_file( $tmp, $file, $content ): creates or replaces build/game_data/$file
sub write_file {
    my ( $tmp, $file, $content ) = @_;
    my $path = "$tmp/build/game_data/$file";
    make_path( dirname( $path ) );
    open( my $fh, '>', $path ) or die "$path: $!";
    print $fh $content;
    close( $fh );
}

sub slurp {
    my $f = shift;
    open( my $fh, '<', $f ) or die "$f: $!";
    local $/;
    my $text = <$fh>;
    close( $fh );
    return $text // '';
}

# features( $res ): the BUILD_FEATURE_* names in the run's features.h, sorted
sub features {
    my $res = shift;
    return [ sort map { /^#define BUILD_FEATURE_(\w+)$/ ? $1 : () } split( /\n/, slurp( "$res->{gen}/features.h" ) ) ];
}

# gen_files( $dir ): the files under $dir, as sorted relative paths
sub gen_files {
    my $dir = shift;
    my @files;
    my @todo = ( '' );
    while ( @todo ) {
        my $rel = shift @todo;
        opendir( my $dh, "$dir/$rel" ) or die "$dir/$rel: $!";
        for my $e ( grep { !/^\.\.?$/ } readdir( $dh ) ) {
            my $p = $rel eq '' ? $e : "$rel/$e";
            if ( -d "$dir/$p" ) { push @todo, $p } else { push @files, $p }
        }
        closedir( $dh );
    }
    return [ sort @files ];
}

# gen_diff( $dir_a, $dir_b ): undef if both trees hold the same files with the
# same contents, otherwise a description of the first difference
sub gen_diff {
    my ( $da, $db ) = @_;
    my ( $fa, $fb ) = ( gen_files( $da ), gen_files( $db ) );
    my $la = join( ' ', @$fa );
    my $lb = join( ' ', @$fb );
    return "file lists differ: [$la] vs [$lb]" if $la ne $lb;
    for my $f ( @$fa ) {
        my @x = split( /\n/, slurp( "$da/$f" ), -1 );
        my @y = split( /\n/, slurp( "$db/$f" ), -1 );
        for my $i ( 0 .. ( $#x > $#y ? $#x : $#y ) ) {
            my ( $p, $q ) = ( $x[ $i ] // '<EOF>', $y[ $i ] // '<EOF>' );
            return sprintf( "%s line %d: '%s' vs '%s'", $f, $i + 1, $p, $q ) if $p ne $q;
        }
    }
    return undef;
}

# btile_pointers( $c ): the pointers to the cells of each frame of each BTile in
# the C source of a dataset, as the engine reads them: from the table of BTiles,
# through btile_tiles.  Returns { name => [ [ C pointer, ... ] of each frame ] };
# a pointer out of btile_tiles is undef
sub btile_pointers {
    my $c = shift;
    my ( $pool ) = $c =~ /^uint8_t \*btile_tiles\[ \d+ \] = \{\n(.*?)^\};/ms;
    my @pool = ( $pool // '' ) =~ /^\t(.*?),\t/mg;
    my ( $table ) = $c =~ /^struct btile_s all_btiles\[ \d+ \] = \{\n(.*?)^\};/ms;
    my @names = $c =~ /^\/\/ Start of Big tile '(\w+)'$/mg;
    my %pointers;
    foreach my $btile ( split( /\n/, $table // '' ) ) {
        my $name = shift( @names );
        my ( $rows, $cols ) = $btile =~ /(\d+), (?:\.num_cols = )?(\d+), /;
        my ( $frames ) = $btile =~ /\.frames/ ? $c =~ /^struct btile_frame_s btile_${name}_frames\[ \d+ \] = \{\n(.*?)^\};/ms : $btile;
        $pointers{ $name } = [ map { [ @pool[ $_ .. $_ + $rows * $cols - 1 ] ] } $frames =~ /&btile_tiles\[ (\d+) \]/g ];
    }
    return \%pointers;
}

# cell_map_cells( $bytes, $table, $size, $chain ): the cell of each number of the
# cell maps (undef for 0), from the bytes of the cells and their table, as the
# engine reads them (doc/design/CELL-MAPS.md): packed with the Chain, or overlapped.
# Dies if something in them is not right.  Returns them, and in the second place
# the number of segments with the Chain, or the bytes used without it
sub cell_map_cells {
    my ( $bytes, $table, $size, $chain ) = @_;
    my ( @table ) = unpack( 'C*', $table );
    my $last = pop( @table );
    $last == ( $chain ? 0x11 : 0 ) or die "the table ends with $last\n";
    my ( $address, $segments, $end, $stored, @cells ) = ( $chain ? 0 : -$size, 0, 0, undef, undef );
    foreach my $b ( @table ) {
        if ( not $chain ) {
            die "a 0 in the table\n" if not $b;
            $address += $b & ( $size == 32 ? 0x3f : 0x1f );
            $stored = substr( $bytes, $address, $size );
        } elsif ( $b & 0x10 ) {		# a segment: its length and a cell
            die "a segment ends in $address, not in $end\n" if $address != $end;
            $end = $address + 2 + unpack( 'v', substr( $bytes, $address, 2 ) );
            $stored = substr( $bytes, $address + 2, $size );
            $address += 2 + $size;
            $segments++;
        } elsif ( $b & 0x01 ) {		# the bytes that change
            foreach my $i ( 0 .. $size - 1 ) {
                $last = ord( substr( $bytes, $address++, 1 ) ) if $i % 8 == 0;
                substr( $stored, $i, 1 ) = substr( $bytes, $address++, 1 ) if $last & 0x80 >> $i % 8;
            }
        }
        die "a cell out of the bytes\n" if length( $stored ) != $size or $address > length( $bytes );
        my @columns = unpack( '(a8)*', $stored );
        @columns = map { scalar( reverse( $_ ) ) } @columns if $b & 0x40;
        if ( $size < 32 and $b & 0x20 ) {
            @columns = map { join( '', map { pack( 'B8', $size == 8 ? scalar( reverse( $_ ) ) : reverse( substr( $_, 0, 4 ) ) . reverse( substr( $_, 4 ) ) ) } unpack( '(B8)*', $_ ) ) } reverse( @columns );
        }
        push @cells, join( '', @columns );
    }
    die "bytes after the last segment\n" if $chain and ( $address != $end or $end != length( $bytes ) );
    return ( \@cells, $chain ? $segments : $address + $size );
}

1;

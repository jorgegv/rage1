#!/usr/bin/env perl
# T-lib-05: tests/lib/buildcheck.pl on hand-made build trees: every check
# passes on a consistent tree and fails on a doctored one.  The trees use the
# real etc/rage1-config.yml and engine sources (interrupts.c, dataset.h,
# codeset.c).  The 128K tree's datasets are compressed with z88dk-zx0 (PATH).

use strict;
use warnings;
use FindBin;
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use File::Basename qw( dirname );
use Test::More;

my $buildcheck = "$FindBin::Bin/../lib/buildcheck.pl";

# size of a fixture file: a number is a zero-filled file of that size
sub fsize { $_[0] =~ /^\d+$/ ? $_[0] : length( $_[0] ) }

# ZX0-compressed copy of a string (z88dk-zx0)
sub zx0 {
    my $dir = tempdir( CLEANUP => 1 );
    open( my $fh, '>:raw', "$dir/in" ) or die "$dir/in: $!";
    print $fh $_[0];
    close $fh;
    system( 'sh', '-c', 'exec z88dk-zx0 "$1" "$2" >/dev/null 2>&1', 'sh', "$dir/in", "$dir/in.zx0" ) == 0 or die "z88dk-zx0 failed";
    open( $fh, '<:raw', "$dir/in.zx0" ) or die "$dir/in.zx0: $!";
    local $/;
    return <$fh>;
}

# 128K datasets 0 and 1, both in bank 1 (2271 bytes): the compressed blobs
# one after the other, then padding; dataset_info.asm gives their places
my @dataset = ( pack( 'C*', map { $_ * 7 % 256 } 0 .. 1567 ), pack( 'C*', map { 255 - $_ % 256 } 0 .. 678 ) );
my @blob = map { zx0( $_ ) } @dataset;
my $bank1 = $blob[0] . $blob[1];
$bank1 .= "\0" x ( 2271 - length( $bank1 ) );
# dataset_info.asm (as tools/banktool.pl writes it) for blobs stored one
# after the other in bank 1
sub dataset_info {
    my ( $asm, $offset ) = ( "section         code_crt_common\n\npublic\t\t_dataset_info\n\n_dataset_info:\n", 0 );
    foreach my $n ( 0 .. $#_ ) {
        $asm .= "\t\t;; dataset $n\n\t\tdb\t1\t;; bank number\n\t\tdw\t" . length( $_[ $n ] ) . "\t;; size\n"
            . "\t\tdw\t$offset\t;; offset into bank\n";
        $offset += length( $_[ $n ] );
    }
    return $asm;
}
my $dataset_info = dataset_info( @blob );

sub map_line {
    my ( $name, $value, $kind, $scope, $module, $section, $file ) = @_;
    return sprintf( "%-31s = \$%04X ; %s, %s, %s, %s, %s, %s\n", $name, $value, $kind, $scope,
        ( $kind eq 'const' and $module eq '' ) ? 'def' : '', $module, $section, $file );
}

sub const { map_line( $_[0], $_[1], 'const', 'public', '', '', '' ) }
sub addr  { map_line( $_[0], $_[1], 'addr', 'public', $_[2], $_[3], $_[4] ) }

# TAP image: a number is a headerless data block of that size (flag 255);
# [ PROGRAM => len ] and [ CODE => start, len ] are a header and its data
# block; [ HEADER => type, len, start ] a header alone; [ DATA => flag, len ]
sub tap_block {
    my ( $flag, $data ) = @_;
    my $ck = $flag;
    $ck ^= $_ for unpack( 'C*', $data );
    return pack( 'vC', length( $data ) + 2, $flag ) . $data . chr( $ck );
}
sub tap_header { tap_block( 0, pack( 'CA10vvv', $_[0], 'name', $_[1], $_[2], 32768 ) ) }
sub tap_bytes {
    my $tap = '';
    foreach my $b ( @_ ) {
        if    ( not ref $b )            { $tap .= tap_block( 255, "\0" x $b ) }
        elsif ( $b->[0] eq 'PROGRAM' )  { $tap .= tap_header( 0, $b->[1], 10 ) . tap_block( 255, "\0" x $b->[1] ) }
        elsif ( $b->[0] eq 'CODE' )     { $tap .= tap_header( 3, $b->[2], $b->[1] ) . tap_block( 255, "\0" x $b->[2] ) }
        elsif ( $b->[0] eq 'HEADER' )   { $tap .= tap_header( $b->[1], $b->[2], $b->[3] ) }
        else                            { $tap .= tap_block( $b->[1], "\0" x $b->[2] ) }
    }
    return $tap;
}

# The asm loader and the TAP are generated from the tree's other files
# (target, __CODE_head, asmloader.bin, bank_N.bin and sub_N.bin sizes), so
# they stay consistent when a test changes those; main is 100 bytes.
sub loads {
    my $f = shift;
    my $t128 = ( $f->{'build/generated/features.h'} // '' ) =~ /ZX_TARGET_128/;
    my ( $main ) = $f->{'main.map'} =~ /^__CODE_head\s+= \$([0-9A-F]{4})/m;
    my @banks = sort { $a->[0] <=> $b->[0] } map { m{/bank_(\d+)\.bin$} ? [ $1, fsize( $f->{ $_ } ) ] : () } keys %$f;
    my @subs = map { [ $_, fsize( $f->{ $_ } ) ] } sort grep { m{/sub_\w+\.bin$} } keys %$f;
    return ( $t128 ? 0x8000 : 0x5E00, $f->{'build/generated/asmloader/asmloader.bin'}, $t128 ? \@banks : [], hex( $main ), \@subs );
}
sub gen_asm {
    my ( $org, undef, $banks, $main, $subs ) = loads( shift );
    my $load = sub { "    ld a,0xff\n    ld de,$_[0]\n    ld ix,$_[1]\n    scf\n    call LD_BYTES\n    jp nc,to_basic\n" };
    my $asm = sprintf( "    org 0x%04x\n    defc LD_BYTES = 1366\n    di\n", $org );
    $asm .= "    ld a,$_->[0]\n    call bswitch\n" . $load->( $_->[1], '0xc000' ) for @$banks;
    $asm .= "    xor a\n    call bswitch\n" if @$banks;
    $asm .= $load->( 100, sprintf( '0x%04x', $main ) );
    $asm .= $load->( $_->[1], '0xd1ed' ) for @$subs;
    return $asm . sprintf( "    di\n    jp 0x%04x\nbswitch:\n    ld a,0x10\n    ret\n", $main );
}
sub gen_tap {
    my ( $org, $len, $banks, undef, $subs ) = loads( shift );
    return tap_bytes( [ PROGRAM => 38 ], [ CODE => $org, $len // 0 ], ( map { $_->[1] } @$banks ), 100, map { $_->[1] } @$subs );
}

# B-24: listing lines of compiled C (z88dk --list --c-code-in-asm): a
# function header, then "<line> <address> <bytes> <instruction>"
sub lis {
    my ( $func, @insns ) = @_;
    return "   261                          ; Function $func\n"
        . "   262                          ; ---------------------------------\n"
        . "   263                          _$func:\n"
        . join( '', map { sprintf( "   %3d  %04x  00                \t%s\n", 264 + $_, $_, $insns[ $_ ] ) } 0 .. $#insns );
}
# a function with its frame: IX set before it is used
my $lis_ok = lis( 'f', "push\tix", "ld\tix,\t+0", "add\tix, sp", "push\taf",
    "ld\ta, (_x)", ";engine/src/f.c:7: y = (ix+2); // a C line names ix", "ld\t(ix-2),a",
    "ld\tbc,-2", "ld\thl,_x", "call\t____sdcc_2_copy_src_mhl_dst_bcix", "pop\taf", "pop\tix", "ret" );
# the miscompile of #483 (z88dk 2.5, -SO3 --opt-code-size, the code-size
# peephole rules): "push ix" and no frame setup, then a helper that writes
# through IX
my $lis_bad = lis( 'f', "push\tix", "push\taf", "ld\t(_dir), hl",
    "ld\tbc,-2", "ld\thl,_dir", "call\t____sdcc_2_copy_src_mhl_dst_bcix", "pop\tbc", "push\tbc", "pop\taf", "pop\tix", "ret" );

# generated banked function definitions (tools/check_banked_code_definitions.pl)
my %banked = (
    'engine/src/f.c.lis' => $lis_ok,
    'build/generated/banked_function_defs.h' => "#define BANKED_FUNCTION_INIT_BEEPER 0\n#define BANKED_FUNCTION_BULLET_ADD 1\n"
        . "#define BANKED_FUNCTION_MAX_ID 1\n"
        . "#define init_beeper() ( memory_call_banked_function( BANKED_FUNCTION_INIT_BEEPER ) )\n"
        . "#define bullet_add() ( memory_call_banked_function( BANKED_FUNCTION_BULLET_ADD ) )\n",
    'build/generated/banked/128/00banked_function_table.asm' => "extern _init_beeper\nextern _bullet_add\n_all_banked_functions:\n"
        . "        dw      _init_beeper ;; index 0\n        dw      _bullet_add ;; index 1\n",
);

# file => content; a number is a binary file of that size; a code ref
# generates the content from the other files
my %t128 = (
    %banked,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_128\n#define BUILD_FEATURE_SPRITE_ENGINE_SP1\n",
    'build/generated/game_data.h' => "#define BUILD_MAX_HEAP_SPRITE_USAGE\t\t1788\n"
        . "#define CODESET_VALID_BANKS\t{ 6 }\n"
        . "#define CODESET_FUNCTION_MY_FN\t(0)\n"
        . "#define CALL_CODESET_FUNCTION_MY_FN()  (codeset_call_function( CODESET_FUNCTION_MY_FN ))\n",
    'build/generated/game_data.c' => "struct codeset_function_info_s all_codeset_functions[ 1 ] = { \n"
        . "\t{ .bank_num = 6, .local_function_num = 0 },\n};\n",
    'build/generated/dataset_info.asm' => $dataset_info,
    'build/generated/asmloader/asmloader.asm' => \&gen_asm,
    'build/generated/asmloader/asmloader.bin' => 100,
    'game-zx128.tap' => \&gen_tap,
    'main.map' => const( '__CODE_head', 0x8184 )
        . const( '__code_compiler_tail', 0xB200 )
        . const( '__data_user_tail', 0xCAC2 )
        . map_line( 'REGISTER_SP', 0x8181, 'const', 'local', 'zx_crt_asm_m4', '', 'zx_crt.asm.m4:17' )
        . map_line( 'CRT_STACK_SIZE', 0x80, 'const', 'local', 'zx_crt_asm_m4', '', 'zx_crt.asm.m4:33' )
        . map_line( 'SP1V_UPDATELISTH', 0xD1ED, 'const', 'public', 'zx_crt_asm_m4', '', 'config_zx_public.inc:1269' )
        . map_line( 'SP1V_UPDATEARRAY', 0xD200, 'const', 'public', 'zx_crt_asm_m4', '', 'config_zx_public.inc:1266' )
        . map_line( 'BIG_CONSTANT', 0, 'const', 'public', 'x', '', 'x.inc:1' ) =~ s/\$0000/\$FFFFFFFFFF/r
        . addr( '_engine_fn', 0xB000, 'engine_c', 'code_compiler', 'engine/src/engine.c:10' )
        . addr( '_test_case', 0xB100, 'test_c', 'code_compiler', 'build/game_src/test.c:20' )
        . addr( 'test_loop', 0xB120, 'test_c', 'code_compiler', 'build/game_src/test.c:30' )
        . addr( '_rt_check', 0xB180, 'rt_c', 'code_compiler', 'build/game_src/rt.c:40' ),
    'engine/banked_code/banked_code.map' => addr( '_all_banked_functions', 0xC000, 'table', 'code_compiler', 'table.asm:28' ),
    'engine/banked_code/banked_code.bin' => 13093,
    'build/generated/bank_bins.cfg' => "# <type> <bank_num> <path> <codesets/datasets>\n"
        . "dataset 1 build/generated/bank_1.bin 0 1\n"
        . "codeset 6 build/generated/bank_6.bin 0\n",
    'build/generated/bank_1.bin' => $bank1,
    'build/generated/bank_4.bin' => 13093,
    'build/generated/bank_6.bin' => 76,
    'build/generated/codesets/codeset_0.bin' => 76,
    'build/generated/codesets/codeset_0.map' => addr( '_all_codeset_assets', 0xC000, 'codeset_data_asm', 'code_compiler', 'codeset_data.asm:14' )
        . addr( '_my_fn', 0xC009, 'user_functions_c', 'code_compiler', 'user_functions.c:747' ),
    'build/generated/datasets/dataset_0.bin.save' => $dataset[0],
    'build/generated/datasets/dataset_0.map' => addr( '_all_assets_dataset_0', 0x5B00, 'dataset_data_asm', 'data_compiler', 'dataset_data.asm:17' )
        . const( '__rodata_compiler_tail', 0x6120 ) . const( '__bss_compiler_tail', 0x6120 ),
    'build/generated/datasets/dataset_1.bin.save' => $dataset[1],
    'build/generated/datasets/dataset_1.map' => addr( '_all_assets_dataset_1', 0x5B00, 'dataset_data_asm', 'data_compiler', 'dataset_data.asm:17' ),
    'engine/src/memory.c.lis' => "   915                          _init_memory:\n"
        . "   917  0000  210479            \tld\thl,0x7904\n"
        . "   920  0006  21fc06            \tld\thl,0x06fc\n"
        . "   921  0009  e5                \tpush\thl\n"
        . "   922  000a  210479            \tld\thl,0x7904\n"
        . "   924  000e  cd0000            \tcall\t_heap_init_callee\n",
    'build.log' => "engine/src/btile.c:176: warning 110: conditional flow changed by optimizer: so said EVELYN the modified DOG\n"
        . "engine/src/map.c:71: warning 85: in function map_draw_screen unreferenced local variable : 'i'\n"
        . "Checking LOWMEM symbols...OK\n"
        . "Checking all compiler sections in MMAP.INC...\n"
        . "Build completed SUCCESSFULLY\n",
);

my %t48 = (
    %banked,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_48\n#define BUILD_FEATURE_SPRITE_ENGINE_SP1\n",
    'build/generated/asmloader/asmloader.asm' => \&gen_asm,
    'build/generated/asmloader/asmloader.bin' => 23,
    'game-zx48.tap' => \&gen_tap,
    'main.map' => const( '__CODE_head', 0x5F00 )
        . const( '__data_user_tail', 0x9FDF )
        . map_line( 'REGISTER_SP', 0xD1D1, 'const', 'local', 'zx_crt_asm_m4', '', 'zx_crt.asm.m4:25' )
        . map_line( 'SP1V_UPDATELISTH', 0xD1ED, 'const', 'public', 'zx_crt_asm_m4', '', 'config_zx_public.inc:1269' ),
);

my %t48jsp = (
    %t48,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_48\n#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n",
    'main.map' => const( '__CODE_head', 0x5F00 )
        . const( '__data_user_tail', 0xA668 )
        . map_line( 'REGISTER_SP', 0xE7E7, 'const', 'local', 'zx_crt_asm_m4', '', 'zx_crt.asm.m4:25' )
        . map_line( 'SP1V_UPDATELISTH', 0xD1ED, 'const', 'public', 'zx_crt_asm_m4', '', 'config_zx_public.inc:1269' )
        . map_line( '_jsp_bat', 0xE840, 'const', 'public', 'jsp_data_c', 'bss_compiler', 'jsp_data.c:231' )
        . map_line( '_jsp_rottbl', 0xF200, 'const', 'public', 'jsp_data_c', 'bss_compiler', 'jsp_data.c:227' ),
);

my %t128jsp = (
    %t128,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_128\n#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n",
    # no heap with JSP
    'build/generated/game_data.h' => $t128{'build/generated/game_data.h'} =~ s/1788/0/r,
    'engine/src/memory.c.lis' => "   915                          _init_memory:\n   917  0000  c9                \tret\n",
    'main.map' => $t128{'main.map'} =~ s/\$CAC2/\$D1C2/r
        . map_line( '_jsp_bat', 0xE840, 'const', 'public', 'jsp_data_c', 'bss_compiler', 'jsp_data.c:231' ),
);

# write a tree, with edits applied: { file => sub { $_ is the content } };
# generated files are edited after they are generated from the others
sub tree {
    my ( $base, %edit ) = @_;
    my $dir = tempdir( CLEANUP => 1 );
    my %files = %$base;
    my @generated = grep { ref $files{ $_ } eq 'CODE' } keys %files;
    my %is_gen = map { $_ => 1 } @generated;
    my $apply = sub {
        my $f = shift;
        if ( not defined $edit{ $f } ) {
            delete $files{ $f };
        } elsif ( ref $edit{ $f } ) {
            local $_ = $files{ $f };
            $edit{ $f }->();
            $files{ $f } = $_;
        } else {
            $files{ $f } = $edit{ $f };
        }
    };
    $apply->( $_ ) for grep { not $is_gen{ $_ } } keys %edit;
    my %snapshot = %files;
    $files{ $_ } = $files{ $_ }->( \%snapshot ) for @generated;
    $apply->( $_ ) for grep { $is_gen{ $_ } } keys %edit;
    foreach my $f ( keys %files ) {
        make_path( dirname( "$dir/$f" ) );
        open( my $fh, '>:raw', "$dir/$f" ) or die "$dir/$f: $!";
        print $fh ( $files{ $f } =~ /^\d+$/ ? "\0" x $files{ $f } : $files{ $f } );
        close $fh;
    }
    return $dir;
}

# run buildcheck: returns ( exit status, { case => 'PASS' | 'FAIL ...' }, output )
sub check {
    my ( $dir, @args ) = @_;
    my $out = `$^X $buildcheck -d $dir @args 2>&1`;
    my $status = $? >> 8;
    my %cases = $out =~ /^CASE (\S+) (PASS|FAIL.*)$/mg;
    return ( $status, \%cases, $out );
}

sub verdicts {
    my ( $name, $dir, $args, $want ) = @_;
    my ( $status, $cases, $out ) = check( $dir, @$args );
    my %got = map { $_ => ( $cases->{ $_ } =~ /^(PASS|FAIL)/ )[0] } keys %$cases;
    is_deeply( \%got, $want, $name ) or diag( $out );
    my $any_fail = grep { $_ eq 'FAIL' } values %$want;
    is( $status, $any_fail ? 1 : 0, "$name: exit status" );
    unlike( $out, qr/^(?!CASE ).+/m, "$name: only CASE lines" );
}

# the checks each target runs
my @c128 = qw( B-04 B-05 B-06 B-07 B-08 B-09 B-10 B-11 B-12 B-13 B-17 B-24 );
my @c48  = qw( B-06 B-07 B-10 B-11 B-17 B-24 );
sub want {
    my ( $ids, @fail ) = @_;
    my %w = map { $_ => 'PASS' } @$ids;
    $w{ $_ } = 'FAIL' for @fail;
    return \%w;
}

my %pass128 = map { $_ => 'PASS' } @c128, qw( B-22 B-02 B-16a B-16b );

# consistent trees
my $d = tree( \%t128 );
verdicts( '128K SP1 consistent', $d, [ '-u', '-l', "$d/build.log" ], \%pass128 );
verdicts( '128K JSP consistent', tree( \%t128jsp ), [], want( \@c128 ) );
verdicts( '48K SP1 consistent', tree( \%t48 ), [ '-u' ], want( \@c48 ) );
verdicts( '48K JSP consistent', tree( \%t48jsp ), [], want( \@c48 ) );

{
    my ( undef, undef, $out ) = check( tree( \%t128 ), '-t', 'mygame' );
    like( $out, qr/^CASE B-06\@mygame PASS$/m, '-t tags the case IDs' );
}

# B-05
sub v128 {
    my ( $name, $edits, @fail ) = @_;
    verdicts( $name, tree( \%t128, %$edits ), [], want( \@c128, @fail ) );
}
v128( 'B-05 16384 bytes is the limit', { 'build/generated/bank_4.bin' => 16384 } );
v128( 'B-05 bank_N.bin too big', { 'build/generated/bank_4.bin' => 16385 }, 'B-05' );
v128( 'B-05 codeset too big', { 'build/generated/codesets/codeset_0.bin' => 16385 }, 'B-05' );
v128( 'B-05 banked_code.bin too big', { 'engine/banked_code/banked_code.bin' => 16385 }, 'B-05' );
v128( 'B-05 banked_code.bin missing', { 'engine/banked_code/banked_code.bin' => undef }, 'B-05' );
v128( 'B-05 no bank_N.bin', { map { $_ => undef } grep { m{/bank_\d+\.bin$} } keys %t128 }, 'B-05', 'B-11', 'B-12' );

# B-06
v128( 'B-06 banked functions not at 0xC000', { 'engine/banked_code/banked_code.map' => sub { s/\$C000/\$C001/ } }, 'B-06' );
v128( 'B-06 codeset assets not at 0xC000', { 'build/generated/codesets/codeset_0.map' => sub { s/\$C000/\$C100/ } }, 'B-06' );
v128( 'B-06 codeset assets symbol missing', { 'build/generated/codesets/codeset_0.map' => '' }, 'B-06', 'B-13' );
v128( 'B-06 dataset not at 0x5B00', { 'build/generated/datasets/dataset_1.map' => sub { s/\$5B00/\$5B01/ } }, 'B-06' );
v128( 'B-06 dataset map missing', { 'build/generated/datasets/dataset_1.map' => undef }, 'B-06', 'B-08' );
v128( 'B-06 main code not at base_code_address', { 'main.map' => sub { s/(__CODE_head\s+= )\$8184/${1}\$8185/ } }, 'B-06' );
v128( 'B-06 loader jumps elsewhere', { 'build/generated/asmloader/asmloader.asm' => sub { s/jp 0x8184/jp 0x5f00/ } }, 'B-06' );
v128( 'B-06 no datasets', { 'build/generated/bank_bins.cfg' => sub { s/^dataset.*\n//m } }, 'B-04', 'B-06', 'B-12' );
v128( 'B-06 listed dataset without files', { 'build/generated/bank_bins.cfg' => sub { s/ 0 1$/ 0 1 2/m } }, 'B-04', 'B-06', 'B-08', 'B-12' );
v128( 'B-06 listed codeset without map', { 'build/generated/bank_bins.cfg' => sub { s/(codeset .*) 0$/$1 0 1/m } }, 'B-06', 'B-13' );
v128( 'B-06 bank_bins.cfg missing', { 'build/generated/bank_bins.cfg' => undef }, 'B-04', 'B-06', 'B-08', 'B-12', 'B-13' );

# B-07
v128( 'B-07 128K SP1 end at the SP1 data start', { 'main.map' => sub { s/\$CAC2/\$D1ED/ } } );
v128( 'B-07 128K SP1 end above the SP1 data start', { 'main.map' => sub { s/\$CAC2/\$D1EE/ } }, 'B-07' );
verdicts( 'B-07 128K JSP end above the JSP data start', tree( \%t128jsp, 'main.map' => sub { s/\$D1C2/\$E841/ } ), [],
    want( \@c128, 'B-07' ) );
verdicts( 'B-07 48K SP1 end above the IV table', tree( \%t48, 'main.map' => sub { s/\$9FDF/\$D001/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K JSP end above the IV table, below the JSP data', tree( \%t48jsp, 'main.map' => sub { s/\$A668/\$E601/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K unknown ISR address', tree( \%t48, 'main.map' => sub { s/\$D1D1/\$D2D2/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K JSP without JSP data symbols', tree( \%t48jsp, 'main.map' => sub { s/^_jsp_.*\n//mg } ), [],
    want( \@c48, 'B-07' ) );

v128( 'B-07 no sprite engine in features.h', { 'build/generated/features.h' => sub { s/^.*SPRITE_ENGINE.*\n//m } }, 'B-07' );
v128( 'B-07 two sprite engines in features.h', { 'build/generated/features.h' => sub { $_ .= "#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n" } }, 'B-07' );

# B-08: heap 0x7904-0x7FFF; a dataset may end at 0x7904 at most (a new
# dataset_0.bin.save no longer matches its compressed copy: B-12 fails)
my $max_ds = 0x7904 - 0x5B00;
v128( 'B-08 largest dataset touching the heap', { 'build/generated/datasets/dataset_0.bin.save' => $max_ds }, 'B-12' );
v128( 'B-08 dataset overlapping the heap', { 'build/generated/datasets/dataset_0.bin.save' => $max_ds + 1 }, 'B-04', 'B-08', 'B-12' );
v128( 'B-08 dataset BSS overlapping the heap', { 'build/generated/datasets/dataset_0.map' => sub { s/(__bss_compiler_tail\s+= )\$6120/${1}\$7905/ } }, 'B-08' );
v128( 'B-08 dataset BSS touching the heap', { 'build/generated/datasets/dataset_0.map' => sub { s/(__bss_compiler_tail\s+= )\$6120/${1}\$7904/ } } );
v128( 'B-08 heap size differs from BUILD_MAX_HEAP_SPRITE_USAGE', { 'build/generated/game_data.h' => sub { s/1788/1700/ } }, 'B-08' );
v128( 'B-08 heap not ending at the IV table', { 'engine/src/memory.c.lis' => sub { s/0x7904/0x7900/g } }, 'B-08' );
my $lis_hl = "   915                          _init_memory:\n"
    . "   920  0006  21fc06            \tld\thl,0x06fc\n"
    . "   921  0009  e5                \tpush\thl\n"
    . "   922  000a  2679              \tld\th,0x79\n"
    . "   923  000c  2e04              \tld\tl,0x04\n"
    . "   924  000e  e5                \tpush\thl\n"
    . "   925  000f  cd0000            \tcall\t_heap_init_callee\n";
v128( 'B-08 heap start pushed after ld h / ld l', { 'engine/src/memory.c.lis' => $lis_hl } );
v128( 'B-08 heap start pushed after ld h, wrong', { 'engine/src/memory.c.lis' => $lis_hl =~ s/h,0x79/h,0x78/r }, 'B-08' );
verdicts( 'B-08 JSP: a heap', tree( \%t128jsp, 'engine/src/memory.c.lis' => $lis_hl,
    'build/generated/game_data.h' => $t128{'build/generated/game_data.h'} ), [], want( \@c128, 'B-08' ) );
verdicts( 'B-08 JSP: the largest dataset reaches the IV table', tree( \%t128jsp,
    'build/generated/datasets/dataset_0.bin.save' => 0x8000 - 0x5B00 ), [], want( \@c128, 'B-12' ) );
verdicts( 'B-08 JSP: a dataset one byte into the IV table', tree( \%t128jsp,
    'build/generated/datasets/dataset_0.bin.save' => 0x8000 - 0x5B00 + 1 ), [], want( \@c128, 'B-04', 'B-08', 'B-12' ) );
v128( 'B-08 heap_init call not found',{ 'engine/src/memory.c.lis' => sub { s/_heap_init_callee/_other/ } }, 'B-04', 'B-08' );

# B-04: the dataset limit is iv_table_addr - 0x5B00 - heap size = 0x8000 -
# 0x5B00 - 1788 = 7684 bytes; datagen's old limit (D-01, fixed in #219) used
# base_code_address 0x8184 instead: 8072 bytes.  ds0() gives dataset 0 new
# content, with its compressed copy and dataset_info.asm to match.
sub ds0 {
    my @b = ( zx0( $_[0] ), $blob[1] );
    return { 'build/generated/datasets/dataset_0.bin.save' => $_[0], 'build/generated/bank_1.bin' => $b[0] . $b[1],
        'build/generated/dataset_info.asm' => dataset_info( @b ) };
}
v128( 'B-04 dataset at the limit', ds0( "\x55" x 7684 ) );
v128( 'B-04 dataset one byte over the limit', ds0( "\x55" x 7685 ), 'B-04', 'B-08' );
v128( 'B-04 dataset at datagen\'s old limit (D-01)', ds0( "\x55" x 8072 ), 'B-04', 'B-08' );

# B-12: dataset_info.asm against bank_1.bin and the dataset binaries
my $off1 = length( $blob[0] );
# (with cell maps, the size of a dataset has the grids that are after it, and
# after the table there are others)
my $size1 = length( $blob[1] );
my $grids = sub { s/dw\t$size1\t/dw\t@{[ $size1 + 5 ]}\t/ };
my $cell_tables = sub {
    $grids->();
    $_ .= "\npublic\t\t_cell_map_table\n_cell_map_table:\n\t\tdb\t3\n\t\tdw\t0xc000\n\n_cell_map_pieces:\n\t\tdb\t3\n\t\tdw\t0xc00d\n";
};
my $bank_grids = sub { $_ .= "\x01\x02\x03\x03\x00" };
v128( 'B-12 with cell maps', { 'build/generated/dataset_info.asm' => $cell_tables, 'build/generated/bank_1.bin' => $bank_grids } );
v128( 'B-12 with cell maps, corrupted blob', { 'build/generated/dataset_info.asm' => $cell_tables,
    'build/generated/bank_1.bin' => sub { $bank_grids->(); substr( $_, 5, 1 ) = chr( ord( substr( $_, 5, 1 ) ) ^ 0x01 ) } }, 'B-12' );
v128( 'B-12 bytes after a dataset without cell maps', { 'build/generated/dataset_info.asm' => $grids, 'build/generated/bank_1.bin' => $bank_grids }, 'B-12' );
v128( 'B-12 offset off by one', { 'build/generated/dataset_info.asm' => sub { s/dw\t$off1\t;; offset/dw\t@{[ $off1 + 1 ]}\t;; offset/ } }, 'B-12' );
v128( 'B-12 size one byte short', { 'build/generated/dataset_info.asm' => sub { s/dw\t@{[ length( $blob[1] ) ]}\t/dw\t@{[ length( $blob[1] ) - 1 ]}\t/ } }, 'B-12' );
v128( 'B-12 datasets swapped', { 'build/generated/dataset_info.asm' => sub { $_ = dataset_info( @blob[ 1, 0 ] ) } }, 'B-12' );
v128( 'B-12 bank differs from bank_bins.cfg', { 'build/generated/dataset_info.asm' => sub { s/(dataset 1\n\t\tdb\t)1/${1}4/ } }, 'B-12' );
v128( 'B-12 blob beyond the end of the bank', { 'build/generated/dataset_info.asm' => sub { s/dw\t$off1\t;; offset/dw\t2270\t;; offset/ } }, 'B-12' );
v128( 'B-12 corrupted blob', { 'build/generated/bank_1.bin' => sub { substr( $_, 5, 1 ) = chr( ord( substr( $_, 5, 1 ) ) ^ 0x01 ) } }, 'B-12' );
v128( 'B-12 entry missing', { 'build/generated/dataset_info.asm' => sub { $_ = dataset_info( $blob[0] ) } }, 'B-12' );
v128( 'B-12 malformed entry', { 'build/generated/dataset_info.asm' => sub { s/^.*offset into bank\n//m } }, 'B-12' );
v128( 'B-12 dataset_info.asm missing', { 'build/generated/dataset_info.asm' => undef }, 'B-12' );

# B-13: codeset 0 in bank 6 (bank_bins.cfg), codeset_valid_banks[] =
# CODESET_VALID_BANKS (engine/src/codeset.c) = { 6 } (game_data.h), my_fn
# (codeset_0.map) with .bank_num 6
v128( 'B-13 .bank_num differs', { 'build/generated/game_data.c' => sub { s/bank_num = 6/bank_num = 7/ } }, 'B-13' );
# only the engine's codeset_valid_banks[] (6) disagrees: bank_bins.cfg and .bank_num say 3
v128( 'B-13 codeset bank differs from codeset_valid_banks', { 'build/generated/bank_bins.cfg' => sub { s/^codeset 6 /codeset 3 /m },
        'build/generated/game_data.c' => sub { s/bank_num = 6/bank_num = 3/ } }, 'B-13' );
v128( 'B-13 index missing from game_data.h', { 'build/generated/game_data.h' => sub { s/^#define CODESET_FUNCTION_MY_FN\t\(0\)\n//m } }, 'B-13' );
v128( 'B-13 extra table entry', { 'build/generated/game_data.c' => sub { s/(\t\{ .bank_num = 6.*\n)/$1$1/ } }, 'B-13' );
v128( 'B-13 no codesets', { 'build/generated/bank_bins.cfg' => sub { s/^codeset.*\n//m },
        'build/generated/game_data.c' => "// No codesets defined\n", 'build/generated/game_data.h' => sub { s/^.*CODESET_(?:FUNCTION|VALID_BANKS).*\n//mg } } );
v128( 'B-13 CODESET_VALID_BANKS missing from game_data.h', { 'build/generated/game_data.h' => sub { s/^#define CODESET_VALID_BANKS.*\n//m } }, 'B-13' );
# a second codeset (D-29, fixed in #244: the banks of all three come from
# codeset_valid_banks in etc/rage1-config.yml): codeset 1 in bank 1 in
# bank_bins.cfg, CODESET_VALID_BANKS and .bank_num
my %cs1 = (
    'build/generated/bank_bins.cfg' => sub { $_ .= "codeset 1 build/generated/bank_1.bin 1\n" },
    'build/generated/codesets/codeset_1.map' => addr( '_all_codeset_assets', 0xC000, 'codeset_data_asm', 'code_compiler', 'codeset_data.asm:14' )
        . addr( '_my_fn2', 0xC009, 'user_functions_c', 'code_compiler', 'user_functions.c:747' ),
    'build/generated/game_data.h' => sub { s/\{ 6 \}/{ 6, 1 }/; $_ .= "#define CODESET_FUNCTION_MY_FN2\t(1)\n" },
    'build/generated/game_data.c' => sub { s/(\n\};)/\n\t{ .bank_num = 1, .local_function_num = 0 },$1/ } );
v128( 'B-13 second codeset (D-29 fixed, #244)', \%cs1 );
# the same with CODESET_VALID_BANKS of one bank, as with the per-tool lists before #244
v128( 'B-13 second codeset, no bank 1 in CODESET_VALID_BANKS', { %cs1,
        'build/generated/game_data.h' => sub { $_ .= "#define CODESET_FUNCTION_MY_FN2\t(1)\n" } }, 'B-13' );

# B-22
verdicts( 'B-22 not run without -u', tree( \%t128 ), [], want( \@c128 ) );
sub v22 {
    my ( $name, $edit, $verdict ) = @_;
    my %want = ( %{ want( \@c128 ) }, 'B-22' => $verdict );
    verdicts( $name, tree( \%t128, 'main.map' => $edit ), [ '-u' ], \%want );
}
# test code up to the engine symbol at 0xC010: ends above 0xC000
v22( 'B-22 test code crossing 0xC000',
    sub { s/\$B100/\$BF00/; s/\$B120/\$BF10/; s/\$B180/\$BFF0/; $_ .= addr( '_engine_fn2', 0xC010, 'engine2_c', 'code_compiler', 'engine/src/engine2.c:1' ) },
    'FAIL' );
# test code is the last in its section: ends at the section tail
v22( 'B-22 test code last, section tail above 0xC000', sub { s/\$B200/\$C001/ }, 'FAIL' );
v22( 'B-22 test code last, section tail at 0xC000', sub { s/\$B200/\$C000/ }, 'PASS' );
v22( 'B-22 test symbol above its section tail',
    sub { s/\$B180/\$C100/; $_ .= addr( '_engine_fn3', 0xB150, 'engine3_c', 'code_compiler', 'engine/src/engine3.c:1' ) }, 'FAIL' );
v22( 'B-22 code_compiler tail missing', sub { s/^__code_compiler_tail.*\n//m }, 'FAIL' );
v22( 'B-22 codeset_N code is not test code', sub { s{build/game_src/test\.c}{build/game_src/codeset_0/test.c}g; s{build/game_src/rt\.c}{build/game_src/codeset_0/rt.c} }, 'FAIL' );
verdicts( 'B-22 not run on 48K', tree( \%t48 ), [ '-u' ], want( \@c48 ) );

# B-02 (the logs show section-check ran: B-16b passes, if there is a log)
sub v02 {
    my ( $name, $log, $verdict, @args ) = @_;
    $log .= "Checking all compiler sections in MMAP.INC...\n" if defined $log;
    my $dir = tree( \%t48, 'build.log' => $log );
    verdicts( $name, $dir, [ '-l', "$dir/build.log", @args ],
        { %{ want( \@c48 ) }, 'B-02' => $verdict, 'B-16b' => defined $log ? 'PASS' : 'FAIL' } );
}
v02( 'B-02 allowlisted warnings', $t128{'build.log'}, 'PASS' );
v02( 'B-02 new warning', "game_src/x.c:3: warning 158: overflow in implicit constant conversion\n", 'FAIL' );
v02( 'B-02 warning 85 elsewhere', "engine/src/hero.c:10: warning 85: in function f unreferenced local variable : 'j'\n", 'FAIL' );
v02( 'B-02 assembler warning', "Warning at file 'x.asm' line 3: integer '300' out of range\n", 'FAIL' );
v02( 'B-02 missing log', undef, 'FAIL' );
v02( 'B-02 missing allowlist', '', 'FAIL', '-a', '/nonexistent/warnings.allow' );

# B-09: interrupts_128 from a config file (-c); the fixture's heap and main
# code match the real config's 0x8000 / 0x8181 / 0x8184
sub v09 {
    my ( $name, $cfg, $edits, @fail ) = @_;
    my $dir = tree( \%t128, %$edits );
    my ( $iv, $byte, $isr, $base ) = @$cfg;
    open( my $fh, '>', "$dir/cfg.yml" ) or die;
    print $fh "interrupts_128:\n", map { "  $_\n" } grep { defined }
        ( defined $iv ? "iv_table_addr: $iv" : undef ), "isr_vector_byte: $byte",
        "isr_vector_address: $isr", "base_code_address: $base";
    close $fh;
    verdicts( $name, $dir, [ '-c', "$dir/cfg.yml" ], want( \@c128, @fail ) );
}
my @cfg = qw( 0x8000 0x81 0x8181 0x8184 );
v09( 'B-09 consistent config', \@cfg, {} );
v09( 'B-09 decimal config values', [ 32768, 129, 33153, 33156 ], {} );
v09( 'B-09 stack room equal to CRT_STACK_SIZE', \@cfg, {} );
v09( 'B-09 CRT_STACK_SIZE above the stack room', \@cfg, { 'main.map' => sub { s/(CRT_STACK_SIZE\s+= )\$0080/${1}\$0081/ } }, 'B-09' );
v09( 'B-09 CRT_STACK_SIZE missing', \@cfg, { 'main.map' => sub { s/^CRT_STACK_SIZE.*\n//m } }, 'B-09' );
v09( 'B-09 REGISTER_SP is not the ISR', \@cfg, { 'main.map' => sub { s/(REGISTER_SP\s+= )\$8181/${1}\$8180/ } }, 'B-09' );
v09( 'B-09 IV table not 256-aligned', [ qw( 0x8001 0x81 0x8181 0x8184 ) ], {}, 'B-08', 'B-09' );
v09( 'B-09 ISR address not byte*0x101', [ qw( 0x8000 0x81 0x8182 0x8184 ) ], {}, 'B-09' );
v09( 'B-09 code not at ISR+3', [ qw( 0x8000 0x81 0x8181 0x8185 ) ], {}, 'B-06', 'B-09' );
v09( 'B-09 IV table too close to the ISR', [ qw( 0x8100 0x81 0x8181 0x8184 ) ], {}, 'B-08', 'B-09' );
v09( 'B-09 iv_table_addr missing', [ undef, qw( 0x81 0x8181 0x8184 ) ], {}, 'B-04', 'B-08', 'B-09' );

# B-10: the loader slot is main org - loader org (128K: 0x184 bytes, 48K: 0x100)
v128( 'B-10 128K loader filling its slot', { 'build/generated/asmloader/asmloader.bin' => 0x184 } );
v128( 'B-10 128K loader overflowing its slot', { 'build/generated/asmloader/asmloader.bin' => 0x185 }, 'B-10' );
verdicts( 'B-10 48K loader filling its slot', tree( \%t48, 'build/generated/asmloader/asmloader.bin' => 0x100 ), [], want( \@c48 ) );
verdicts( 'B-10 48K loader overflowing its slot', tree( \%t48, 'build/generated/asmloader/asmloader.bin' => 0x101 ), [], want( \@c48, 'B-10' ) );
v128( 'B-10 asmloader.bin missing', { 'build/generated/asmloader/asmloader.bin' => undef }, 'B-10', 'B-11' );
v128( 'B-10 loader org above main', { 'build/generated/asmloader/asmloader.asm' => sub { s/org 0x8000/org 0x9000/ } }, 'B-10', 'B-11' );

# B-11: the TAP against the loader; t128 loads banks 1, 4, 6 (2271, 13093,
# 76 bytes), main (100) at 0x8184; the loader is 100 bytes at 0x8000
my @tap128 = ( [ PROGRAM => 38 ], [ CODE => 0x8000, 100 ], 2271, 13093, 76, 100 );
sub v11 {
    my ( $name, $edits, $verdict ) = @_;
    verdicts( $name, tree( \%t128, %$edits ), [], want( \@c128, $verdict eq 'FAIL' ? 'B-11' : () ) );
}
v11( 'B-11 explicit TAP', { 'game-zx128.tap' => tap_bytes( @tap128 ) }, 'PASS' );
v11( 'B-11 with a loading screen', { 'game-zx128.tap' => tap_bytes( [ PROGRAM => 38 ], [ CODE => 0x4000, 6912 ], @tap128[ 1 .. $#tap128 ] ) }, 'PASS' );
v11( 'B-11 block size differs', { 'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 2 ], 13092, @tap128[ 4, 5 ] ) }, 'FAIL' );
v11( 'B-11 block missing', { 'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 4 ] ) }, 'FAIL' );
v11( 'B-11 extra block', { 'game-zx128.tap' => tap_bytes( @tap128, 10 ) }, 'FAIL' );
v11( 'B-11 blocks out of order', { 'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 2 ], 76, 13093, 100 ) }, 'FAIL' );
v11( 'B-11 block flag differs', { 'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 4 ], [ DATA => 254, 100 ] ) }, 'FAIL' );
v11( 'B-11 truncated TAP', { 'game-zx128.tap' => sub { $_ = substr( $_, 0, -1 ) } }, 'FAIL' );
v11( 'B-11 missing TAP', { 'game-zx128.tap' => undef }, 'FAIL' );
v11( 'B-11 header length differs from its data block', { 'game-zx128.tap' => tap_bytes( $tap128[0], [ HEADER => 3, 100, 0x8000 ], 99, @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 header after headerless blocks', { 'game-zx128.tap' => tap_bytes( @tap128, [ CODE => 0x9000, 5 ] ) }, 'FAIL' );
v11( 'B-11 first block not a PROGRAM', { 'game-zx128.tap' => tap_bytes( @tap128[ 1 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 loader CODE block elsewhere', { 'game-zx128.tap' => tap_bytes( $tap128[0], [ CODE => 0x8001, 100 ], @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 loader CODE block of another size', { 'game-zx128.tap' => tap_bytes( $tap128[0], [ CODE => 0x8000, 99 ], @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 bank loaded with the size of another file', {
        'build/generated/asmloader/asmloader.asm' => sub { s/ld de,76$/ld de,77/m },
        'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 3 ], 77, 100 ) }, 'FAIL' );
v11( 'B-11 bank_N.bin never loaded', { 'build/generated/asmloader/asmloader.asm' => sub { s/ld a,6\n    call bswitch\n.*?jp nc,to_basic\n//s },
        'game-zx128.tap' => tap_bytes( @tap128[ 0 .. 3 ], 100 ) }, 'FAIL' );
v11( 'B-11 main loaded with a bank paged in', { 'build/generated/asmloader/asmloader.asm' => sub { s/xor a\n    call bswitch\n// } }, 'FAIL' );
v11( 'B-11 SUB loaded', { 'build/generated/sub_buf.bin' => 300 }, 'PASS' );
v11( 'B-11 SUB not loaded', { 'build/generated/sub_buf.bin' => 300, 'build/generated/asmloader/asmloader.asm' => sub { s/    ld a,0xff\n    ld de,300\n.*?jp nc,to_basic\n//s },
        'game-zx128.tap' => tap_bytes( @tap128 ) }, 'FAIL' );
verdicts( 'B-11 48K SUB loaded', tree( \%t48, 'build/generated/sub_buf.bin' => 300 ), [], want( \@c48 ) );
verdicts( 'B-11 48K block size differs', tree( \%t48, 'game-zx48.tap' => tap_bytes( [ PROGRAM => 38 ], [ CODE => 0x5E00, 23 ], 99 ) ), [], want( \@c48, 'B-11' ) );

# B-11: a SUB with LOAD_ADDRESS 0xC000 (loaded with bank 0 paged in) is not a bank load
v11( 'B-11 SUB at 0xC000', { 'build/generated/sub_buf.bin' => 300, 'build/generated/asmloader/asmloader.asm' => sub { s/ld ix,0xd1ed/ld ix,0xc000/ } }, 'PASS' );
v11( 'B-11 SUB at 0xC000 with bank 6 paged in', { 'build/generated/sub_buf.bin' => 300,
        'build/generated/asmloader/asmloader.asm' => sub { s/    ld a,0xff\n    ld de,300\n    ld ix,0xd1ed/    ld a,6\n    call bswitch\n    ld a,0xff\n    ld de,300\n    ld ix,0xc000/ } }, 'FAIL' );

# B-16a (128K) and B-16b: lowmemcheck and section-check output in the build log
sub v16 {
    my ( $name, $edit, @fail ) = @_;
    my $dir = tree( \%t128, 'build.log' => $edit );
    verdicts( $name, $dir, [ '-l', "$dir/build.log" ], want( [ @c128, qw( B-02 B-16a B-16b ) ], @fail ) );
}
v16( 'B-16a lowmemsym.pl warning', sub { s/LOWMEM symbols\.\.\.OK\n/LOWMEM symbols...\n** Warning: symbol 'init_datasets' linked at address \$C012\n/ }, 'B-02', 'B-16a' );
v16( 'B-16a lowmemcheck did not run', sub { s/^Checking LOWMEM.*\n//m }, 'B-16a' );
v16( 'B-16b section-check finding', sub { s/(MMAP\.INC\.\.\.\n)/$1** Section 'code_arch' is not present in mmap.inc\n/ }, 'B-16b' );
v16( 'B-16b section-check did not run', sub { s/^Checking all compiler.*\n//m }, 'B-16b' );
v16( 'B-16 missing log', undef, 'B-02', 'B-16a', 'B-16b' );

# B-17: tools/check_banked_code_definitions.pl on the generated definitions
v128( 'B-17 wrong BANKED_FUNCTION_MAX_ID', { 'build/generated/banked_function_defs.h' => sub { s/MAX_ID 1/MAX_ID 2/ } }, 'B-17' );
v128( 'B-17 function missing from the table', { 'build/generated/banked/128/00banked_function_table.asm' => sub { s/^.*index 1\n//m } }, 'B-17' );
v128( 'B-17 table out of order', { 'build/generated/banked/128/00banked_function_table.asm' => sub { s/_init_beeper ;; index 0/_bullet_add ;; index 0/; s/_bullet_add ;; index 1/_init_beeper ;; index 1/ } }, 'B-17' );
v128( 'B-17 definitions missing', { 'build/generated/banked_function_defs.h' => undef }, 'B-17' );
verdicts( 'B-17 48K definitions missing', tree( \%t48, 'build/generated/banked_function_defs.h' => undef ), [], want( \@c48, 'B-17' ) );

# B-20: the output of `make mem` (-m); the fixtures' main code starts at 0xB000
my $mem = "\e[42m\e[37;1m    MEMORY AND BANK USAGE REPORT     \e[0m\n\nBANKS 5,2,0 [Screen + RAGE1 Heap + Lowmem]\n\n"
    . "  SECTION       START  END     SIZE\n  screen        \$4000  \$5aff   6912\n  databuf       \$5b00  \$77b7   7352\n"
    . "  code          \$b000  \$b1ff    511\n\n\e[42m\e[37;1m  TOTAL                       47316  \e[0m\n";
sub v20 {
    my ( $name, $base, $ids, $edit, $verdict ) = @_;
    my $dir = tree( $base, 'mem.log' => $edit, 'main.map' => sub { $_ .= const( '__code_compiler_head', 0xB000 ) } );
    verdicts( $name, $dir, [ '-m', "$dir/mem.log" ], { %{ want( $ids ) }, 'B-20' => $verdict } );
}
v20( 'B-20 128K report', \%t128, \@c128, $mem, 'PASS' );
v20( 'B-20 128K dataset buffer at 0x5830 (D-28)', \%t128, \@c128, $mem =~ s/\$5b00/\$5830/r, 'FAIL' );
v20( 'B-20 128K no dataset buffer row', \%t128, \@c128, $mem =~ s/^  databuf.*\n//mr, 'FAIL' );
v20( 'B-20 code row elsewhere', \%t128, \@c128, $mem =~ s/\$b000/\$0000/r, 'FAIL' );
v20( 'B-20 no report header', \%t128, \@c128, $mem =~ s/MEMORY AND BANK USAGE REPORT//r, 'FAIL' );
v20( 'B-20 missing output', \%t128, \@c128, undef, 'FAIL' );
v20( 'B-20 48K report (no dataset buffer)', \%t48, \@c48, $mem =~ s/^  databuf.*\n//mr, 'PASS' );
v20( 'B-20 48K code row missing', \%t48, \@c48, $mem =~ s/^  code.*\n//mr, 'FAIL' );
{
    my $dir = tree( \%t128, 'mem.log' => $mem );
    verdicts( 'B-20 __code_compiler_head missing', $dir, [ '-m', "$dir/mem.log" ], { %{ want( \@c128 ) }, 'B-20' => 'FAIL' } );
}

# cpc-flat (CPC 464, #348): B-02, B-20, B-23 and B-24 only; the tree follows the
# real memory_map.cpc-flat (map F3, #382: program from 0x0100, #367, #456,
# load limit 0xA6FC, the stack 192 bytes down from 0x0100, REGISTER_SP,
# below the program, #459) and JSP v0.4.0's 1_MONO tables, packed from
# 0xB0B3 (#369); the loaded image ends at __BSS_head (the bss is not
# loaded, #457)
my $mem_cpc = "\e[42m\e[37;1m    MEMORY USAGE REPORT (CPC 464)    \e[0m\n\n64K RAM, map F3\n"
    . "  SECTION       START  END     SIZE\n  stack         \$0040  \$00ff    192\n"
    . "  startup       \$0100  \$04a5    934\n  code          \$04a6  \$4926  17537\n"
    . "  free          \$56e3  \$b0b2  22992\n  jspdata       \$b0b3  \$bfff   3917\n";
my %tcpc = (
    'build/generated/features.h' => "#define BUILD_FEATURE_PLATFORM_CPC464\n#define BUILD_FEATURE_PLATFORM_CPC_FLAT\n"
        . "#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n",
    'main.map' => const( '__head', 0x0100 ) . const( '__CODE_head', 0x04A6 ) . const( '__BSS_head', 0x4D00 )
        . const( '__BSS_END_tail', 0x56E3 )
        . const( 'REGISTER_SP', 0x0100 )
        . join( '', map { const( $_->[0], $_->[1] ) } [ _jsp_ftt => 0xB883 ], [ _jsp_dtt => 0xB983 ], [ _jsp_btt => 0xB0B3 ], [ _jsp_rottbl => 0xBA00 ] ),
    'build.log' => "engine/src/audio_cpc_ay.c:35: warning 190: ISO C forbids an empty translation unit\n"
        . "engine/src/btile.c:181: warning 110: conditional flow changed by optimizer: so said EVELYN the modified DOG\n"
        . "Build completed SUCCESSFULLY (cpc-flat)\n",
    'mem.log' => $mem_cpc,
    'engine/src/f.c.lis' => $lis_ok,
);
sub vcpc {
    my ( $name, $edit, @fail ) = @_;
    my $dir = tree( \%tcpc, %$edit );
    verdicts( $name, $dir, [ '-l', "$dir/build.log", '-m', "$dir/mem.log" ], want( [ qw( B-02 B-20 B-23 B-24 ) ], @fail ) );
}
vcpc( 'cpc-flat consistent', {} );
vcpc( 'B-23 cpc-flat program not at crt_org_code', { 'main.map' => sub { s/^(__head\s+= )\$0100/$1\$1200/m } }, 'B-23' );
vcpc( 'B-23 cpc-flat program into JSP\'s tables', { 'main.map' => sub { s/\$56E3/\$B0B4/ } }, 'B-23' );
vcpc( 'B-23 cpc-flat loaded image past load_limit', { 'main.map' => sub { s/\$4D00/\$A700/; s/\$56E3/\$A800/ } }, 'B-23' );
# #457: the bss is not loaded, so it may go on past load_limit up to JSP's
# tables; the image (to __BSS_head) may not
vcpc( 'cpc-flat bss past load_limit', { 'main.map' => sub { s/\$4D00/\$A000/; s/\$56E3/\$AE00/ } } );
# the stack is below the program (#459, #461): a stack top above the code
# origin (JSP's tables' start, as before #459), or one that leaves less
# than its 192 bytes above 0x0040, fails
vcpc( 'B-23 cpc-flat stack top above the program', { 'main.map' => sub { s/^(REGISTER_SP\s+= )\$0100/$1\$B0B3/m } }, 'B-23' );
vcpc( 'B-23 cpc-flat stack top too low', { 'main.map' => sub { s/^(REGISTER_SP\s+= )\$0100/$1\$00FF/m } }, 'B-23' );
# mode 2 (#456, #430): JSP's tables from 0xA066; the program may grow up to
# them
my %mode2 = ( 'main.map' => sub { s/\$B0B3/\$A066/; s/\$B883/\$B006/; s/\$B983/\$B106/; s/\$BA00/\$B200/ },
              'mem.log' => sub { s/\$b0b2  22992/\$a065  18819/; s/\$b0b3  \$bfff   3917/\$a066  \$bfff   8090/ } );
vcpc( 'cpc-flat mode 2', { %mode2 } );
vcpc( 'B-23 cpc-flat mode 2 program into JSP\'s tables', { %mode2, 'main.map' => sub { $mode2{'main.map'}->(); s/\$56E3/\$A067/ } }, 'B-23' );
vcpc( 'B-20 cpc-flat mode 2 jspdata row at the stack top', { %mode2, 'mem.log' => sub { $mode2{'mem.log'}->(); s/\$a066  \$bfff/\$0100  \$bfff/ } }, 'B-20' );
# (B-20 reads the jspdata row against _jsp_btt, #456)
vcpc( 'B-23 cpc-flat no REGISTER_SP', { 'main.map' => sub { s/^REGISTER_SP.*\n//m } }, 'B-23' );
vcpc( 'B-23 cpc-flat no main.map', { 'main.map' => undef }, 'B-20', 'B-23' );
vcpc( 'B-23 cpc-flat JSP build without REGISTER_SP nor JSP tables', { 'main.map' => sub { s/^(REGISTER_SP|_jsp_).*\n//mg } }, 'B-20', 'B-23' );
vcpc( 'B-23 cpc-flat JSP build without a JSP table', { 'main.map' => sub { s/^_jsp_dtt.*\n//m } }, 'B-23' );
# a build without JSP (no JSP in features.h, no REGISTER_SP, no JSP tables,
# no jspdata row in the report; it passed from #374 to #405) fails: every
# CPC build has JSP (#405)
vcpc( 'B-20 B-23 cpc-flat without JSP', { 'build/generated/features.h' => sub { s/SPRITE_ENGINE_JSP/SPRITE_ENGINE_SP1/ },
                                          'main.map' => sub { s/^(REGISTER_SP|_jsp_).*\n//mg },
                                          'mem.log' => sub { s/^  (noload|stack|jspdata) .*\n//mg; s/^(  free .*\n)/$1  firmware      \$a6fc  \$bfff   6404\n/m } },
      'B-20', 'B-23' );
vcpc( 'B-20 cpc-flat jspdata row elsewhere', { 'mem.log' => sub { s/\$b0b3/\$a000/ } }, 'B-20' );
vcpc( 'B-20 cpc-flat ZX report', { 'mem.log' => $mem }, 'B-20' );
vcpc( 'B-02 cpc-flat new warning', { 'build.log' => sub { $_ .= "engine/src/gfx_jsp.c:3: warning 158: overflow in implicit constant conversion\n" } }, 'B-02' );

# cpc-banked (CPC 6128, map S, #426): B-02, B-20, B-23 and B-24 only; the tree
# follows the real memory_map.cpc-banked and banking.cpc-banked (program
# from 0x8000, window 0x4000-0x7FFF, dataset buffer at 0x0100, the stack
# top below it at 0x0100, #415) and the cpc-banked-test build: JSP v0.4.2's
# 1_MONO tables from 0x30B3
my $mem_cpc6128 = "\e[42m\e[37;1m    MEMORY AND BANK USAGE REPORT (CPC 6128)    \e[0m\n\nPROGRAM (always mapped), map S\n"
    . "  SECTION       START  END     SIZE\n  startup       \$8000  \$8100    257\n  code          \$8101  \$ba77  14711\n"
    . "  free          \$cac7  \$ffff  13625\n\nLOW MEMORY, \$0040-\$3fff\n  SECTION       START  END     SIZE\n"
    . "  stack         \$0040  \$00ff    192\n  databuf       \$0100  \$0181    130\n  free          \$0182  \$30b2  12081\n"
    . "  jspdata       \$30b3  \$3fff   3917\n";
my %tcpc6128 = (
    'build/generated/features.h' => "#define BUILD_FEATURE_PLATFORM_CPC6128\n#define BUILD_FEATURE_PLATFORM_CPC_BANKED\n"
        . "#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n",
    'main.map' => const( '__head', 0x8000 ) . const( '__CODE_head', 0x8101 ) . const( '__BSS_END_tail', 0xCAC7 )
        . const( 'REGISTER_SP', 0x0100 ) . addr( '_main', 0x9000, 'main', 'code_compiler', 'engine/src/main.c:40' )
        . join( '', map { const( $_->[0], $_->[1] ) } [ _jsp_ftt => 0x3883 ], [ _jsp_dtt => 0x3983 ], [ _jsp_btt => 0x30B3 ], [ _jsp_rottbl => 0x3A00 ] ),
    'build.log' => "engine/src/cpc/asmdata_cpc.c:79: warning 190: ISO C forbids an empty translation unit\n"
        . "Build completed SUCCESSFULLY (cpc-banked)\n",
    'mem.log' => $mem_cpc6128,
    'external/jsp/lib/cpc/f.c.lis' => $lis_ok,
);
sub vcpc6128 {
    my ( $name, $edit, @fail ) = @_;
    my $dir = tree( \%tcpc6128, %$edit );
    verdicts( $name, $dir, [ '-l', "$dir/build.log", '-m', "$dir/mem.log" ], want( [ qw( B-02 B-20 B-23 B-24 ) ], @fail ) );
}
vcpc6128( 'cpc-banked consistent', {} );
vcpc6128( 'B-23 cpc-banked program not at crt_org_code', { 'main.map' => sub { s/^(__head\s+= )\$8000/$1\$8100/m } }, 'B-23' );
vcpc6128( 'B-23 cpc-banked symbol in the bank window', { 'main.map' => sub { s/\$9000/\$5000/ } }, 'B-23' );
vcpc6128( 'B-23 cpc-banked JSP table in the window', { 'main.map' => sub { s/\$3A00/\$4A00/ } }, 'B-23' );
vcpc6128( 'B-23 cpc-banked stack top above the dataset buffer', { 'main.map' => sub { s/^(REGISTER_SP\s+= )\$0100/$1\$30B3/m } }, 'B-23' );
vcpc6128( 'B-23 cpc-banked no main.map', { 'main.map' => undef }, 'B-20', 'B-23' );
vcpc6128( 'B-20 cpc-banked code row elsewhere', { 'mem.log' => sub { s/\$8101/\$8000/ } }, 'B-20' );
vcpc6128( 'B-20 cpc-banked databuf row elsewhere', { 'mem.log' => sub { s/\$0100/\$0200/ } }, 'B-20' );
vcpc6128( 'B-20 cpc-banked no databuf row', { 'mem.log' => sub { s/^  databuf .*\n//m } }, 'B-20' );
vcpc6128( 'B-20 cpc-banked jspdata row elsewhere', { 'mem.log' => sub { s/\$30b3/\$3000/ } }, 'B-20' );
vcpc6128( 'B-20 cpc-banked CPC 464 report', { 'mem.log' => $mem_cpc }, 'B-20' );
vcpc6128( 'B-02 cpc-banked new warning', { 'build.log' => sub { $_ .= "engine/src/gfx_jsp.c:3: warning 158: overflow in implicit constant conversion\n" } }, 'B-02' );

# unusable tree: the checks every target runs still report
verdicts( 'no features.h', tree( \%t128, 'build/generated/features.h' => undef ), [], want( [ 'B-24' ], qw( B-06 B-07 B-10 B-11 B-17 ) ) );
{
    my $dir = tree( \%t128, 'build/generated/features.h' => undef, 'mem.log' => $mem );
    verdicts( 'no features.h, with -m', $dir, [ '-m', "$dir/mem.log" ], want( [ 'B-24' ], qw( B-06 B-07 B-10 B-11 B-17 B-20 ) ) );
}

# B-24 (#483): no C function uses IX or IY before it sets it
sub v24 {
    my ( $name, $base, $ids, $edits, $verdict, @args ) = @_;
    verdicts( $name, tree( $base, %$edits ), \@args, { %{ want( $ids ) }, 'B-24' => $verdict } );
}
v24( 'B-24 the miscompile of #483', \%t48, \@c48, { 'engine/src/f.c.lis' => $lis_bad }, 'FAIL' );
v24( 'B-24 one bad function among good ones', \%t128, \@c128,
    { 'engine/banked_code/common/hero.c.lis' => $lis_ok . lis( 'g', "push\tix", "ld\ta,(ix+4)", "pop\tix", "ret" ) . $lis_ok }, 'FAIL' );
v24( 'B-24 IX set by ___sdcc_enter_ix', \%t48, \@c48,
    { 'engine/src/f.c.lis' => lis( 'f', "call\t___sdcc_enter_ix", "ld\tde,-2", "ld\thl,_x", "call\t____sdcc_2_copy_src_mhl_dst_deix", "ld\tsp, ix", "pop\tix", "ret" ) }, 'PASS' );
v24( 'B-24 IX set by pop ix', \%t48, \@c48,
    { 'engine/src/f.c.lis' => lis( 'f', "push\tix", "push\thl", "pop\tix", "ld\ta,(ix+1)", "pop\tix", "ret" ) }, 'PASS' );
v24( 'B-24 IX used by a helper, frame set later', \%t48, \@c48,
    { 'engine/src/f.c.lis' => lis( 'f', "push\tix", "call\t____sdcc_4_push_hlix", "ld\tix,\t+0", "add\tix, sp", "pop\tix", "ret" ) }, 'FAIL' );
v24( 'B-24 IY used before ld iy', \%tcpc, [ qw( B-23 ) ],
    { 'engine/src/f.c.lis' => lis( 'f', "ld\ta,(iy+2)", "ld\tiy,_x", "ret" ) }, 'FAIL' );
v24( 'B-24 cpc-banked miscompile', \%tcpc6128, [ qw( B-23 ) ], { 'external/jsp/lib/cpc/f.c.lis' => $lis_bad }, 'FAIL' );
v24( 'B-24 no listings', \%t48, \@c48, { 'engine/src/f.c.lis' => undef }, 'FAIL' );
v24( 'B-24 all-test-builds trees are not scanned', \%t48, \@c48, { 'build/_tests/x/engine/src/f.c.lis' => $lis_bad }, 'PASS' );
{
    my $lis = tree( { 'engine/src/f.c.lis' => $lis_bad } );
    v24( 'B-24 listings from -i', \%t48, \@c48, { 'engine/src/f.c.lis' => undef }, 'FAIL', '-i', $lis );
    my ( undef, $cases ) = check( tree( \%t48, 'engine/src/f.c.lis' => $lis_bad ) );
    like( $cases->{'B-24'}, qr{^FAIL 1 function\(s\): \S+/engine/src/f\.c\.lis: f: ix used before it is set: call\t____sdcc_2_copy_src_mhl_dst_bcix$},
        'B-24 names the file, the function and the instruction' );
}

done_testing();

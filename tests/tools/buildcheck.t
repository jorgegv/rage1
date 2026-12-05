#!/usr/bin/env perl
# T-lib-05: tests/lib/buildcheck.pl on hand-made build trees: every check
# passes on a consistent tree and fails on a doctored one.  The trees use the
# real etc/rage1-config.yml and engine sources (interrupts.c, dataset.h).

use strict;
use warnings;
use FindBin;
use File::Temp qw( tempdir );
use File::Path qw( make_path );
use File::Basename qw( dirname );
use Test::More;

my $buildcheck = "$FindBin::Bin/../lib/buildcheck.pl";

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

# The asm loader and game.tap are generated from the tree's other files
# (target, __CODE_head, asmloader.bin, bank_N.bin and sub_N.bin sizes), so
# they stay consistent when a test changes those; main is 100 bytes.
sub loads {
    my $f = shift;
    my $t128 = ( $f->{'build/generated/features.h'} // '' ) =~ /ZX_TARGET_128/;
    my ( $main ) = $f->{'main.map'} =~ /^__CODE_head\s+= \$([0-9A-F]{4})/m;
    my @banks = sort { $a->[0] <=> $b->[0] } map { m{/bank_(\d+)\.bin$} ? [ $1, $f->{ $_ } ] : () } keys %$f;
    my @subs = map { [ $_, $f->{ $_ } ] } sort grep { m{/sub_\w+\.bin$} } keys %$f;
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

# generated banked function definitions (tools/check_banked_code_definitions.pl)
my %banked = (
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
    'build/generated/game_data.h' => "#define BUILD_MAX_HEAP_SPRITE_USAGE\t\t1788\n",
    'build/generated/asmloader/asmloader.asm' => \&gen_asm,
    'build/generated/asmloader/asmloader.bin' => 100,
    'game.tap' => \&gen_tap,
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
    'build/generated/bank_1.bin' => 2271,
    'build/generated/bank_4.bin' => 13093,
    'build/generated/bank_6.bin' => 76,
    'build/generated/codesets/codeset_0.bin' => 76,
    'build/generated/codesets/codeset_0.map' => addr( '_all_codeset_assets', 0xC000, 'codeset_data_asm', 'code_compiler', 'codeset_data.asm:14' ),
    'build/generated/datasets/dataset_0.bin.save' => 1568,
    'build/generated/datasets/dataset_0.map' => addr( '_all_assets_dataset_0', 0x5B00, 'dataset_data_asm', 'data_compiler', 'dataset_data.asm:17' )
        . const( '__rodata_compiler_tail', 0x6120 ) . const( '__bss_compiler_tail', 0x6120 ),
    'build/generated/datasets/dataset_1.bin.save' => 679,
    'build/generated/datasets/dataset_1.map' => addr( '_all_assets_dataset_1', 0x5B00, 'dataset_data_asm', 'data_compiler', 'dataset_data.asm:17' ),
    'engine/src/memory.c.lis' => "   915                          _init_memory:\n"
        . "   917  0000  210479            \tld\thl,0x7904\n"
        . "   920  0006  21fc06            \tld\thl,0x06fc\n"
        . "   921  0009  e5                \tpush\thl\n"
        . "   922  000a  210479            \tld\thl,0x7904\n"
        . "   924  000e  cd0000            \tcall\t_heap_init_callee\n",
    'build.log' => "engine/src/btile.c:176: warning 110: conditional flow changed by optimizer: so said EVELYN the modified DOG\n"
        . "engine/src/map.c:71: warning 85: in function map_draw_screen unreferenced local variable : 'i'\n"
        . "Build completed SUCCESSFULLY\n",
);

my %t48 = (
    %banked,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_48\n#define BUILD_FEATURE_SPRITE_ENGINE_SP1\n",
    'build/generated/asmloader/asmloader.asm' => \&gen_asm,
    'build/generated/asmloader/asmloader.bin' => 23,
    'game.tap' => \&gen_tap,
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
        . map_line( 'REGISTER_SP', 0xE1E1, 'const', 'local', 'zx_crt_asm_m4', '', 'zx_crt.asm.m4:25' )
        . map_line( 'SP1V_UPDATELISTH', 0xD1ED, 'const', 'public', 'zx_crt_asm_m4', '', 'config_zx_public.inc:1269' )
        . map_line( '_jsp_bat', 0xE840, 'const', 'public', 'jsp_data_c', 'bss_compiler', 'jsp_data.c:231' )
        . map_line( '_jsp_rottbl', 0xF200, 'const', 'public', 'jsp_data_c', 'bss_compiler', 'jsp_data.c:227' ),
);

my %t128jsp = (
    %t128,
    'build/generated/features.h' => "#define BUILD_FEATURE_ZX_TARGET_128\n#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n",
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
my @c128 = qw( B-05 B-06 B-07 B-08 B-09 B-10 B-11 B-17 );
my @c48  = qw( B-06 B-07 B-10 B-11 B-17 );
sub want {
    my ( $ids, @fail ) = @_;
    my %w = map { $_ => 'PASS' } @$ids;
    $w{ $_ } = 'FAIL' for @fail;
    return \%w;
}

my %pass128 = map { $_ => 'PASS' } @c128, qw( B-22 B-02 );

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
v128( 'B-05 no bank_N.bin', { map { $_ => undef } grep { m{/bank_\d+\.bin$} } keys %t128 }, 'B-05', 'B-11' );

# B-06
v128( 'B-06 banked functions not at 0xC000', { 'engine/banked_code/banked_code.map' => sub { s/\$C000/\$C001/ } }, 'B-06' );
v128( 'B-06 codeset assets not at 0xC000', { 'build/generated/codesets/codeset_0.map' => sub { s/\$C000/\$C100/ } }, 'B-06' );
v128( 'B-06 codeset assets symbol missing', { 'build/generated/codesets/codeset_0.map' => '' }, 'B-06' );
v128( 'B-06 dataset not at 0x5B00', { 'build/generated/datasets/dataset_1.map' => sub { s/\$5B00/\$5B01/ } }, 'B-06' );
v128( 'B-06 dataset map missing', { 'build/generated/datasets/dataset_1.map' => undef }, 'B-06', 'B-08' );
v128( 'B-06 main code not at base_code_address', { 'main.map' => sub { s/(__CODE_head\s+= )\$8184/${1}\$8185/ } }, 'B-06' );
v128( 'B-06 loader jumps elsewhere', { 'build/generated/asmloader/asmloader.asm' => sub { s/jp 0x8184/jp 0x5f00/ } }, 'B-06' );
v128( 'B-06 no datasets', { 'build/generated/bank_bins.cfg' => sub { s/^dataset.*\n//m } }, 'B-06' );
v128( 'B-06 listed dataset without files', { 'build/generated/bank_bins.cfg' => sub { s/ 0 1$/ 0 1 2/m } }, 'B-06', 'B-08' );
v128( 'B-06 listed codeset without map', { 'build/generated/bank_bins.cfg' => sub { s/(codeset .*) 0$/$1 0 1/m } }, 'B-06' );
v128( 'B-06 bank_bins.cfg missing', { 'build/generated/bank_bins.cfg' => undef }, 'B-06', 'B-08' );

# B-07
v128( 'B-07 128K SP1 end at the SP1 data start', { 'main.map' => sub { s/\$CAC2/\$D1ED/ } } );
v128( 'B-07 128K SP1 end above the SP1 data start', { 'main.map' => sub { s/\$CAC2/\$D1EE/ } }, 'B-07' );
verdicts( 'B-07 128K JSP end above the JSP data start', tree( \%t128jsp, 'main.map' => sub { s/\$D1C2/\$E841/ } ), [],
    want( \@c128, 'B-07' ) );
verdicts( 'B-07 48K SP1 end above the IV table', tree( \%t48, 'main.map' => sub { s/\$9FDF/\$D001/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K JSP end above the IV table, below the JSP data', tree( \%t48jsp, 'main.map' => sub { s/\$A668/\$E001/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K unknown ISR address', tree( \%t48, 'main.map' => sub { s/\$D1D1/\$D2D2/ } ), [],
    want( \@c48, 'B-07' ) );
verdicts( 'B-07 48K JSP without JSP data symbols', tree( \%t48jsp, 'main.map' => sub { s/^_jsp_.*\n//mg } ), [],
    want( \@c48, 'B-07' ) );

v128( 'B-07 no sprite engine in features.h', { 'build/generated/features.h' => sub { s/^.*SPRITE_ENGINE.*\n//m } }, 'B-07' );
v128( 'B-07 two sprite engines in features.h', { 'build/generated/features.h' => sub { $_ .= "#define BUILD_FEATURE_SPRITE_ENGINE_JSP\n" } }, 'B-07' );

# B-08: heap 0x7904-0x7FFF; a dataset may end at 0x7904 at most
my $max_ds = 0x7904 - 0x5B00;
v128( 'B-08 largest dataset touching the heap', { 'build/generated/datasets/dataset_0.bin.save' => $max_ds } );
v128( 'B-08 dataset overlapping the heap', { 'build/generated/datasets/dataset_0.bin.save' => $max_ds + 1 }, 'B-08' );
v128( 'B-08 dataset BSS overlapping the heap', { 'build/generated/datasets/dataset_0.map' => sub { s/(__bss_compiler_tail\s+= )\$6120/${1}\$7905/ } }, 'B-08' );
v128( 'B-08 dataset BSS touching the heap', { 'build/generated/datasets/dataset_0.map' => sub { s/(__bss_compiler_tail\s+= )\$6120/${1}\$7904/ } } );
v128( 'B-08 heap size differs from BUILD_MAX_HEAP_SPRITE_USAGE', { 'build/generated/game_data.h' => sub { s/1788/1700/ } }, 'B-08' );
v128( 'B-08 heap not ending at the IV table', { 'engine/src/memory.c.lis' => sub { s/0x7904/0x7900/g } }, 'B-08' );
v128( 'B-08 heap_init call not found', { 'engine/src/memory.c.lis' => sub { s/_heap_init_callee/_other/ } }, 'B-08' );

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

# B-02
sub v02 {
    my ( $name, $log, $verdict, @args ) = @_;
    my $dir = tree( \%t48, 'build.log' => $log );
    verdicts( $name, $dir, [ '-l', "$dir/build.log", @args ], { %{ want( \@c48 ) }, 'B-02' => $verdict } );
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
v09( 'B-09 iv_table_addr missing', [ undef, qw( 0x81 0x8181 0x8184 ) ], {}, 'B-08', 'B-09' );

# B-10: the loader slot is main org - loader org (128K: 0x184 bytes, 48K: 0x100)
v128( 'B-10 128K loader filling its slot', { 'build/generated/asmloader/asmloader.bin' => 0x184 } );
v128( 'B-10 128K loader overflowing its slot', { 'build/generated/asmloader/asmloader.bin' => 0x185 }, 'B-10' );
verdicts( 'B-10 48K loader filling its slot', tree( \%t48, 'build/generated/asmloader/asmloader.bin' => 0x100 ), [], want( \@c48 ) );
verdicts( 'B-10 48K loader overflowing its slot', tree( \%t48, 'build/generated/asmloader/asmloader.bin' => 0x101 ), [], want( \@c48, 'B-10' ) );
v128( 'B-10 asmloader.bin missing', { 'build/generated/asmloader/asmloader.bin' => undef }, 'B-10', 'B-11' );
v128( 'B-10 loader org above main', { 'build/generated/asmloader/asmloader.asm' => sub { s/org 0x8000/org 0x9000/ } }, 'B-10', 'B-11' );

# B-11: game.tap against the loader; t128 loads banks 1, 4, 6 (2271, 13093,
# 76 bytes), main (100) at 0x8184; the loader is 100 bytes at 0x8000
my @tap128 = ( [ PROGRAM => 38 ], [ CODE => 0x8000, 100 ], 2271, 13093, 76, 100 );
sub v11 {
    my ( $name, $edits, $verdict ) = @_;
    verdicts( $name, tree( \%t128, %$edits ), [], want( \@c128, $verdict eq 'FAIL' ? 'B-11' : () ) );
}
v11( 'B-11 explicit TAP', { 'game.tap' => tap_bytes( @tap128 ) }, 'PASS' );
v11( 'B-11 with a loading screen', { 'game.tap' => tap_bytes( [ PROGRAM => 38 ], [ CODE => 0x4000, 6912 ], @tap128[ 1 .. $#tap128 ] ) }, 'PASS' );
v11( 'B-11 block size differs', { 'game.tap' => tap_bytes( @tap128[ 0 .. 2 ], 13092, @tap128[ 4, 5 ] ) }, 'FAIL' );
v11( 'B-11 block missing', { 'game.tap' => tap_bytes( @tap128[ 0 .. 4 ] ) }, 'FAIL' );
v11( 'B-11 extra block', { 'game.tap' => tap_bytes( @tap128, 10 ) }, 'FAIL' );
v11( 'B-11 blocks out of order', { 'game.tap' => tap_bytes( @tap128[ 0 .. 2 ], 76, 13093, 100 ) }, 'FAIL' );
v11( 'B-11 block flag differs', { 'game.tap' => tap_bytes( @tap128[ 0 .. 4 ], [ DATA => 254, 100 ] ) }, 'FAIL' );
v11( 'B-11 truncated TAP', { 'game.tap' => sub { $_ = substr( $_, 0, -1 ) } }, 'FAIL' );
v11( 'B-11 missing TAP', { 'game.tap' => undef }, 'FAIL' );
v11( 'B-11 header length differs from its data block', { 'game.tap' => tap_bytes( $tap128[0], [ HEADER => 3, 100, 0x8000 ], 99, @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 header after headerless blocks', { 'game.tap' => tap_bytes( @tap128, [ CODE => 0x9000, 5 ] ) }, 'FAIL' );
v11( 'B-11 first block not a PROGRAM', { 'game.tap' => tap_bytes( @tap128[ 1 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 loader CODE block elsewhere', { 'game.tap' => tap_bytes( $tap128[0], [ CODE => 0x8001, 100 ], @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 loader CODE block of another size', { 'game.tap' => tap_bytes( $tap128[0], [ CODE => 0x8000, 99 ], @tap128[ 2 .. 5 ] ) }, 'FAIL' );
v11( 'B-11 bank loaded with the size of another file', {
        'build/generated/asmloader/asmloader.asm' => sub { s/ld de,76$/ld de,77/m },
        'game.tap' => tap_bytes( @tap128[ 0 .. 3 ], 77, 100 ) }, 'FAIL' );
v11( 'B-11 bank_N.bin never loaded', { 'build/generated/asmloader/asmloader.asm' => sub { s/ld a,6\n    call bswitch\n.*?jp nc,to_basic\n//s },
        'game.tap' => tap_bytes( @tap128[ 0 .. 3 ], 100 ) }, 'FAIL' );
v11( 'B-11 main loaded with a bank paged in', { 'build/generated/asmloader/asmloader.asm' => sub { s/xor a\n    call bswitch\n// } }, 'FAIL' );
v11( 'B-11 SUB loaded', { 'build/generated/sub_buf.bin' => 300 }, 'PASS' );
v11( 'B-11 SUB not loaded', { 'build/generated/sub_buf.bin' => 300, 'build/generated/asmloader/asmloader.asm' => sub { s/    ld a,0xff\n    ld de,300\n.*?jp nc,to_basic\n//s },
        'game.tap' => tap_bytes( @tap128 ) }, 'FAIL' );
verdicts( 'B-11 48K SUB loaded', tree( \%t48, 'build/generated/sub_buf.bin' => 300 ), [], want( \@c48 ) );
verdicts( 'B-11 48K block size differs', tree( \%t48, 'game.tap' => tap_bytes( [ PROGRAM => 38 ], [ CODE => 0x5E00, 23 ], 99 ) ), [], want( \@c48, 'B-11' ) );

# B-17: tools/check_banked_code_definitions.pl on the generated definitions
v128( 'B-17 wrong BANKED_FUNCTION_MAX_ID', { 'build/generated/banked_function_defs.h' => sub { s/MAX_ID 1/MAX_ID 2/ } }, 'B-17' );
v128( 'B-17 function missing from the table', { 'build/generated/banked/128/00banked_function_table.asm' => sub { s/^.*index 1\n//m } }, 'B-17' );
v128( 'B-17 table out of order', { 'build/generated/banked/128/00banked_function_table.asm' => sub { s/_init_beeper ;; index 0/_bullet_add ;; index 0/; s/_bullet_add ;; index 1/_init_beeper ;; index 1/ } }, 'B-17' );
v128( 'B-17 definitions missing', { 'build/generated/banked_function_defs.h' => undef }, 'B-17' );
verdicts( 'B-17 48K definitions missing', tree( \%t48, 'build/generated/banked_function_defs.h' => undef ), [], want( \@c48, 'B-17' ) );

# unusable tree: the checks every target runs still report
verdicts( 'no features.h', tree( \%t128, 'build/generated/features.h' => undef ), [], want( [], qw( B-06 B-07 B-10 B-11 B-17 ) ) );

done_testing();

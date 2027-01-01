#!/usr/bin/perl

use strict;
use warnings;
use utf8;

use FindBin;
use lib "$FindBin::Bin/../lib/";

require RAGE::BTileUtils;

use Getopt::Long;
use File::Basename;


my $btile_format = <<"END_FORMAT";
// tiledef line: '%s'
BEGIN_BTILE
        NAME    %s
        ROWS    %d
        COLS    %d

        %s        FILE=%s XPOS=%d YPOS=%d WIDTH=%d HEIGHT=%d
END_BTILE

END_FORMAT

# --cpc-colors: the PNG files are CPC art, in any color of the CPC
my $cpc_colors;
( GetOptions( "cpc-colors" => \$cpc_colors ) and scalar( @ARGV ) ) or
    die "usage: btilegen.pl [--cpc-colors] <png_file> [...]\n";

foreach my $png_file ( @ARGV ) {
    my $tiledefs = btile_read_png_tiledefs( $png_file );
    foreach my $td ( @$tiledefs ) {
        printf $btile_format, ( map { $td->{ $_ } } qw( tiledef_line name cell_height cell_width ) ),
            ( $cpc_colors ? 'CPC_PNG_DATA' : 'PNG_DATA' ),
            ( map { $td->{ $_ } } qw( png_file pixel_pos_x pixel_pos_y pixel_width pixel_height ) );
    }
}

#!/usr/bin/perl
# objsec.pl <tree> (#334, used by compare.sh): for every .o under <tree>, print "<obj> <section> <size> <md5 of bytes>"
use strict; use Digest::MD5 qw(md5_hex);
my $t = shift;
for my $o (sort split /\n/, `cd $t && find . -name '*.o'`) {
  my ($sec, %sz, %by);
  for (`z88dk-z80nm -a $t/$o`) {
    if (/^\s+Section (\S*): (\d+) bytes/) { $sec = $1 || '""'; $sz{$sec} = $2; $by{$sec} = ''; next }
    if (/^\s+C \$[0-9A-F]+: (.*)$/ && defined $sec) { $by{$sec} .= $1; next }
    if (/^\s+(Symbols|Externs|Expressions):/) { undef $sec }
  }
  printf "%s %s %d %s\n", $o, $_, $sz{$_}, substr(md5_hex($by{$_}),0,8) for grep { $sz{$_} } sort keys %sz;
}

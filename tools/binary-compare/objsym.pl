#!/usr/bin/perl
# objsym.pl <tree> (#334, used by compare.sh): "<obj> <section> <offset> <scope> <name>" for every symbol defined in every .o
use strict;
my $t = shift;
for my $o (sort split /\n/, `cd $t && find . -name '*.o'`) {
  for (`z88dk-z80nm -a $t/$o`) {
    if (/^\s+([LG]) A \$([0-9A-F]+): (\S+) \(section (\S*)\)/) { print "$o $4 $2 $1 $3\n" }
  }
}

use strict;
use warnings;

use Test::More tests => 3;

use TAP::Harness;
use TAP::Formatter::Console;
use TAP::Parser::Aggregator;

local $ENV{HARNESS_SUMMARY_COLOR_FAIL};
local $ENV{HARNESS_SUMMARY_COLOR_SUCCESS};
delete $ENV{HARNESS_SUMMARY_COLOR_FAIL};
delete $ENV{HARNESS_SUMMARY_COLOR_SUCCESS};

# Several sets of tests run with one formatter and one aggregator, as
# shown under "aggregate_tests" in TAP::Harness. The summary covers the
# tests of every set, not only those of the last one.

my $out = '';
open my $fh, '>', \$out or die "Can't open scalar: $!";

my $formatter
  = TAP::Formatter::Console->new( { stdout => $fh, jobs => 1 } );
my $long  = 'a_failing_test_with_a_rather_long_name';
my $short = 'short_fail';

my @warnings;
local $SIG{__WARN__} = sub { push @warnings, @_ };

my $aggregator = TAP::Parser::Aggregator->new;
$aggregator->start;
for my $test ( $long, $short ) {
    my $harness = TAP::Harness->new( { formatter => $formatter } );
    $harness->aggregate_tests( $aggregator,
        [ 't/sample-tests/simple_fail', $test ] );
}
$aggregator->stop;
$formatter->summary($aggregator);
close $fh;

is_deeply \@warnings, [], 'no warnings from the summary';
like $out, qr/^\Q$long\E \(Wstat: /m, 'longest test in the summary';
my $spaces = ' ' x ( length($long) - length($short) );
like $out, qr/^\Q$short$spaces\E\(Wstat: /m,
  'summary lines up with the longest test of all sets';

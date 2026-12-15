#!/usr/bin/perl -w

# Tests for the console output of tests that are run in parallel

use strict;
use warnings;
use lib 't/lib';

use Test::More tests => 11;

use IO::c55Capture;
use TAP::Formatter::Console;
use TAP::Parser;

my %tap = (
    'first.t'  => "1..2\nok 1 - one\n# note\nok 2 - two\n",
    'second.t' => "1..2\nok 1 - three\nnot ok 2 - four\n# diag\n",
);

my @first_verbose = (
    'first.t ...',
    '1..2',
    'ok 1 - one',
    '# note',
    'ok 2 - two',
    'ok',
);

my @second_verbose = (
    'second.t ..',
    '1..2',
    'ok 1 - three',
    'not ok 2 - four',
    '# diag',
    'Failed 1/2 subtests',
);

my ( $formatter, $capture, %parser, %session, $output );

# Start the named tests, both of them by default
sub start {
    my ( $args, @names ) = @_;
    @names = sort keys %tap unless @names;

    $capture   = IO::c55Capture->new_handle;
    $formatter = TAP::Formatter::Console->new(
        { jobs => 2, stdout => $capture, %$args } );
    $formatter->prepare( keys %tap );
    $output = '';

    for my $name (@names) {
        $parser{$name} = TAP::Parser->new( { tap => $tap{$name} } );
        $session{$name} = $formatter->open_test( $name, $parser{$name} );
    }
}

# Pass the next results of a test, all that are left by default, to its
# session.
sub results {
    my ( $name, $count ) = @_;
    while ( !defined $count || $count-- ) {
        my $result = $parser{$name}->next or last;
        $session{$name}->result($result);
    }
}

sub finish {
    my $name = shift;
    results($name);
    $session{$name}->close_test;
}

sub output {
    $output .= join '', tied($$capture)->dump;
    return $output;
}

# The formatter draws over the current line again and again, so look at
# what a terminal would be showing.
sub screen {
    my @lines = ('');
    my $column = 0;
    for my $chunk ( split /([\r\n])/, output() ) {
        if ( $chunk eq "\r" ) {
            $column = 0;
        }
        elsif ( $chunk eq "\n" ) {
            push @lines, '';
            $column = 0;
        }
        else {
            my $padding = $column - length $lines[-1];
            $lines[-1] .= ' ' x $padding if $padding > 0;
            substr( $lines[-1], $column, length $chunk ) = $chunk;
            $column += length $chunk;
        }
    }
    s/\s+$// for @lines;
    pop @lines while @lines && $lines[-1] eq '';

    return \@lines;
}

# Results from tests that run at the same time arrive interleaved
sub interleave {
    results( 'first.t',  2 );
    results( 'second.t', 2 );
    results( 'first.t',  1 );
    results( 'second.t', 1 );
}

{
    start( { verbosity => 1 } );
    interleave();
    finish('first.t');
    is_deeply screen(), [ @first_verbose, 'second.t ..' ],
      'verbose: a finished test is shown in full';

    results( 'second.t', 1 );
    is_deeply screen(), [ @first_verbose, @second_verbose[ 0 .. 4 ] ],
      '... the last running test is shown as its results arrive';

    finish('second.t');
    is_deeply screen(), [ @first_verbose, @second_verbose ],
      '... and the tests are not mixed up';
}

{
    start( { verbosity => 1 } );
    interleave();
    finish('second.t');
    finish('first.t');
    is_deeply screen(), [ @second_verbose, @first_verbose ],
      'verbose: tests are shown in the order they finish';
}

{
    start( { verbosity => 1 }, 'second.t' );
    results( 'second.t', 2 );
    is_deeply screen(), [ @second_verbose[ 0 .. 2 ] ],
      'verbose: a test running on its own is shown as its results arrive';

    finish('second.t');
    is_deeply screen(), [@second_verbose], '... and is shown in full';
}

{
    start( { failures => 1, comments => 1 } );
    interleave();
    finish('first.t');
    finish('second.t');
    is_deeply screen(),
      [ 'first.t ...',
        '# note',
        'ok',
        'second.t ..',
        'not ok 2 - four',
        '# diag',
        'Failed 1/2 subtests',
      ],
      'failures and comments are shown with their test';
}

{
    start( {} );
    interleave();
    finish('first.t');
    finish('second.t');
    is_deeply screen(),
      [ 'first.t ... ok', 'second.t .. Failed 1/2 subtests' ],
      'each result is shown with the name of its test';
}

{

    # On a terminal the progress of a test is shown as a count
    no warnings 'redefine';
    local *TAP::Formatter::Session::_should_show_count = sub {1};

    start( {} );
    interleave();
    finish('first.t');
    finish('second.t');
    is_deeply screen(),
      [ 'first.t ... ok', 'second.t .. Failed 1/2 subtests' ],
      'with a count: each result is shown with the name of its test';

    start( { failures => 1 } );
    interleave();
    finish('first.t');
    finish('second.t');
    is_deeply screen(),
      [ 'first.t ... ok',
        'second.t .. 2/2',
        'not ok 2 - four',
        'second.t .. Failed 1/2 subtests',
      ],
      '... and failures are shown with their test';
}

{
    start( { verbosity => -2 } );
    interleave();
    finish('first.t');
    finish('second.t');
    is output(), '', 'nothing is shown when really quiet';
}

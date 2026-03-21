#!/usr/bin/perl
use 5.020;
use experimental 'signatures';
use Getopt::Long;

our $VERSION = '0.01';

GetOptions(
    'o|open=s'     => \my $open_cmd,

    'h|help' => \my $help,
    'version' => \my $version,
) or pod2usage(2);

$open_cmd //= 'xdg-open'; # well, on XDG-like system at least...

sub command_line_proc( $pid ) {
    open my $cmd, '<:raw', "/proc/$pid/cmdline"
        or return; # we ignore errors here
    return split /\0/, <$cmd>;
}

sub command_line( $pid ) {
    return command_line_proc( $pid )
}

sub processes_by_user_proc( $user ) {
    open my $dh, '/proc'
        or die "Can't read '/proc': $!";
    grep { $user == ((stat( $_ ))[4]) }
        readdir $dh;
}

sub processes_by_user( $user ) {
    return processes_by_user_proc( $user );
}

sub launched_with_file( $pid, $filename ) {
    my @cmdline = command_line( $pid );
    if( grep { index $filename, $_ >= 0 } @cmdline) {
        return $_
    };
    return
}

for my $filename (@ARGV) {
    for my $pid (processes_by_user( $< )) {
        if( launched_with_file( $pid, $filename ) {
            next;
        }
    }
    system $open_cmd, $filename == 0
        or warn "Can't launch '$open_cmd' '$filename': $!";
}

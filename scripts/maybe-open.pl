#!/usr/bin/perl
use 5.020;
use experimental 'signatures';
use Getopt::Long;

our $VERSION = '0.01';

GetOptions(
    'o|open=s'     => \my $open_cmd,

    'v|verbose'    => \my $verbose,

    'h|help' => \my $help,
    'version' => \my $version,
) or pod2usage(2);

$open_cmd //= 'xdg-open'; # well, on XDG-like system at least...

sub verbose( $msg ) {
    say $msg if $verbose;
}

sub command_line_proc( $pid ) {
    open my $cmd, '<:raw', "/proc/$pid/cmdline"
        or return; # we ignore errors here
    local $/;
    return split /\0/, <$cmd>;
}

sub command_line( $pid ) {
    return command_line_proc( $pid )
}

sub processes_by_user_proc( $user ) {
    opendir my $dh, '/proc'
        or die "Can't read '/proc': $!";
    return
        grep {
               $user == ((stat( "/proc/$_" ))[4]) }
        grep { !/^(self|thread-self|\.\.?|$$)\z/ }
        readdir $dh
        ;
}

sub processes_by_user( $user ) {
    return processes_by_user_proc( $user );
}

sub launched_with_file( $pid, $filename ) {
    my @cmdline = command_line( $pid );
    if( grep { index( $_, $filename ) >= 0 } @cmdline) {
        return $filename
    };
    return
}

my @pids = processes_by_user( $< );

FILE: for my $filename (@ARGV) {
    for my $pid (@pids) {
        if( defined launched_with_file( $pid, $filename )) {
            verbose( "File '$filename' already launched in $pid" );
            next FILE;
        }
    }
    verbose( "$open_cmd $filename" );
    system( $open_cmd, $filename ) == 0
        and warn "Can't launch '$open_cmd' '$filename': $?";
}

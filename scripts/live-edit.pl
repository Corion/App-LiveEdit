#!/usr/bin/perl
use 5.020;
use experimental 'signatures';
use Getopt::Long;
use Pod::Usage;
use App::LiveEdit;
use File::ChangeNotify;
use Cwd;
use File::Basename 'dirname';
use Config '%Config';

our $VERSION = '0.01';

GetOptions(
    'm|make=s'        => \my $maketool,
    'n|dry-run'       => \my $dry_run,
    'f|makefile=s'    => \my $makefile,

    'c|chdir=s'       => \my $chdir,
    'd|chdir-to-file' => \my $chdir_to_file,

    'h|help' => \my $help,
    'v|verbose'       => \my $verbose,
    'version' => \my $version,
) or pod2usage(2);

$maketool //= $Config{make} // 'make';

(my $config_base) = grep { defined $_ && -d $_ }
                          $ENV{XDG_CONFIG_HOME},
                          "$ENV{HOME}/.config",
                          "$ENV{HOME}"
                          ;

if( ! $makefile ) {
    if ( -f "./Makefile"  ) {
        $makefile = "./Makefile";
    } else {
        $makefile = "$config_base/live-edit/Makefile";
    }
}

my @directories = @ARGV;
if( ! @directories ) {
    @directories = '.';
};

=head1 NAME

live-edit.pl - watch a directory and regenerate files on change

=head1 SYNOPSIS

    live-edit dir1 dir2

=head1 OPTIONS

=over 4

=item B<--make>,B<-m>

Program to launch. Default is C<make>.

=item B<--help>,B<-h>

Output this help

=cut

sub verbose($msg) {
    if( $verbose ) {
        say $msg
    }
}

my $watcher = File::ChangeNotify->instantiate_watcher(
    directories => \@directories,
);

sub make_extract( $template, $filename ) {
    (my $template_re = quotemeta $template) =~ s/\\%/(.*)/;
    $filename =~ /$template_re/
        and return $1
}

sub reverse_dependencies( $makefile, $filename ) {
    my @rev_dependencies;
    my %seen;
    open my $fh, '<', $makefile
        or die "Couldn't read '$makefile': $!";

    # We only support the two simplest rules of Makefiles,
    # and support no macros/variables
    while( <$fh>) {
        next if /^[\t#]/; # comment or command
        if( /^(\.\w+)\s*(\.\S+):/ ) { # simple file extension swap, maybe should also add more dependencies
            my( $dep, $src ) = ($1, $2);
            if( $filename =~ s/\Q$src\E\z/$dep/ ) {
                next if $seen{ $filename };
                push @rev_dependencies, $filename;
            }
        } elsif( /^(%\.\w+)\s*:\s*(\S+)/ ) { # ugh, this only captures a single file dep
            my( $dep, $src ) = ($1, $2);
            my $base = make_extract( $src, $filename );
            if( $base ) {
                $dep =~ s/%/$base/;
                next if $seen{ $dep };
                push @rev_dependencies, $dep;
            }
        }
    }
    @rev_dependencies
}

sub run_in( $dir, @cmd ) {
    my $old_dir = getcwd;
    chdir( $dir )
        or die "Couldn't chdir to '$dir': $@";
    verbose( "@cmd" );
    system( @cmd ); # ignore return
    chdir( $old_dir )
        or die "Couldn't restore old directory to '$dir': $@";
}

while( my @events = $watcher->wait_for_events ) {
    my %seen;
    my @queue;
    for my $f (@events) {
        for my $dep (reverse_dependencies( $makefile, $f->path )) {
            if( ! $seen{ $dep }++) {
                push @queue, $dep
            }
        }
    }

    if( @queue ) {
        verbose( "Outdated files:\n\t" . join '\n\t', @queue );
        my @cmd = $maketool, '-f', $makefile;
        if( $chdir ) {
            run_in( $chdir, @cmd, @queue );

        } else {
            my %dirs;
            for my $f (@queue) {
                my $dir = dirname($f);
                $dirs{ $dir } //= [];
                push $dirs{ $dir }->@*, $f;
            };

            for my $d (sort keys %dirs) {
                run_in( $d, @cmd, $dirs{ $d }->@* );
            }
        }
    }
}

__END__
# Maybe this should become a temp Makefile we write out to a tempdir
# when we don't find/have a default Makefile?!

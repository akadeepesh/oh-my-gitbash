#!/usr/bin/perl
# scripts/make-previews.pl: draw themes/<name>/preview.svg from each theme's colours.
# These are renders of a sample prompt (not screenshots), so the README shows every
# theme without anyone needing the fonts installed. Re-run after changing a theme:
#   perl scripts/make-previews.pl
use strict;
use warnings;
use utf8;    # the script contains ❯

my $CW = 9.6;    # monospace advance at 16px
my $FS = 16;

sub esc { my $s = shift; $s =~ s/&/&amp;/g; $s =~ s/</&lt;/g; $s =~ s/>/&gt;/g; $s }

sub text { my ($x, $y, $s, $fill, $bold) = @_;
    sprintf '<text x="%.1f" y="%d" fill="%s"%s>%s</text>', $x, $y, $fill, ($bold ? ' font-weight="bold"' : ''), esc($s) }

sub svg { my ($w, $h, $bg, @body) = @_;
    return qq{<svg xmlns="http://www.w3.org/2000/svg" width="$w" height="$h" viewBox="0 0 $w $h">\n}
         . qq{<rect width="100%" height="100%" rx="10" fill="$bg"/>\n}
         . qq{<g font-family="'JetBrains Mono','Cascadia Mono',Consolas,monospace" font-size="$FS">\n}
         . join("\n", @body) . "\n</g>\n</svg>\n" }

my %themes;

# soft-pills: rounded pills on #45475a, prompt char on its own line
$themes{'soft-pills'} = sub {
    my @pills = (['~/code/webapp', '#fab387'], [' main !2 ?1', '#a6e3a1'], ['node v22.11', '#89dceb'], ['3s', '#f9e2af'], ['x 1', '#f38ba8']);
    my ($x, @b) = (16);
    for my $p (@pills) {
        my $w = length($p->[0]) * $CW + 20;
        push @b, sprintf '<rect x="%.1f" y="14" width="%.1f" height="26" rx="13" fill="#45475a"/>', $x, $w;
        push @b, text($x + 10, 32, $p->[0], $p->[1]);
        $x += $w + 8;
    }
    push @b, text(16, 66, '❯', '#f38ba8', 1), text(16 + 2 * $CW, 66, 'npm test', '#cdd6f4');
    return svg(int($x + 8), 82, '#1e1e2e', @b);
};

# pastel: joined segments with arrow separators, Tokyo Night
$themes{'pastel'} = sub {
    my @seg = (['~/code/webapp', '#7aa2f7', '#1a1b26'], [' main !2', '#bb9af7', '#1a1b26'], ['node v22.11', '#9ece6a', '#1a1b26'], ['3s', '#e0af68', '#1a1b26']);
    my ($x, @b) = (16);
    push @b, sprintf '<rect x="%.1f" y="14" width="14" height="26" rx="7" fill="%s"/>', $x, $seg[0][1];
    $x += 7;
    for my $i (0 .. $#seg) {
        my ($t, $bg, $fg) = @{ $seg[$i] };
        my $w = length($t) * $CW + 20;
        push @b, sprintf '<rect x="%.1f" y="14" width="%.1f" height="26" fill="%s"/>', $x, $w, $bg;
        push @b, text($x + 10, 32, $t, $fg);
        $x += $w;
        my $next = $i < $#seg ? $seg[$i + 1][1] : '#1a1b26';
        push @b, sprintf '<rect x="%.1f" y="14" width="13" height="26" fill="%s"/>', $x, $next;
        push @b, sprintf '<polygon points="%.1f,14 %.1f,27 %.1f,40" fill="%s"/>', $x, $x + 13, $x, $bg;
        $x += 13;
    }
    push @b, text(16, 66, '❯', '#7aa2f7', 1), text(16 + 2 * $CW, 66, 'npm test', '#c0caf5');
    return svg(int($x + 16), 82, '#1a1b26', @b);
};

# minimal: one line, plain text
$themes{'minimal'} = sub {
    my @parts = (['~/code/webapp ', '#61afef', 1], ['main', '#c678dd'], [' !2?1 ', '#e5c07b'], ['3s ', '#e5c07b'], ['> ', '#98c379', 1], ['npm test', '#dcdfe4']);
    my ($x, @b) = (16);
    for my $p (@parts) { push @b, text($x, 32, $p->[0], $p->[1], $p->[2]); $x += length($p->[0]) * $CW }
    return svg(int($x + 16), 48, '#282c34', @b);
};

for my $name (sort keys %themes) {
    my $f = "themes/$name/preview.svg";
    open my $h, '>:utf8', $f or die "$f: $!";
    print $h $themes{$name}->();
    close $h;
    print "wrote $f\n";
}

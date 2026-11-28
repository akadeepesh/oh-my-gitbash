#!/usr/bin/perl
# lib/wt.pl: edit Windows Terminal's settings.json (JSON with comments) without
# reformatting it. Perl and JSON::PP ship with Git for Windows.
#
#   wt.pl strip    FILE                 print FILE with our regions removed
#   wt.pl apply    FILE SCHEME PROFILE  print FILE with our scheme and profile inserted
#                                       (SCHEME/PROFILE: files holding one JSON object)
#   wt.pl validate FILE                 exit 0 if FILE is valid JSONC for Windows Terminal
#
# Our additions are regions wrapped in block comments, inserted right after the opening
# bracket of the "schemes" and "profiles"/"list" arrays:
#   [<NL><indent>/* >>> oh-my-gitbash >>> */ {...}, /* <<< oh-my-gitbash <<< */...
# Removing a region restores the exact original bytes, whatever the file's formatting.
# Everything else in the file (comments, order, spacing) is left as it was.
use strict;
use warnings;
use JSON::PP;

my $BEGIN = '/* >>> oh-my-gitbash >>> */';
my $END   = '/* <<< oh-my-gitbash <<< */';

sub slurp { my $f = shift; open my $h, '<:raw', $f or die "can't read $f: $!\n"; local $/; my $s = <$h>; $s // '' }

sub strip_regions {
    my $s = shift;
    $s =~ s/\r?\n[ \t]*\Q$BEGIN\E.*?\Q$END\E//gs;
    return $s;
}

# scan TEXT: walk JSONC tokens, return (clean JSON text, {path => offset of '[' or '{'})
# Paths: "" for the top-level object, "schemes", "profiles", "profiles/list".
sub scan {
    my $s = shift;
    my ($i, $n) = (0, length $s);
    my (@stack, @paths, %pos, $clean);
    my $pending_key;    # last string seen in an object, if followed by ':'
    $clean = '';
    while ($i < $n) {
        my $c = substr $s, $i, 1;
        if ($c eq '"') {                                   # string
            my $j = $i + 1;
            while ($j < $n) {
                my $d = substr $s, $j, 1;
                if ($d eq '\\') { $j += 2; next }
                last if $d eq '"';
                $j++;
            }
            my $str = substr $s, $i, $j - $i + 1;
            $clean .= $str;
            # is it a key? (inside an object, next significant char is ':')
            my $k = $j + 1;
            $k++ while $k < $n && substr($s, $k, 1) =~ /\s/;
            if (@stack && $stack[-1] eq '{' && $k < $n && substr($s, $k, 1) eq ':') {
                $pending_key = eval { decode_json("[$str]")->[0] } // '';
            }
            $i = $j + 1; next;
        }
        if ($c eq '/' && substr($s, $i, 2) eq '//') {      # line comment
            my $j = index $s, "\n", $i; $j = $n if $j < 0;
            $i = $j; next;
        }
        if ($c eq '/' && substr($s, $i, 2) eq '/*') {      # block comment
            my $j = index $s, '*/', $i + 2; die "unterminated comment\n" if $j < 0;
            $clean .= ' ';
            $i = $j + 2; next;
        }
        if ($c eq '{' || $c eq '[') {
            my $parent = @paths ? $paths[-1] : undef;
            my $path = !defined $parent ? '' :
                       defined $pending_key ? ($parent eq '' ? $pending_key : "$parent/$pending_key") : "$parent/[]";
            $pos{$path} //= $i;
            push @stack, $c; push @paths, $path;
            undef $pending_key;
        } elsif ($c eq '}' || $c eq ']') {
            pop @stack; pop @paths;
            $clean =~ s/,\s*$//;                          # trailing comma: allowed in JSONC
        } elsif ($c eq ',') {
            undef $pending_key;
        }
        $clean .= $c;
        $i++;
    }
    return ($clean, \%pos);
}

sub indent_at {    # indentation of the line containing offset, plus 4 spaces
    my ($s, $off) = @_;
    my $ls = rindex($s, "\n", $off) + 1;
    my ($ind) = substr($s, $ls) =~ /^([ \t]*)/;
    my $nl = $s =~ /\r\n/ ? "\r\n" : "\n";
    return ($ind . '    ', $nl);
}

sub array_is_empty {    # is the array starting at offset (the '[') empty?
    my ($s, $off) = @_;
    my $rest = substr $s, $off + 1;
    $rest =~ s{\A(?:\s+|//[^\n]*\n|/\*.*?\*/)*}{}s;
    return substr($rest, 0, 1) eq ']';
}

sub region {    # region text for OBJ (a JSON object), placed in an array
    my ($obj, $ind, $nl, $comma) = @_;
    my $json = JSON::PP->new->pretty->canonical->indent_length(4)->encode($obj);
    $json =~ s/\n\z//;
    $json =~ s/\n/$nl$ind/g;
    return "$nl$ind$BEGIN $json" . ($comma ? ',' : '') . " $END";
}

sub insert_into_array {
    my ($s, $path, $obj, $key_if_missing) = @_;
    my (undef, $pos) = scan($s);
    if (defined $pos->{$path}) {
        my $off = $pos->{$path};
        my ($ind, $nl) = indent_at($s, $off);
        my $r = region($obj, $ind, $nl, !array_is_empty($s, $off));
        substr($s, $off + 1, 0) = $r;
        return $s;
    }
    # no such array: add the key itself as a region at the top of its parent object
    my ($parent, $key) = $key_if_missing =~ m{^(?:(.*)/)?([^/]+)$};
    $parent //= '';
    defined $pos->{$parent} or die "settings.json has no '$parent' object\n";
    my $off = $pos->{$parent};
    my ($ind, $nl) = indent_at($s, $off);
    my $json = JSON::PP->new->pretty->canonical->indent_length(4)->encode({ $key => [ $obj ] });
    $json =~ s/\A\{\s*//; $json =~ s/\s*\}\s*\z//;          # just  "key": [ ... ]
    $json =~ s/\n/$nl$ind/g;
    my $comma = substr($s, $off + 1) =~ /\A(?:\s+|\/\/[^\n]*\n|\/\*.*?\*\/)*\}/s ? '' : ',';
    substr($s, $off + 1, 0) = "$nl$ind$BEGIN $json$comma $END";
    return $s;
}

my $cmd = shift // '';
binmode STDOUT, ':raw';
if ($cmd eq 'strip') {
    print strip_regions(slurp(shift));
} elsif ($cmd eq 'apply') {
    my ($file, $scheme_f, $profile_f) = @_;
    my $s = strip_regions(slurp($file));
    my $scheme  = decode_json(slurp($scheme_f));
    my $profile = decode_json(slurp($profile_f));
    my (undef, $pos) = scan($s);
    my $plist = defined $pos->{'profiles/list'} ? 'profiles/list' : 'profiles';   # old format: profiles is an array
    $s = insert_into_array($s, 'schemes', $scheme, 'schemes');
    $s = insert_into_array($s, $plist, $profile, 'profiles/list');
    print $s;
} elsif ($cmd eq 'validate') {
    my $s = slurp(shift);
    $s =~ s/\A\x{EF}\x{BB}\x{BF}//;
    my ($clean) = eval { scan($s) };
    defined $clean or do { print STDERR "invalid: $@"; exit 1 };
    my $d = eval { JSON::PP->new->relaxed->decode($clean) };
    if (!$d || ref $d ne 'HASH') { print STDERR "invalid JSON: ", ($@ || "not an object"), "\n"; exit 1 }
    exit 0;
} else {
    print STDERR "usage: wt.pl strip|apply|validate FILE ...\n"; exit 2;
}

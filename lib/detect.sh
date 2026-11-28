# lib/detect.sh: find out what's on this machine. Read-only.
#
# Sets:
#   OMG_GIT_ROOT       Git for Windows install root, mixed form (C:/Program Files/Git)
#   OMG_GIT_ROOT_WIN   same, Windows form
#   OMG_GIT_VERSION    e.g. 2.56.1.windows.1
#   OMG_GIT_PORTABLE   1 if this is Portable Git
#   OMG_GIT_WRITABLE   1 if we could write into the Git folder (we don't need to)
#   OMG_MSYS_RUNTIME   uname -r of the MSYS runtime
#   OMG_WT_SETTINGS    newline-separated settings.json paths of installed Windows Terminals
#   OMG_HAVE_ZSH       path of a zsh we can use ('' if none)
#   OMG_HAVE_OMZ, OMG_HAVE_P10K   1 if found in $HOME
#   OMG_STARSHIP, OMG_ZOXIDE, OMG_FZF   paths or ''
#   OMG_NERD_FONT      face name of an installed Nerd Font ('' if none)
# Every value can be overridden by setting it before sourcing (used by the tests).

omg_detect() {
  # Git: the MSYS root of the shell we're running in is the Git install.
  # From inside MSYS the Git root *is* "/", so use the mixed form (D:/Program Files/Git):
  # MSYS programs accept it, and it still names the real folder.
  : "${OMG_GIT_ROOT:=$(cygpath -m / 2>/dev/null)}"
  OMG_GIT_ROOT=${OMG_GIT_ROOT%/}
  : "${OMG_GIT_ROOT_WIN:=$(cygpath -w "$OMG_GIT_ROOT/")}"
  OMG_GIT_ROOT_WIN=${OMG_GIT_ROOT_WIN%\\}
  : "${OMG_GIT_VERSION:=$(git --version 2>/dev/null | sed 's/^git version //')}"
  if [ -z "${OMG_GIT_PORTABLE:-}" ]; then
    OMG_GIT_PORTABLE=0
    [ -f "$OMG_GIT_ROOT/README.portable" ] && OMG_GIT_PORTABLE=1
  fi
  if [ -z "${OMG_GIT_WRITABLE:-}" ]; then
    OMG_GIT_WRITABLE=0
    [ -w "$OMG_GIT_ROOT/usr/bin" ] && OMG_GIT_WRITABLE=1
  fi
  : "${OMG_MSYS_RUNTIME:=$(uname -r)}"

  # Windows Terminal: stable, preview and unpackaged (scoop/zip) installs.
  if [ -z "${OMG_WT_SETTINGS+set}" ]; then
    local la p
    la=$(posix "${LOCALAPPDATA:-$HOME/AppData/Local}")
    OMG_WT_SETTINGS=''
    for p in "$la/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json" \
             "$la/Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json" \
             "$la/Microsoft/Windows Terminal/settings.json"; do
      [ -f "$p" ] && OMG_WT_SETTINGS+="$p"$'\n'
    done
    OMG_WT_SETTINGS=${OMG_WT_SETTINGS%$'\n'}
  fi

  # zsh: ours first, then one already in Git (from a manual install)
  if [ -z "${OMG_HAVE_ZSH+set}" ]; then
    OMG_HAVE_ZSH=''
    if [ -x "$OMG_HOME/zsh/usr/bin/zsh.exe" ]; then OMG_HAVE_ZSH="$OMG_HOME/zsh/usr/bin/zsh.exe"
    elif [ -x "$OMG_GIT_ROOT/usr/bin/zsh.exe" ]; then OMG_HAVE_ZSH="$OMG_GIT_ROOT/usr/bin/zsh.exe"; fi
  fi
  : "${OMG_HAVE_OMZ:=$([ -d "$HOME/.oh-my-zsh" ] && echo 1 || echo 0)}"
  : "${OMG_HAVE_P10K:=$([ -f "$HOME/.p10k.zsh" ] && echo 1 || echo 0)}"

  : "${OMG_STARSHIP=$(omg_find_exe starship)}"
  : "${OMG_ZOXIDE=$(omg_find_exe zoxide)}"
  : "${OMG_FZF=$(omg_find_exe fzf)}"
  : "${OMG_NERD_FONT=$(omg_find_nerd_font)}"
}

# omg_find_exe NAME: PATH, then our own bin, then winget's usual places.
omg_find_exe() {
  local n=$1 p la
  p=$(command -v "$n" 2>/dev/null) && { printf '%s' "$p"; return; }
  [ -x "$OMG_HOME/bin/$n.exe" ] && { printf '%s' "$OMG_HOME/bin/$n.exe"; return; }
  la=$(posix "${LOCALAPPDATA:-$HOME/AppData/Local}")
  for p in "$la/Microsoft/WinGet/Links/$n.exe" "$(posix "${ProgramFiles:-C:/Program Files}")/$n/bin/$n.exe"; do
    [ -x "$p" ] && { printf '%s' "$p"; return; }
  done
  return 0
}

# omg_font_family TTF: the font's Windows family name (name table, nameID 1). That's the
# name GDI programs like mintty match; Windows Terminal accepts it too. For Nerd Fonts v3
# it is often the short form ("JetBrainsMono NF"), not the typographic "... Nerd Font".
omg_font_family() {
  perl -e '
    open my $h, "<:raw", $ARGV[0] or exit 1; local $/; my $d = <$h>;
    my ($off) = map { my ($t, undef, $o) = unpack "a4NN", substr($d, 12 + 16 * $_, 12); $t eq "name" ? $o : () } 0 .. unpack("n", substr($d, 4, 2)) - 1;
    defined $off or exit 1;
    my (undef, $n, $so) = unpack "nnn", substr($d, $off, 6);
    for (0 .. $n - 1) {
      my ($p, $e, $l, $id, $len, $o) = unpack "n6", substr($d, $off + 6 + 12 * $_, 12);
      next unless $p == 3 && $l == 0x409 && $id == 1;
      my $s = pack "U*", unpack "n*", substr($d, $off + $so + $o, $len);   # UTF-16BE
      binmode STDOUT, ":utf8"; print $s; exit 0;
    }
    exit 1' "$1"
}

# omg_find_nerd_font: print the face name of an installed Nerd Font, preferring
# JetBrains Mono. Looks at font files (per-user and system); no registry access.
omg_find_nerd_font() {
  local dirs=() d f
  dirs+=("$(posix "${LOCALAPPDATA:-$HOME/AppData/Local}")/Microsoft/Windows/Fonts")
  dirs+=("$(posix "${WINDIR:-C:/Windows}")/Fonts")
  for d in "${dirs[@]}"; do
    [ -d "$d" ] || continue
    for f in "$d"/JetBrainsMonoNerdFont-Regular.ttf "$d"/JetBrainsMonoNF-Regular.ttf \
             "$d"/CaskaydiaCoveNerdFont-Regular.ttf "$d"/CaskaydiaCoveNF-Regular.ttf \
             "$d"/FiraCodeNerdFont-Regular.ttf "$d"/MesloLGSNerdFont-Regular.ttf "$d"/MesloLGS*NF*Regular.ttf; do
      [ -f "$f" ] || continue
      omg_font_family "$f" || continue
      return 0
    done
  done
}

omg_detect_report() {
  say "  Git for Windows  $OMG_GIT_VERSION at $OMG_GIT_ROOT_WIN$([ "$OMG_GIT_PORTABLE" = 1 ] && echo ' (portable)')"
  say "  MSYS runtime     $OMG_MSYS_RUNTIME"
  say "  Git folder       $([ "$OMG_GIT_WRITABLE" = 1 ] && echo 'writable' || echo 'read-only (fine: we install zsh in your home)')"
  if [ -n "$OMG_WT_SETTINGS" ]; then
    while IFS= read -r p; do say "  Terminal         $(omg_wt_label "$p")"; done <<<"$OMG_WT_SETTINGS"
  else
    say "  Windows Terminal not found"
  fi
  say "  zsh              ${OMG_HAVE_ZSH:-not installed}"
  say "  Oh My Zsh / p10k $([ "$OMG_HAVE_OMZ" = 1 ] && echo found || echo no) / $([ "$OMG_HAVE_P10K" = 1 ] && echo found || echo no)"
  say "  starship         ${OMG_STARSHIP:-not found}"
  say "  zoxide / fzf     ${OMG_ZOXIDE:-no} / ${OMG_FZF:-no}"
  say "  Nerd Font        ${OMG_NERD_FONT:-none found}"
}

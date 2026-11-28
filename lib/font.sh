# lib/font.sh: install JetBrainsMono Nerd Font for the current user (no admin).
#
# Per-user fonts live in %LOCALAPPDATA%\Microsoft\Windows\Fonts and are registered under
# HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts. That's the same thing
# Windows does when you right-click a font > "Install". We always ask first, because
# it writes to the registry.

OMG_FONT_VERSION=v3.5.1
OMG_FONT_URL=https://github.com/ryanoasis/nerd-fonts/releases/download/$OMG_FONT_VERSION/JetBrainsMono.tar.xz
OMG_FONT_SHA256=04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf
OMG_FONT_FACE="JetBrainsMono NF"   # its Windows family name (nameID 1), what mintty matches
OMG_FONT_FILES=(JetBrainsMonoNerdFont-Regular JetBrainsMonoNerdFont-Bold JetBrainsMonoNerdFont-Italic JetBrainsMonoNerdFont-BoldItalic)

omg_font_install() {
  if [ -n "$OMG_NERD_FONT" ]; then ok "Nerd Font found: $OMG_NERD_FONT"; return 0; fi
  warn "No Nerd Font found: themes with icons and rounded pills need one"
  if ! ask "Install JetBrainsMono Nerd Font $OMG_FONT_VERSION for your user (~7 MB download; copies 4 .ttf files to your user font folder and registers them in HKCU)?"; then
    warn "skipped: the 'minimal' theme works without it (omg theme set minimal)"
    return 0
  fi
  local arc="$OMG_HOME/cache/JetBrainsMono-$OMG_FONT_VERSION.tar.xz"
  omg_download "$OMG_FONT_URL" "$arc" "$OMG_FONT_SHA256" || die "font download failed"
  if dry; then say "    would install ${OMG_FONT_FILES[*]} and register them in HKCU"; return 0; fi
  local tmp="$OMG_HOME/cache/font.new" fdir f name
  rm -rf "$tmp" && mkdir -p "$tmp"
  tar -xJf "$arc" -C "$tmp" $(printf '%s.ttf ' "${OMG_FONT_FILES[@]}") || die "couldn't unpack the font"
  fdir="$(posix "${LOCALAPPDATA:-$HOME/AppData/Local}")/Microsoft/Windows/Fonts"
  mkdir -p "$fdir"
  for f in "${OMG_FONT_FILES[@]}"; do
    cp -f "$tmp/$f.ttf" "$fdir/$f.ttf"
    name="JetBrainsMono Nerd Font ${f#JetBrainsMonoNerdFont-} (TrueType)"
    MSYS2_ARG_CONV_EXCL='*' reg.exe add 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts' \
      /v "$name" /t REG_SZ /d "$(cygpath -w "$fdir/$f.ttf")" /f >/dev/null ||
      warn "couldn't register $f (it's copied; Windows may still pick it up after sign-out)"
    # remember for uninstall
    printf '%s\t%s\n' "$name" "$fdir/$f.ttf" >>"$OMG_HOME/fonts.tsv"
  done
  rm -rf "$tmp"
  OMG_NERD_FONT=$(omg_font_family "$fdir/${OMG_FONT_FILES[0]}.ttf") || OMG_NERD_FONT=$OMG_FONT_FACE
  ok "Installed $OMG_FONT_FACE (restart Windows Terminal to see it)"
}

# omg_font_uninstall: remove only fonts we installed (listed in fonts.tsv).
omg_font_uninstall() {
  [ -f "$OMG_HOME/fonts.tsv" ] || return 0
  local name file
  while IFS=$'\t' read -r name file; do
    if dry; then say "    would remove font $name ($file)"; continue; fi
    MSYS2_ARG_CONV_EXCL='*' reg.exe delete 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts' /v "$name" /f >/dev/null 2>&1
    rm -f "$file" 2>/dev/null || warn "font file in use, remove it after closing terminals: $file"
  done <"$OMG_HOME/fonts.tsv"
}

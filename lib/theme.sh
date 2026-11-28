# lib/theme.sh: themes live in themes/<name>/:
#   theme.conf      description=, nerd_font=yes|no, swatch= (hex colours for `theme list`)
#   starship.toml   the prompt
#   wt-scheme.json  Windows Terminal colour scheme (its "name" is what profiles refer to)
#   minttyrc        mintty colours
# The active prompt config is a copy at $OMG_HOME/starship.toml; STARSHIP_CONFIG points
# there, so your own ~/.config/starship.toml is never touched.

omg_theme_dir() { printf '%s' "$OMG_SRC/themes/$1"; }
omg_theme_exists() { [ -f "$OMG_SRC/themes/$1/starship.toml" ]; }
omg_theme_names() { local d; for d in "$OMG_SRC"/themes/*/; do d=${d%/}; [ -f "$d/starship.toml" ] && printf '%s\n' "${d##*/}"; done; }
omg_theme_conf() { sed -n "s/^$2=//p" "$1/theme.conf" 2>/dev/null | head -1; }

# omg_theme_font THEME_DIR: font face for terminals ('' = leave the terminal's font alone)
omg_theme_font() {
  [ "$(omg_theme_conf "$1" nerd_font)" = yes ] || { printf ''; return; }
  printf '%s' "${OMG_NERD_FONT:-}"
}

# _swatch HEX: a coloured block, truecolor
_swatch() {
  local h=${1#\#}
  printf '\e[48;2;%d;%d;%dm  \e[0m' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"
}

omg_theme_list() {
  local cur n d c
  cur=$(omg_config_get theme soft-pills)
  for n in $(omg_theme_names); do
    d=$(omg_theme_dir "$n")
    printf '%s %-12s ' "$([ "$n" = "$cur" ] && echo '*' || echo ' ')" "$n"
    if omg_color; then for c in $(omg_theme_conf "$d" swatch); do _swatch "$c"; done; printf ' '; fi
    printf '%s%s\n' "$(omg_theme_conf "$d" description)" \
      "$([ "$(omg_theme_conf "$d" nerd_font)" = yes ] && echo ' (needs a Nerd Font)')"
  done
}

# omg_theme_apply NAME [--no-wt]: prompt + Windows Terminal + mintty, all at once
omg_theme_apply() {
  local name=$1 no_wt=${2:-0} d
  omg_theme_exists "$name" || die "no theme '$name' (try: omg theme list)"
  d=$(omg_theme_dir "$name")
  if [ "$(omg_theme_conf "$d" nerd_font)" = yes ] && [ -z "${OMG_NERD_FONT:-}" ]; then
    warn "theme '$name' uses Nerd Font glyphs and no Nerd Font was found: icons will show as boxes"
  fi
  omg_write_from "$OMG_HOME/starship.toml" "$d/starship.toml"
  # big-repo variant: same theme, git_status off (see core/zshrc, "Big-repo mode")
  local fast; fast=$(mktemp)
  perl -0pe 's/^\[git_status\]\n/[git_status]\ndisabled = true\n/m or $_ .= "\n[git_status]\ndisabled = true\n"' \
    "$d/starship.toml" >"$fast"
  omg_write_from "$OMG_HOME/starship-fast.toml" "$fast"
  rm -f "$fast"
  omg_mintty_apply "$d"
  [ "$no_wt" = 1 ] || omg_wt_apply "$d"
  omg_config_set theme "$name"
}

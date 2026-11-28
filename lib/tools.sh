# lib/tools.sh: zsh plugins and the starship prompt engine.

# Plugins are pinned to a commit and fetched with git (always present in Git Bash).
OMG_PLUGINS=(
  "zsh-autosuggestions https://github.com/zsh-users/zsh-autosuggestions.git 85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5"
  "zsh-syntax-highlighting https://github.com/zsh-users/zsh-syntax-highlighting.git e6683f20e5c38d3e5447f45845d04ddda75d0f23"
)

# Starship, only downloaded if none is installed.
OMG_STARSHIP_VERSION=v1.27.0
OMG_STARSHIP_URL=https://github.com/starship/starship/releases/download/$OMG_STARSHIP_VERSION/starship-x86_64-pc-windows-msvc.zip
OMG_STARSHIP_SHA256=7764f861805376af2812dd78c84fadc16b714cf3f346baed9b597bfda8484403

omg_plugins_install() {
  local line name url rev dir
  for line in "${OMG_PLUGINS[@]}"; do
    read -r name url rev <<<"$line"
    dir="$OMG_HOME/plugins/$name"
    if [ "$(git -C "$dir" rev-parse HEAD 2>/dev/null)" = "$rev" ]; then continue; fi
    # OMG_PLUGIN_SRC: a folder of local clones to fetch from (tests, offline installs)
    [ -n "${OMG_PLUGIN_SRC:-}" ] && url="$(posix "$OMG_PLUGIN_SRC")/$name"
    if dry; then say "    would fetch $name @ ${rev:0:7} from $url"; continue; fi
    info "Fetching $name @ ${rev:0:7}"
    rm -rf "$dir.new" && mkdir -p "$dir.new"
    if git -C "$dir.new" init -q && git -C "$dir.new" fetch -q --depth 1 "$url" "$rev" 2>/dev/null &&
       git -C "$dir.new" -c advice.detachedHead=false checkout -q FETCH_HEAD; then
      rm -rf "$dir" && mv "$dir.new" "$dir"
    else
      rm -rf "$dir.new"; die "couldn't fetch $name from $url"
    fi
  done
  dry || ok "zsh plugins ready"
}

omg_starship_install() {
  if [ -n "$OMG_STARSHIP" ]; then ok "starship found: $OMG_STARSHIP"; return 0; fi
  warn "starship (the prompt engine all themes use) is not installed"
  if ! ask "Download starship $OMG_STARSHIP_VERSION (~4.8 MB, github.com/starship) into $OMG_HOME/bin?"; then
    warn "skipped: install it yourself (winget install Starship.Starship), then run: omg repair"
    return 0
  fi
  local zip="$OMG_HOME/cache/starship-$OMG_STARSHIP_VERSION.zip"
  omg_download "$OMG_STARSHIP_URL" "$zip" "$OMG_STARSHIP_SHA256" || die "starship download failed"
  dry && return 0
  mkdir -p "$OMG_HOME/bin"
  "$(posix "${WINDIR:-C:/Windows}")/System32/tar.exe" -xf "$(cygpath -w "$zip")" -C "$(cygpath -w "$OMG_HOME/bin")" starship.exe ||
    die "couldn't unpack starship"
  OMG_STARSHIP="$OMG_HOME/bin/starship.exe"
  ok "starship installed: $OMG_STARSHIP"
}

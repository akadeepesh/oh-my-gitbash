# lib/mintty.sh: theme the standalone Git Bash window (mintty) via ~/.minttyrc.
# mintty applies settings in file order, so our block goes at the bottom and wins over
# earlier lines without deleting them. Uninstall removes the block.

omg_mintty_apply() {
  local theme_dir=$1 font body
  font=$(omg_theme_font "$theme_dir")
  body="# Managed by oh-my-gitbash (theme: $(basename "$theme_dir")). Remove with: omg uninstall"
  [ -n "$font" ] && body+=$'\n'"Font=$font"
  body+=$'\n'"$(grep -v '^[[:space:]]*#' "$theme_dir/minttyrc" | sed '/^[[:space:]]*$/d')"
  omg_block_set "$HOME/.minttyrc" "$body" bottom
}

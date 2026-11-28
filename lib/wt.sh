# lib/wt.sh: Windows Terminal integration. See lib/wt.pl for how settings.json is edited.
#
# We add one colour scheme and one profile ("Git Bash (oh-my-gitbash)"), and change
# nothing else: not your default profile, not your other profiles.

OMG_WT_GUID='{7d3b5a0e-6f1c-4c2b-9b7e-0a6d6f6b6773}'   # fixed, so re-runs update in place
OMG_WT_PROFILE_NAME='Git Bash (oh-my-gitbash)'

_omg_wt_pl() { perl "$OMG_SRC/lib/wt.pl" "$@"; }

# omg_wt_apply THEME_DIR: put THEME's scheme and our profile into every settings.json.
omg_wt_apply() {
  local theme_dir=$1 f scheme_f profile_f font icon cand
  [ -n "$OMG_WT_SETTINGS" ] || { say "  Windows Terminal not found: skipped"; return 0; }
  scheme_f=$(mktemp); profile_f=$(mktemp); cand=$(mktemp)
  cp "$theme_dir/wt-scheme.json" "$scheme_f"
  font=$(omg_theme_font "$theme_dir")
  icon="$OMG_GIT_ROOT_WIN\\mingw64\\share\\git\\git-for-windows.ico"
  [ -f "$OMG_GIT_ROOT/ucrt64/share/git/git-for-windows.ico" ] && icon="$OMG_GIT_ROOT_WIN\\ucrt64\\share\\git\\git-for-windows.ico"
  perl -MJSON::PP -e '
    my ($guid, $name, $cmd, $icon, $scheme, $face) = @ARGV;
    my %p = (guid => $guid, name => $name, commandline => $cmd, icon => $icon,
             startingDirectory => "%USERPROFILE%", colorScheme => $scheme, hidden => JSON::PP::false);
    $p{font} = { face => $face } if length $face;
    print JSON::PP->new->canonical->encode(\%p);' \
    "$OMG_WT_GUID" "$OMG_WT_PROFILE_NAME" "\"$OMG_GIT_ROOT_WIN\\bin\\bash.exe\" -i -l" "$icon" \
    "$(perl -MJSON::PP -0777 -ne 'print decode_json($_)->{name}' "$scheme_f")" "$font" >"$profile_f"

  while IFS= read -r f; do
    [ -f "$f" ] || continue
    if ! _omg_wt_pl validate "$f" 2>/dev/null; then
      warn "$f is not valid JSON right now; not touching it (fix it in Windows Terminal first)"
      continue
    fi
    _omg_wt_pl apply "$f" "$scheme_f" "$profile_f" >"$cand" || { warn "couldn't update $f"; continue; }
    # never write something Windows Terminal can't read
    _omg_wt_pl validate "$cand" || { warn "internal error: result for $f didn't validate; left it alone"; continue; }
    local before
    before=$(cat "$f"; printf x); before=${before%x}     # x keeps trailing newlines
    omg_write_from "$f" "$cand"
    if ! dry && ! _omg_wt_pl validate "$f"; then          # belt and braces
      printf '%s' "$before" >"$f"
      warn "$f failed validation after writing; restored it"
      continue
    fi
    dry || ok "Windows Terminal: profile '$OMG_WT_PROFILE_NAME' + scheme ($(basename "$(dirname "$(dirname "$f")")"))"
  done <<<"$OMG_WT_SETTINGS"
  rm -f "$scheme_f" "$profile_f" "$cand"
}

# omg_wt_remove: take our regions out of every settings.json we touched.
omg_wt_strip() { _omg_wt_pl strip "$1"; }

# lib/common.sh: shared helpers for oh-my-gitbash. Sourced by bin/omg.
#
# Every change to the user's files goes through omg_write (or omg_block_*), so that:
#   - --dry-run prints a diff instead of writing
#   - the file is backed up (lib/backup.sh) before its first change in this run
#   - a file whose content wouldn't change is never rewritten (idempotency)

OMG_VERSION=0.1.0
OMG_HOME=${OMG_HOME:-$HOME/.oh-my-gitbash}
OMG_DRY_RUN=${OMG_DRY_RUN:-0}
OMG_YES=${OMG_YES:-0}
declare -gA _omg_dry_seen 2>/dev/null || true   # dry run: our own files already announced
OMG_MARK_BEGIN='# >>> oh-my-gitbash >>>'
OMG_MARK_END='# <<< oh-my-gitbash <<<'

# Colours on a terminal; CLICOLOR_FORCE=1 forces them (e.g. scripts/record.sh), NO_COLOR turns them off.
omg_color() { { [ -t 1 ] || [ -n "${CLICOLOR_FORCE:-}" ]; } && [ -z "${NO_COLOR:-}" ]; }
if omg_color; then
  _c_b=$'\e[1m' _c_dim=$'\e[2m' _c_red=$'\e[31m' _c_grn=$'\e[32m' _c_yel=$'\e[33m' _c_blu=$'\e[34m' _c_off=$'\e[0m'
else
  _c_b='' _c_dim='' _c_red='' _c_grn='' _c_yel='' _c_blu='' _c_off=''
fi

# Messages show paths under HOME as ~/... (shorter, and no username in screenshots).
# _tilde MSG...: sets _m.
_tilde() { _m="$*"; [ -n "${HOME:-}" ] && [ "$HOME" != / ] && _m=${_m//"$HOME"\//\~/}; }
say()  { _tilde "$@"; printf '%s\n' "$_m"; }
info() { _tilde "$@"; printf '%s==>%s %s\n' "$_c_blu$_c_b" "$_c_off" "$_m"; }
ok()   { _tilde "$@"; printf ' %s✓%s %s\n' "$_c_grn" "$_c_off" "$_m"; }
warn() { _tilde "$@"; printf ' %s!%s %s\n' "$_c_yel" "$_c_off" "$_m" >&2; }
err()  { _tilde "$@"; printf '%serror:%s %s\n' "$_c_red$_c_b" "$_c_off" "$_m" >&2; }
die()  { err "$*"; exit 1; }
dry()  { [ "$OMG_DRY_RUN" = 1 ]; }

# ask QUESTION: yes/no prompt; --yes answers yes; no tty answers no.
ask() {
  [ "$OMG_YES" = 1 ] && return 0
  [ -t 0 ] || { warn "$1 (no terminal to ask; skipping; pass --yes to allow)"; return 1; }
  local a
  printf '%s?%s %s [y/N] ' "$_c_yel$_c_b" "$_c_off" "$1"
  read -r a
  case $a in [yY]*) return 0 ;; *) return 1 ;; esac
}

# posix PATH: normalise a Windows or mixed path ("D:\x", "D:/x") to /d/x.
posix() { cygpath -u "$1" 2>/dev/null || printf '%s' "$1"; }

# sha256 FILE: print the hash only.
sha256() { sha256sum <"$1" | cut -d" " -f1; }   # stdin: a "\" in the name would prefix the hash with "\"

# omg_write FILE CONTENT: replace FILE with CONTENT (exact bytes, no newline added).
# Dry run: print a unified diff. Unchanged content: do nothing.
omg_write() {
  local f=$1 new=$2 tmp
  if [ -f "$f" ] && [ "$(cat "$f"; printf x)" = "${new}x" ]; then
    return 0
  fi
  if dry; then
    case $f in "$OMG_HOME"/*)   # our own files: just name them, once
      [ -n "${_omg_dry_seen[$f]-}" ] && return 0
      _omg_dry_seen[$f]=1
      say "    would $([ -f "$f" ] && echo update || echo create) $f ($(printf '%s' "$new" | wc -l) lines)"
      return 0 ;;
    esac
    say "${_c_b}--- would change: $f${_c_off}"
    tmp=$(mktemp)
    printf '%s' "$new" >"$tmp"
    if [ -f "$f" ]; then _tilde "$f"; diff -u --label "$_m" --label "$_m (new)" "$f" "$tmp" | sed 's/^/    /'
    else sed 's/^/    + /' "$tmp"; fi
    rm -f "$tmp"
    return 0
  fi
  omg_backup "$f"
  mkdir -p "$(dirname "$f")"
  tmp="$f.omg-tmp.$$"
  printf '%s' "$new" >"$tmp" && mv -f "$tmp" "$f"   # atomic on the same volume
  OMG_CHANGED=$(( ${OMG_CHANGED:-0} + 1 ))
  case $f in "$OMG_HOME"/*|*/settings.json) ;; *) ok "$f" ;; esac   # WT reports itself
}

# omg_write_from FILE SRC: like omg_write, with SRC's exact bytes as the content.
omg_write_from() {
  local c
  c=$(cat "$2"; printf x)
  omg_write "$1" "${c%x}"
}

# omg_block_strip FILE: print FILE without our marked block(s), and without the one
# blank separator line omg_block_set adds (before a bottom block, after a top block).
omg_block_strip() {
  [ -f "$1" ] || return 0
  awk -v b="$OMG_MARK_BEGIN" -v e="$OMG_MARK_END" '
    function flush() { if (held) { print ""; held = 0; printed = 1 } }
    skip { if ($0 == e) { skip = 0; after = 1 }; next }
    $0 == b { held = 0; skip = 1; top = !printed; next }
    after && top && $0 == "" { after = 0; top = 0; next }
    { after = 0; top = 0 }
    $0 == "" { flush(); held = 1; next }
    { flush(); print; printed = 1 }
    END { flush() }' "$1"
}

# omg_block_set FILE BODY [top|bottom]: put BODY between our markers in FILE.
# An existing block is replaced in place; otherwise it is added at the top or bottom.
# The rest of the file is never touched.
omg_block_set() {
  local f=$1 body=$2 where=${3:-bottom} cur new block
  block="$OMG_MARK_BEGIN"$'\n'"$body"$'\n'"$OMG_MARK_END"
  if [ -f "$f" ]; then cur=$(cat "$f"; printf x); cur=${cur%x}; else cur=''; fi
  if [ -f "$f" ] && grep -qxF "$OMG_MARK_BEGIN" "$f"; then
    # replace the first block, drop any duplicates
    new=$(awk -v b="$OMG_MARK_BEGIN" -v e="$OMG_MARK_END" -v blk="$block" '
      $0 == b { if (!done) { print blk; done = 1 } skip = 1; next }
      skip && $0 == e { skip = 0; next }
      !skip { print }' "$f"; printf x)
    new=${new%x}
    # awk always ends with a newline; keep the original ending
    case $cur in *$'\n') ;; *) new=${new%$'\n'} ;; esac
  elif [ -z "$cur" ]; then
    new="$block"$'\n'
  elif [ "$where" = top ]; then
    new="$block"$'\n'$'\n'"$cur"
  else
    case $cur in *$'\n') new="$cur"$'\n'"$block"$'\n' ;; *) new="$cur"$'\n'$'\n'"$block"$'\n' ;; esac
  fi
  omg_write "$f" "$new"
}

# omg_config_get KEY [DEFAULT] / omg_config_set KEY VALUE: $OMG_HOME/config (key=value)
omg_config_get() {
  local v
  v=$(sed -n "s/^$1=//p" "$OMG_HOME/config" 2>/dev/null | tail -1)
  printf '%s' "${v:-${2:-}}"
}
omg_config_set() {   # updates the key in place (keeps line order: re-runs change nothing)
  local cur='' new
  [ -f "$OMG_HOME/config" ] && { cur=$(cat "$OMG_HOME/config"; printf x); cur=${cur%x}; }
  if printf '%s' "$cur" | grep -q "^$1="; then
    new=$(printf '%s' "$cur" | awk -v k="$1" -v v="$2" 'BEGIN { FS = OFS = "=" } $1 == k { print k "=" v; next } { print }')$'\n'
  else
    new="$cur$1=$2"$'\n'
  fi
  omg_write "$OMG_HOME/config" "$new"
}

# omg_download URL DEST [SHA256]: download with curl, verify the hash if given.
omg_download() {
  local url=$1 dest=$2 want=${3:-} got
  if dry; then say "    would download $url"; return 0; fi
  mkdir -p "$(dirname "$dest")"
  curl -fsSL --retry 2 -o "$dest.part" "$url" || { rm -f "$dest.part"; return 1; }
  if [ -n "$want" ]; then
    got=$(sha256 "$dest.part")
    if [ "$got" != "$want" ]; then
      rm -f "$dest.part"
      err "checksum mismatch for $url"; err "  expected $want"; err "  got      $got"
      return 1
    fi
  fi
  mv -f "$dest.part" "$dest"
}

# omg_wt_label SETTINGS_PATH: which Windows Terminal a settings.json belongs to.
omg_wt_label() {
  case $1 in
    *WindowsTerminalPreview_*) printf 'Windows Terminal Preview' ;;
    */Packages/Microsoft.WindowsTerminal_*) printf 'Windows Terminal' ;;
    *) printf 'Windows Terminal (unpackaged)' ;;
  esac
}

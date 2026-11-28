# lib/backup.sh: back up files before their first change, and restore them.
#
# Layout: $OMG_HOME/backups/<timestamp>/
#   manifest.tsv   one line per file: <n> TAB <state> TAB <sha256 or -> TAB <path>
#                  state is "file" (copy saved as files/<n>) or "absent" (did not exist)
#   files/<n>      exact copy (cp -p) of the original
# A backup dir is only created when a run actually changes something.
# Files inside $OMG_HOME are ours and are not backed up.

OMG_BACKUP_DIR=''
declare -A _omg_backed_up

omg_backup() {
  local f=$1 n
  case $f in "$OMG_HOME"/*) return 0 ;; esac
  [ -n "${_omg_backed_up[$f]:-}" ] && return 0
  if [ -z "$OMG_BACKUP_DIR" ]; then
    OMG_BACKUP_DIR="$OMG_HOME/backups/$(date +%Y%m%d-%H%M%S)-$$"
    mkdir -p "$OMG_BACKUP_DIR/files"
    : >"$OMG_BACKUP_DIR/manifest.tsv"
  fi
  n=$(( $(wc -l <"$OMG_BACKUP_DIR/manifest.tsv") + 1 ))
  if [ -f "$f" ]; then
    cp -p "$f" "$OMG_BACKUP_DIR/files/$n"
    printf '%s\tfile\t%s\t%s\n' "$n" "$(sha256 "$f")" "$f" >>"$OMG_BACKUP_DIR/manifest.tsv"
  else
    printf '%s\tabsent\t-\t%s\n' "$n" "$f" >>"$OMG_BACKUP_DIR/manifest.tsv"
  fi
  _omg_backed_up[$f]=1
}

# omg_backup_originals: print "<path> TAB <state> TAB <saved copy>" for every file we
# have ever changed, using the *earliest* backup of each (its state before oh-my-gitbash).
omg_backup_originals() {
  local d
  declare -A seen
  for d in "$OMG_HOME"/backups/*/; do        # timestamps sort oldest first
    [ -f "$d/manifest.tsv" ] || continue
    while IFS=$'\t' read -r n state _sha path; do
      [ -n "${seen[$path]:-}" ] && continue
      seen[$path]=1
      printf '%s\t%s\t%s\n' "$path" "$state" "${d}files/$n"
    done <"$d/manifest.tsv"
  done
}

# omg_restore_file PATH STATE SAVED STRIPPED_CONTENT
# Put PATH back the way it was. We first remove only our own blocks (STRIPPED_CONTENT is
# the file with them removed). If that equals the original, the exact original bytes are
# copied back. If the user has edited the file since, their edits are kept, only our
# blocks go, and we say where the original is.
omg_restore_file() {
  local path=$1 state=$2 saved=$3 stripped=$4 orig
  if [ "$state" = absent ]; then
    if [ -z "$(printf '%s' "$stripped" | tr -d '[:space:]')" ]; then
      if dry; then say "    would delete $path (created by oh-my-gitbash)"; else rm -f "$path"; fi
      return 0
    fi
    warn "$path has your own content now; kept it, removed only our blocks"
    omg_write "$path" "$stripped"
    return 0
  fi
  orig=$(cat "$saved"; printf x); orig=${orig%x}
  # Compare ignoring trailing blank lines: adding a block may have added one.
  if [ "$(printf '%s' "$stripped" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')" = \
       "$(printf '%s' "$orig" | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')" ]; then
    if dry; then say "    would restore $path from $saved"
    elif ! cmp -s "$saved" "$path"; then cp -p "$saved" "$path"; fi
  else
    warn "$path changed since install; kept your edits, removed only our blocks (original: $saved)"
    omg_write "$path" "$stripped"
  fi
}

#!/usr/bin/env bash
# tests/run.sh: end-to-end tests against a sandbox. Never touches the real HOME.
#
# Usage (from a Git Bash whose Git is the one to test, e.g. a Portable Git copy):
#   OMG_TEST_DIR=/d/tmp/omg-test tests/run.sh
# Env:
#   OMG_TEST_DIR       scratch folder (wiped at start; must not be your HOME)
#   OMG_ZSH_PKG        local copy of the pinned zsh package (else it's downloaded)
#   OMG_PLUGIN_SRC     folder with local clones of the zsh plugins (else GitHub)
#   OMG_BUDGET_MS      startup budget for zsh ready-to-type (default from bin/omg)
#   ONLY               run only tests whose name contains this
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
T=${OMG_TEST_DIR:?set OMG_TEST_DIR to a scratch folder}
T=$(cygpath -u "$T")
REAL_HOME=$(cygpath -u "${USERPROFILE:-$HOME}")
case $T in "$REAL_HOME"|"$REAL_HOME/"*) echo "refusing: OMG_TEST_DIR is inside a real home folder" >&2; exit 2 ;; esac
case $T in /|/c|/d|/c/|/d/) echo "refusing: OMG_TEST_DIR=$T" >&2; exit 2 ;; esac

pass=0 fail=0 failed=()
t_ok()   { pass=$((pass + 1)); printf '  \e[32mPASS\e[0m %s\n' "$1"; }
t_fail() { fail=$((fail + 1)); failed+=("$1"); printf '  \e[31mFAIL\e[0m %s\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/       /' | head -30; }
want()   { case $1 in *"${ONLY:-}"*) return 0 ;; esac; return 1; }

# snapshot DIR: "sha  path" of every file under DIR, sorted
snapshot() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 -r sha256sum); }

# A fake user: HOME with a space in its name, realistic existing dotfiles.
setup_home() {
  rm -rf "$T" && mkdir -p "$T"     # $T is checked above
  H="$T/home/Jane Doe"
  LA="$H/AppData/Local"
  mkdir -p "$H" "$LA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState" "$LA/Microsoft/Windows Terminal"
  printf '%s\n' '# my bashrc' 'alias gs="git status"' 'export EDITOR=vim' >"$H/.bashrc"
  printf '%s' '# no trailing newline here' >>"$H/.bashrc"
  printf '%s\n' 'set bell-style none' >"$H/.inputrc"
  printf '%s\n' 'FontHeight=12' 'Columns=120' >"$H/.minttyrc"
  printf '%s\n' '# my profile' 'export FOO=1' '[ -f ~/.bashrc ] && . ~/.bashrc' >"$H/.bash_profile"
  cp "$REPO/tests/fixtures/wt-default.json" "$LA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  cp "$REPO/tests/fixtures/wt-oldformat-min.json" "$LA/Microsoft/Windows Terminal/settings.json"
  WT1="$LA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
  WT2="$LA/Microsoft/Windows Terminal/settings.json"
}

# omg ARGS...: run the CLI as the fake user
omg() {
  env HOME="$H" USERPROFILE="$(cygpath -w "$H")" LOCALAPPDATA="$(cygpath -w "$LA")" \
      OMG_HOME="$H/.oh-my-gitbash" OMG_NERD_FONT="JetBrainsMono Nerd Font" NO_COLOR=1 \
      bash "$REPO/bin/omg" "$@"
}

count_blocks() { grep -cxF '# >>> oh-my-gitbash >>>' "$1" 2>/dev/null || true; }

echo "oh-my-gitbash tests"
echo "  Git: $(cygpath -w /) ($(git --version))"
echo "  scratch: $T"

# ---------------------------------------------------------------------------------------
if want font-name; then
  # mintty matches a font by its Windows family name (nameID 1), e.g. "JetBrainsMono NF",
  # not "JetBrainsMono Nerd Font": read it from the file. Consolas ships with Windows.
  n=$(bash -c '. "$1/lib/common.sh"; . "$1/lib/detect.sh"; omg_font_family "$2"' x "$REPO" "$(cygpath -u "${WINDIR:-C:/Windows}")/Fonts/consola.ttf")
  [ "$n" = Consolas ] && t_ok "font family name read from the .ttf (Consolas)" || t_fail "font family name" "got: $n"
fi

if want wt-unit; then
  setup_home
  sch=$(mktemp); prof=$(mktemp)
  printf '%s' '{"name":"x","background":"#000000"}' >"$sch"
  printf '%s' '{"guid":"{7d3b5a0e-6f1c-4c2b-9b7e-0a6d6f6b6773}","name":"p","commandline":"C:\\Program Files\\Git\\bin\\bash.exe"}' >"$prof"
  okall=1 msg=''
  for f in "$WT1" "$WT2"; do
    out=$(mktemp)
    perl "$REPO/lib/wt.pl" apply "$f" "$sch" "$prof" >"$out" || { okall=0; msg+="apply failed: $f"$'\n'; }
    perl "$REPO/lib/wt.pl" validate "$out" || { okall=0; msg+="result invalid: $f"$'\n'; }
    grep -q '"name" : "p"' "$out" || { okall=0; msg+="profile missing: $f"$'\n'; }
    perl "$REPO/lib/wt.pl" apply "$out" "$sch" "$prof" | cmp -s - "$out" || { okall=0; msg+="apply not idempotent: $f"$'\n'; }
    perl "$REPO/lib/wt.pl" strip "$out" | cmp -s - "$f" || { okall=0; msg+="strip didn't restore exact bytes: $f"$'\n'; }
    rm -f "$out"
  done
  printf '{"a": 1,, }' >"$T/bad.json"
  perl "$REPO/lib/wt.pl" validate "$T/bad.json" 2>/dev/null && { okall=0; msg+="invalid JSON passed validation"$'\n'; }
  [ $okall = 1 ] && t_ok "wt.pl: apply/strip/validate on commented, minified and old-format files" || t_fail "wt.pl unit" "$msg"
  rm -f "$sch" "$prof"
fi

# ---------------------------------------------------------------------------------------
if want dry-run; then
  setup_home
  before=$(snapshot "$T")
  out=$(omg install --dry-run --no-font 2>&1)
  after=$(snapshot "$T")
  if [ "$before" = "$after" ] && [ ! -e "$H/.oh-my-gitbash" ]; then
    t_ok "--dry-run changes nothing (checksums of every file identical)"
  else
    t_fail "--dry-run changed files" "$(diff <(echo "$before") <(echo "$after"))"
  fi
  echo "$out" | grep -q 'would change: .*\.bashrc' && echo "$out" | grep -q 'settings.json' &&
    t_ok "--dry-run shows the changes (dotfiles, Windows Terminal)" || t_fail "--dry-run output" "$out"
fi

# ---------------------------------------------------------------------------------------
if want install; then
  setup_home
  orig=$(snapshot "$H")
  out=$(omg install --no-font --yes 2>&1); rc=$?
  [ $rc = 0 ] && t_ok "install succeeds (HOME with a space, Git in '$(cygpath -w /)')" || t_fail "install failed (rc=$rc)" "$out"

  bad=''
  for f in .bashrc .zshrc .zshenv .inputrc .minttyrc; do
    [ "$(count_blocks "$H/$f")" = 1 ] || bad+="$f has $(count_blocks "$H/$f") blocks; "
  done
  [ -z "$bad" ] && t_ok "exactly one marked block in each dotfile" || t_fail "blocks" "$bad"
  head -1 "$H/.bashrc" | grep -qxF '# >>> oh-my-gitbash >>>' && t_ok "~/.bashrc block is at the top (zsh starts before the rest)" || t_fail "bashrc block position" "$(head -3 "$H/.bashrc")"
  grep -q 'alias gs="git status"' "$H/.bashrc" && grep -q 'no trailing newline here' "$H/.bashrc" && t_ok "user's own .bashrc lines kept" || t_fail "user lines lost" "$(cat "$H/.bashrc")"

  okwt=1
  for f in "$WT1" "$WT2"; do perl "$REPO/lib/wt.pl" validate "$f" || okwt=0; done
  [ $okwt = 1 ] && t_ok "Windows Terminal settings still valid" || t_fail "WT invalid after install"
  if grep -q '// Put settings here that you want to apply to all profiles.' "$WT1" &&
     grep -q '/\* user.s choice \*/' "$WT1" && grep -q '"source": "Git", // keep me' "$WT1"; then
    t_ok "Windows Terminal comments kept"
  else t_fail "WT comments lost"; fi
  grep -q 'oh-my-gitbash soft-pills' "$WT1" && grep -q 'Git Bash (oh-my-gitbash)' "$WT1" && grep -q 'JetBrainsMono Nerd Font' "$WT1" &&
    t_ok "WT: scheme, profile and font added" || t_fail "WT content" "$(grep -n oh-my-gitbash "$WT1")"
  grep -q '"defaultProfile": "{61c54bbd' "$WT1" && t_ok "WT: default profile unchanged" || t_fail "WT default profile changed"

  z="$H/.oh-my-gitbash/zsh/usr/bin/zsh.exe"
  [ -x "$z" ] && [ ! -e "$(cygpath -u "$(cygpath -w /)")/usr/bin/zsh.exe" ] &&
    t_ok "zsh installed in HOME, Git folder untouched" || t_fail "zsh location"

  # zsh works for real: interactive, modules, completion, plugins, prompt
  zout=$(env HOME="$H" USERPROFILE="$(cygpath -w "$H")" "$z" -i -c '
    print -r "mods:${+modules[zsh/zle]}${+modules[zsh/complist]}"
    print -r "comps:${#_comps}"
    print -r "autosuggest:${+functions[_zsh_autosuggest_start]}"
    print -r "highlight:${+functions[_zsh_highlight]}"
    print -r "hook:${+functions[_omg_precmd]}"
    print -r "upkey:$(bindkey "^[[A")"' 2>&1)
  if echo "$zout" | grep -q 'mods:11' && echo "$zout" | grep -qE 'comps:[0-9]{3,}' &&
     echo "$zout" | grep -q 'autosuggest:1' && echo "$zout" | grep -q 'highlight:1' &&
     echo "$zout" | grep -q 'hook:1' && echo "$zout" | grep -q 'up-line-or-beginning-search'; then
    t_ok "zsh: modules, completion, plugins, prompt hook, Up = prefix search"
  else t_fail "zsh setup" "$zout"; fi

  # the prompt hooks must run cleanly after a command (duration set) and produce a prompt
  hout=$(cd "$T" && env HOME="$H" USERPROFILE="$(cygpath -w "$H")" "$z" -i -c \
    '_omg_t0=$(( EPOCHREALTIME - 2.5 )); _omg_precmd; print -r -- "len=${#PROMPT}"; print -r -- "$PROMPT"' 2>&1)
  if echo "$hout" | grep -qE '^len=[1-9]' && ! echo "$hout" | grep -qiE 'error|unknown|not found' &&
     echo "$hout" | grep -q 'omg-test'; then
    t_ok "zsh prompt hook: no errors after a command, shows the folder with /"
  else t_fail "zsh prompt hook" "$hout"; fi
  hout=$(cd "$T" && env HOME="$H" USERPROFILE="$(cygpath -w "$H")" OMG_NO_ZSH=1 bash -i -c \
    '_omg_t0=$(( ${EPOCHREALTIME/[.,]/}/1000 - 2500 )); _omg_prompt; echo "len=${#PS1}"; echo "$PS1"' 2>&1 </dev/null)
  if echo "$hout" | grep -qE '^len=[1-9]' && ! echo "$hout" | grep -qiE 'error|unknown|not found|syntax'; then
    t_ok "bash prompt hook: no errors after a command"
  else t_fail "bash prompt hook" "$hout"; fi

  # bash -i -c must run the command, not turn into zsh
  bout=$(env HOME="$H" USERPROFILE="$(cygpath -w "$H")" bash -i -c 'echo ran-in-bash' 2>&1 </dev/null)
  echo "$bout" | grep -q ran-in-bash && t_ok "bash -i -c still runs the command" || t_fail "bash -i -c" "$bout"

  # ---- idempotency
  snap1=$(snapshot "$H")
  out2=$(omg install --no-font --yes 2>&1)
  snap2=$(snapshot "$H")
  if [ "$snap1" = "$snap2" ] && echo "$out2" | grep -q 'nothing changed'; then
    t_ok "second install changes nothing"
  else t_fail "second install changed files" "$(diff <(echo "$snap1") <(echo "$snap2"))"$'\n'"$(echo "$out2" | tail -5)"; fi

  # ---- theme switching
  out3=$(omg theme set pastel 2>&1)
  grep -q 'oh-my-gitbash pastel' "$WT1" && ! grep -q 'oh-my-gitbash soft-pills' "$WT1" &&
    grep -q 'theme: pastel' "$H/.minttyrc" && grep -q 'BackgroundColour=26,27,38' "$H/.minttyrc" && cmp -s "$H/.oh-my-gitbash/starship.toml" "$REPO/themes/pastel/starship.toml" &&
    [ "$(count_blocks "$H/.minttyrc")" = 1 ] &&
    t_ok "theme set pastel: prompt, Windows Terminal and mintty switched together" || t_fail "theme set" "$out3"
  grep -q '^disabled = true' "$H/.oh-my-gitbash/starship-fast.toml" && t_ok "big-repo variant of the theme generated" || t_fail "starship-fast.toml"
  # the starship the install found or downloaded (CI has none on PATH)
  ss=$(command -v starship || echo "$H/.oh-my-gitbash/bin/starship.exe")
  for th in $(cd "$REPO/themes" && ls -d */ | tr -d /); do
    w=$(STARSHIP_CONFIG="$REPO/themes/$th/starship.toml" "$ss" prompt 2>&1 >/dev/null)
    [ -z "$w" ] && t_ok "theme $th: starship config loads without warnings" || t_fail "theme $th warnings" "$w"
  done
  omg theme set soft-pills >/dev/null 2>&1

  # ---- uninstall restores everything exactly
  out4=$(omg uninstall --purge 2>&1)
  restored=$(snapshot "$H")
  if [ "$orig" = "$restored" ]; then
    t_ok "uninstall --purge: every file identical to before install (sha256)"
  else t_fail "uninstall left differences" "$(diff <(echo "$orig") <(echo "$restored"))"$'\n'"$out4"; fi
fi

# ---------------------------------------------------------------------------------------
if want user-edits; then
  setup_home
  omg install --no-font --yes --shell bash --theme minimal >/dev/null 2>&1
  printf '%s\n' 'export ADDED_AFTER_INSTALL=1' >>"$H/.bashrc"
  omg uninstall >/dev/null 2>&1
  if grep -q ADDED_AFTER_INSTALL "$H/.bashrc" && [ "$(count_blocks "$H/.bashrc")" = 0 ] && [ -d "$H/.oh-my-gitbash/backups" ]; then
    t_ok "uninstall keeps edits made after install, removes only our block, keeps backups"
  else t_fail "user edits on uninstall" "$(cat "$H/.bashrc")"; fi
  [ ! -e "$H/.zshrc" ] && t_ok "--shell bash creates no zsh files" || t_fail "--shell bash wrote .zshrc"
fi

# ---------------------------------------------------------------------------------------
if want budget; then
  setup_home
  omg install --no-font --yes >/dev/null 2>&1
  z="$H/.oh-my-gitbash/zsh/usr/bin/zsh.exe"
  mp="$H/.oh-my-gitbash/zsh/usr/lib/zsh/$("$z" -fc 'print $ZSH_VERSION')"
  budget=${OMG_BUDGET_MS:-$(sed -n 's/^OMG_BUDGET_MS=\${OMG_BUDGET_MS:-\([0-9]*\)}.*/\1/p' "$REPO/bin/omg")}
  # ready-to-type through a real pty, the way a terminal tab starts: bash --login -i
  # (which execs zsh). Prompt marker: a zle-line-init hook added for the test only.
  printf '%s\n' 'zmodload zsh/zle; autoload -Uz add-zle-hook-widget' \
    "__omg_mark() { print -n \$'\\e]9999;R\\a' >/dev/tty }" 'add-zle-hook-widget line-init __omg_mark' >>"$H/.zshrc"
  runs=()
  for i in 1 2 3 4 5 6; do
    r=$(env HOME="$H" USERPROFILE="$(cygpath -w "$H")" TERM=xterm-256color CHERE_INVOKING=1 MSYS=disable_pcon \
        timeout 60 "$z" -f -c 'module_path=($1 $module_path); shift; source "$@"' x "$mp" "$REPO/bench/pty.zsh" "$T" 3 bash --login -i)
    runs+=("$r")
  done
  ready=$(printf '%s\n' "${runs[@]:1}" | awk '{print $2}' | sort -n | awk '{a[NR]=$1} END {printf "%d", a[int((NR+1)/2)]}')
  prompt=$(printf '%s\n' "${runs[@]:1}" | awk '{print $3}' | sort -n | awk '{a[NR]=$1} END {printf "%d", a[int((NR+1)/2)]}')
  info="new tab (bash --login -i -> zsh) ready in ${ready} ms, prompt ${prompt} ms (budget ${budget} ms)"
  [ -n "$ready" ] && [ "$ready" -gt 0 ] && [ "$ready" -le "$budget" ] && t_ok "$info" || t_fail "startup over budget: $info" "${runs[*]}"
fi

echo
echo "  $pass passed, $fail failed"
[ $fail = 0 ] || { printf '  failed: %s\n' "${failed[@]}"; exit 1; }

#!/usr/bin/env bash
# scripts/record.sh: make docs/demo.gif and themes/<name>/screenshot.gif from real output.
#
# Nothing is filmed or faked: every line on screen is what the real command printed,
# run against a throwaway HOME (your own dotfiles are never touched). The prompts are
# drawn by the real starship with each theme's config. The script writes the output,
# with typing delays, as asciicast files (a text format), and agg renders them to GIF.
#
#   AGG=/d/tools/agg.exe FONT_DIR=/d/tools/fonts scripts/record.sh
#
# Needs: agg (github.com/asciinema/agg), a folder with a Nerd Font .ttf (FONT_DIR),
# starship on PATH. Optional: OMG_ZSH_PKG and OMG_PLUGIN_SRC (local copies, as for
# tests/run.sh) so the recorded install doesn't download anything.
# Env: DEMO_DIR (scratch, default $TMPDIR/omg-demo; wiped), FONT_FAMILY, COLS, ROWS.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
AGG=${AGG:-agg}
FONT_DIR=${FONT_DIR:?set FONT_DIR to a folder with a Nerd Font .ttf}
FONT_FAMILY=${FONT_FAMILY:-JetBrainsMonoNL Nerd Font}
DEMO=$(cygpath -u "${DEMO_DIR:-${TMPDIR:-/tmp}/omg-demo}")
COLS=${COLS:-100} ROWS=${ROWS:-30}
command -v starship >/dev/null || { echo "starship must be on PATH" >&2; exit 1; }
case $DEMO in "$HOME"|"$HOME"/*|/|/c|/d) echo "refusing: DEMO_DIR=$DEMO" >&2; exit 2 ;; esac

# ---- a throwaway user with a small JavaScript project --------------------------------
rm -rf "$DEMO" && mkdir -p "$DEMO"     # checked above
H="$DEMO/home"
W="$H/code/webapp"
LA="$H/AppData/Local"
mkdir -p "$W" "$LA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState"
cp "$REPO/tests/fixtures/wt-default.json" "$LA/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json"
printf '# my bashrc\nalias gs="git status"\n' >"$H/.bashrc"
(
  cd "$W" && git init -q -b main && git config core.autocrlf false
  printf '{\n  "name": "webapp",\n  "version": "1.0.0",\n  "scripts": { "dev": "node server.js" }\n}\n' >package.json
  printf 'console.log("listening on :3000")\n' >server.js
  printf '# webapp\n' >README.md
  git add . && git -c user.name=demo -c user.email=demo@example.com commit -qm init
  printf '// TODO: routes\n' >>server.js     # one modified file, one untracked
  printf 'notes\n' >notes.md
)

# as_user CMD...: run as the throwaway user, colours on
as_user() {
  env HOME="$H" USERPROFILE="$(cygpath -w "$H")" LOCALAPPDATA="$(cygpath -w "$LA")" \
      OMG_HOME="$H/.oh-my-gitbash" STARSHIP_CONFIG="$H/.oh-my-gitbash/starship.toml" \
      STARSHIP_CACHE="$DEMO/starship-cache" CLICOLOR_FORCE=1 COLUMNS=$COLS TERM=xterm-256color "$@"
}

# ---- asciicast writer ------------------------------------------------------------------
# cast_begin FILE THEME_DIR COLS ROWS; out DELAY TEXT; typed TEXT; prompt STATUS; lines DELAY < text
cast_begin() {
  CAST=$1 T=0
  perl -MJSON::PP -e '
    my ($cols, $rows, $scheme) = @ARGV;
    open my $f, "<", $scheme or die "$scheme: $!"; local $/; my $s = decode_json(<$f>);
    my @k = qw(black red green yellow blue purple cyan white);
    my @pal = (map({ $s->{$_} } @k), map({ $s->{"bright\u$_"} } @k));
    print JSON::PP->new->canonical->encode({ version => 2, width => $cols+0, height => $rows+0,
      theme => { fg => $s->{foreground}, bg => $s->{background}, palette => join(":", @pal) } }), "\n";
  ' "$3" "$4" "$2/wt-scheme.json" >"$CAST"
}
out() {   # out DELAY TEXT: TEXT appears DELAY seconds after the previous event
  T=$(awk -v t="$T" -v d="$1" 'BEGIN { printf "%.3f", t + d }')
  printf '%s' "$2" | perl -MJSON::PP -0777 -e '
    my $t = shift; my $s = <STDIN>; utf8::decode($s); $s =~ s/\r?\n/\r\n/g;
    print "[$t, \"o\", ", JSON::PP->new->allow_nonref->ascii->encode($s), "]\n"' "$T" >>"$CAST"
}
typed() {  # typed TEXT [noenter]: typed at a human pace
  local s=$1 i
  for ((i = 0; i < ${#s}; i++)); do out 0.06 "${s:i:1}"; done
  [ -n "${2:-}" ] || out 0.5 $'\n'
}
lines() { # lines DELAY: stdin appears line by line
  local l
  while IFS= read -r l || [ -n "$l" ]; do out "$1" "$l"$'\n'; done
}
prompt() {  # prompt [STATUS]: the real starship prompt for the current theme, in $W
  (cd "$W" && as_user env STARSHIP_SHELL= starship prompt --status="${1:-0}" --terminal-width="$COLS") |
    { p=$(cat); out 0.3 "$p"; }
}
run() {   # run CMD: type it, show its real output, then the next prompt
  typed "$1"
  local o st
  o=$(cd "$W" && as_user bash -c "$1" 2>&1); st=$?
  [ -n "$o" ] && printf '%s\n' "$o" | lines 0.025
  prompt $st
}
render() {  # render CAST GIF [extra agg args]
  local c=$1 g=$2; shift 2
  "$AGG" -q --font-dir "$(cygpath -w "$FONT_DIR")" --font-family "$FONT_FAMILY" --font-size 16 \
    --line-height 1.3 --idle-time-limit 2 --last-frame-duration "${LFD:-4}" "$@" "$(cygpath -w "$c")" "$(cygpath -w "$g")"
}

mkdir -p "$REPO/docs"
export PATH="$H/.oh-my-gitbash/src/bin:$PATH"     # `omg` as installed

# ---- demo: install, then switch themes ----------------------------------------------------
cast_begin "$DEMO/demo.cast" "$REPO/themes/soft-pills" "$COLS" "$ROWS"
out 0.5 '$ '
typed './install.sh --no-font'
(cd "$REPO" && as_user bash ./install.sh --no-font 2>&1) | lines 0.05
out 1.5 $'\e[2J\e[H'
(cd "$W" && as_user env STARSHIP_SHELL= starship prompt --terminal-width="$COLS") | { p=$(cat); out 0.3 "$p"; }
run 'omg theme list'
for t in pastel minimal soft-pills; do
  run "omg theme set $t"
  out 1.5 ''
done
run 'git status --short'
run 'cat missing.txt'
typed 'npm run dev' noenter
out 2 ''
render "$DEMO/demo.cast" "$REPO/docs/demo.gif" || exit 1
echo "wrote docs/demo.gif"

# ---- one still per theme -----------------------------------------------------------------
for t in $(cd "$REPO/themes" && ls -d */ | tr -d /); do
  as_user bash "$REPO/bin/omg" theme set "$t" >/dev/null 2>&1
  cast_begin "$DEMO/$t.cast" "$REPO/themes/$t" 72 12
  prompt 0
  run 'git status --short'
  run 'cat missing.txt'
  typed 'npm run dev' noenter
  LFD=1 render "$DEMO/$t.cast" "$REPO/themes/$t/screenshot.gif" --select 100% || exit 1
  echo "wrote themes/$t/screenshot.gif"
done
as_user bash "$REPO/bin/omg" theme set soft-pills >/dev/null 2>&1

#!/usr/bin/env bash
# scripts/demo.sh: plays the README demo (install, then switching themes) at a pace
# you can record.
#
# Recording on Windows 11, no extra tools:
#   1. Open Windows Terminal, size it to ~100x28, use the "Git Bash (oh-my-gitbash)"
#      profile, and `cd` to a small git repo.
#   2. Start recording: Snipping Tool (Win+Shift+S) > Record, select the terminal.
#   3. Run:  bash scripts/demo.sh            (or: bash scripts/demo.sh themes)
#   4. Stop recording and save the .mp4. Make a GIF with ffmpeg:
#        ffmpeg -i demo.mp4 -vf "fps=12,scale=900:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" docs/demo.gif
#
# "install" shows a --dry-run (safe to record on any machine); "themes" cycles themes.
set -u
part=${1:-all}

type_out() {   # type_out TEXT: print TEXT like someone typing it
  local s=$1 i
  printf '\e[1;35m❯\e[0m '
  for ((i = 0; i < ${#s}; i++)); do printf '%s' "${s:i:1}"; sleep 0.04; done
  sleep 0.4; printf '\n'
}
run() { type_out "$*"; eval "$*"; sleep "${PAUSE:-1.5}"; }

if [ "$part" = all ] || [ "$part" = install ]; then
  clear
  run 'curl -fsSL https://raw.githubusercontent.com/akadeepesh/oh-my-gitbash/main/install.sh | bash -s -- --dry-run | head -40'
fi
if [ "$part" = all ] || [ "$part" = themes ]; then
  clear
  orig=$(omg theme current)
  run 'omg theme list'
  # A script can't change its parent shell's prompt, so draw the new prompt ourselves
  # (exactly what the next real prompt shows: same starship, same config file).
  for t in minimal pastel soft-pills; do
    run "omg theme set $t"
    STARSHIP_SHELL= starship prompt --status=0 --terminal-width="${COLUMNS:-100}"
    sleep 2
  done
  omg theme set "$orig" >/dev/null
fi

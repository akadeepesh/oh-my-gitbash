#!/usr/bin/env zsh
# bench/pty.zsh: time one interactive shell session through a real pseudo-terminal.
#
# Usage: zsh -f bench/pty.zsh DIR N CMD...
#   Starts CMD in DIR inside a pty (zsh/zpty, ships with zsh, no extra deps), then
#   types `echo hello` key by key, runs it, then presses Enter on an empty line N times.
# Prints one line: FIRST_MS READY_MS PROMPT_MS KEY_MS
#   FIRST   time until the shell prints anything (with p10k instant prompt, this is
#           when you see the prompt)
#   READY   time until the line editor is ready for input
#   PROMPT  average time from Enter on an empty line until ready again
#   KEY     average time from a keypress until it's echoed (plugins' per-key work)
#
# "Ready" is a marker the shell under test prints when its prompt is fully drawn:
# OSC 9999 (ignored by terminals). The case's rc file sets it up: a zle-line-init
# hook in zsh, or a final PROMPT_COMMAND entry that appends it to PS1 in bash.
# Set OMG_PTY_DEBUG=FILE to log every chunk read, with a timestamp.
# A pty matters: with a pipe instead, zsh skips RPROMPT and ZLE (so plugins' keystroke
# work), and p10k's gitstatus refuses to start (`setopt monitor` needs a tty).
emulate -L zsh
zmodload zsh/zpty zsh/datetime || exit 2
local dir=$1 n=$2; shift 2
local mark=$'\e]9999;R\a' out t0 t1 t2 t3 i
local pat="*${(b)mark}"

# Real terminals answer bash's cursor-position query (ESC[6n) at once; without an
# answer bash waits ~1.7 s. read_until PATTERN: read, replying to any query on the way.
local dsr=$'\e[6n'
dbg() {   # OMG_PTY_DEBUG=FILE: log each chunk read, with a timestamp
  [[ -n ${OMG_PTY_DEBUG-} ]] || return 0
  printf '%8.1f %s %q\n' $(( (EPOCHREALTIME - t0) * 1000 )) "${1:-}" "$out" >>$OMG_PTY_DEBUG
}
read_until() {
  while :; do
    zpty -r omg out "*(${(b)dsr}|$1)" || return 1
    dbg
    [[ $out == *${(b)dsr} ]] || return 0
    zpty -w -n omg $'\e[1;1R'
  done
}

cd -q -- $dir || exit 2
t0=$EPOCHREALTIME
zpty -e omg "${(j: :)${(q)@}}"   # -e: terminal echo on, like a real one (readline copies it)
while :; do                                            # first output that isn't a query
  zpty -r omg out '?*' || exit 3                       # returns on the first byte
  dbg
  [[ $out == *${(b)dsr} ]] && { zpty -w -n omg $'\e[1;1R'; [[ $out == ${(b)dsr} ]] && continue; }
  break
done
t1=$EPOCHREALTIME
[[ $out == ${~pat}* ]] || read_until "${(b)mark}" || exit 3
t2=$EPOCHREALTIME

# Keystrokes: type a command one character at a time, waiting for each to be echoed.
local word='echo hello' ch tk0 tk1
tk0=$EPOCHREALTIME
for ch in ${(s::)word}; do
  zpty -w -n omg $ch
  zpty -r omg out "*${(b)ch}*" || exit 3
  dbg key
done
tk1=$EPOCHREALTIME
zpty -w -n omg $'
'                                  # Enter: run it
read_until "${(b)mark}" || exit 3

# Prompts: Enter on an empty line, N times (hooks + prompt redraw, no typing).
t2b=$EPOCHREALTIME
for (( i = 0; i < n; i++ )); do
  zpty -w -n omg $'
'
  read_until "${(b)mark}" || exit 3
done
t3=$EPOCHREALTIME
zpty -w omg exit
zpty -d omg
printf '%.1f %.1f %.1f %.1f\n' $(( (t1 - t0) * 1000 )) $(( (t2 - t0) * 1000 )) \
  $(( (t3 - t2b) * 1000 / n )) $(( (tk1 - tk0) * 1000 / ${#word} ))

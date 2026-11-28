# bench/starship-lean.bash: a minimal starship hook for bash (prototype for core/bashrc).
#
# Starship's own `starship init bash` runs, per prompt: `starship time` twice (in PS0
# and precmd), a `$(jobs -p)` subshell, and `starship prompt`. On Git Bash every fork
# is ~10 ms and every native exe ~25 ms, so that's ~100 ms before any module runs.
# This hook keeps it to one process per prompt:
#   - duration from $EPOCHREALTIME (bash 5 builtin), set in PS0 without a subshell
#   - job count from `jobs -p` written to a file (no fork)
#   - one `starship prompt` call
__omg_jobs_file="${TMPDIR:-/tmp}/omg-jobs.$$"
# PS0 is expanded right before a command runs; the arithmetic assigns the start time
# in the current shell and the ${x:0:0} wrapper makes the expansion print nothing.
PS0='${__omg_nil:$((__omg_t0=${EPOCHREALTIME/[.,]/}/1000,0)):0}'
__omg_precmd() {
  local st=$? ps="${PIPESTATUS[*]}" dur=0 n=0 j
  if [[ -n ${__omg_t0-} ]]; then
    dur=$(( ${EPOCHREALTIME/[.,]/}/1000 - __omg_t0 )); __omg_t0=
  fi
  jobs -p >"$__omg_jobs_file"
  while IFS= read -r j; do [[ $j ]] && ((n++)); done <"$__omg_jobs_file"
  PS1="$(starship prompt --terminal-width="$COLUMNS" --status="$st" --pipestatus="$ps" \
        --cmd-duration="$dur" --jobs="$n" --shlvl="$SHLVL")"
}
PROMPT_COMMAND=__omg_precmd
export STARSHIP_SHELL=bash STARSHIP_SESSION_KEY="$RANDOM$RANDOM$RANDOM"

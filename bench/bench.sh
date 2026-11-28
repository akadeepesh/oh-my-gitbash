#!/usr/bin/env bash
# bench/bench.sh: startup and per-prompt cost of bash and zsh setups in Git Bash.
#
# Every case runs in its own throwaway HOME (and ZDOTDIR) under $OMG_BENCH_DIR, with
# USERPROFILE and STARSHIP_CONFIG pinned too: starship and oh-my-posh are native Windows
# exes and find config through USERPROFILE, not $HOME. Real dotfiles are only *copied*,
# for the "current" case.
#
# Usage: bench/bench.sh PLUGIN_SRC [REPO_DIR...]
#   PLUGIN_SRC  folder with clones of zsh-autosuggestions, zsh-syntax-highlighting and,
#               optionally, ohmyzsh and powerlevel10k (cases needing a missing one are skipped)
#   REPO_DIR    git repos for the "prompt in a repo" columns
# Env: OMG_ZSH (zsh to use, default: zsh on PATH), OMG_ZSH_MODULE_PATH (its module dir,
#      when it doesn't live in /usr, e.g. oh-my-gitbash's own zsh),
#      OMG_HOME (an oh-my-gitbash install, for the b_omg/z_omg cases),
#      OMG_REAL_HOME (home to copy dotfiles from, default $HOME),
#      RUNS (startup runs, default 10), PRUNS (runs per repo, default 5),
#      N (prompts per run, default 10), CASES (default: all available)
set -u
here=$(cd "$(dirname "$0")" && pwd)

# POSIX paths only: "D:/x" (MSYS converts args passed through non-MSYS programs)
# breaks zsh plugins that locate their own files with ${0:A:h}.
SRC=$(cygpath -u "${1:?usage: bench.sh PLUGIN_SRC [REPO_DIR...]}"); shift
REPOS=(); for r in "$@"; do REPOS+=("$(cygpath -u "$r")"); done
RUNS=${RUNS:-10} PRUNS=${PRUNS:-5} N=${N:-10}
REAL_HOME=$(cygpath -u "${OMG_REAL_HOME:-$HOME}")   # whose dotfiles the "current" case copies
BENCH=$(cygpath -u "${OMG_BENCH_DIR:-${TMPDIR:-/tmp}/omg-bench}")
mkdir -p "$BENCH/empty"
ZSH_BIN=${OMG_ZSH:-$(command -v zsh 2>/dev/null)}
ZMP=${OMG_ZSH_MODULE_PATH:+$(cygpath -u "$OMG_ZSH_MODULE_PATH")}
OMGH=${OMG_HOME:+$(cygpath -u "$OMG_HOME")}
[ -n "$ZSH_BIN" ] && PATH="$(dirname "$ZSH_BIN"):$PATH"

# ---- ready markers (see pty.zsh) --------------------------------------------------
bash_mark='
__omg_mark() { [[ $PS1 == *"]9999;R"* ]] || PS1+=$'"'"'\[\e]9999;R\a\]'"'"'; }
PROMPT_COMMAND+=(__omg_mark)'
zsh_mark='
zmodload zsh/zle   # MSYS2 zsh loads zle lazily; add-zle-hook-widget silently fails without it
autoload -Uz add-zle-hook-widget
__omg_mark() { print -n $'"'"'\e]9999;R\a'"'"' >/dev/tty }
add-zle-hook-widget line-init __omg_mark'

# ---- zsh building blocks -----------------------------------------------------------
zsh_core='
HISTFILE=$ZDOTDIR/.zsh_history HISTSIZE=50000 SAVEHIST=50000
setopt share_history hist_ignore_all_dups
autoload -Uz compinit && compinit -C -d $ZDOTDIR/.zcompdump
source '"$SRC"'/zsh-autosuggestions/zsh-autosuggestions.zsh
source '"$SRC"'/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh'
p10k_head='
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi'
p10k_tail='
source '"$SRC"'/powerlevel10k/powerlevel10k.zsh-theme
source $ZDOTDIR/.p10k.zsh'
omz='
export ZSH='"$SRC"'/ohmyzsh DISABLE_AUTO_UPDATE=true ZSH_CUSTOM=$ZDOTDIR/omz-custom'

# ---- cases: label | shell | rc ------------------------------------------------------
declare -A label shell rc
add() { label[$1]=$2; shell[$1]=$3; rc[$1]=$4; }
# Git for Windows' /etc/bash.bashrc runs for every interactive bash, even with --rcfile,
# and sources git-prompt.sh: __git_ps1 is the default everywhere. "plain" overrides PS1.
add b_plain   "bash: plain (PS1='\$ ')"                      bash "PS1='\$ '"
add b_stock   "bash: Git for Windows default (__git_ps1)"    bash-login ''
add b_star    "bash: Starship (starship init bash)"          bash 'eval "$(starship init bash)"'
add b_lean    "bash: Starship, lean hook"                    bash ". $here/starship-lean.bash"
add b_omp     "bash: Oh My Posh (default theme)"             bash 'eval "$(oh-my-posh init bash)"'
add b_current "bash: current setup on this machine (copy)"   bash-login current
add z_plain   "zsh: plain (empty .zshrc)"                    zsh ''
add z_core    "zsh: core (compinit, autosuggest, syntax-hl)" zsh "$zsh_core"
add z_star    "zsh: core + Starship (starship init zsh)"     zsh "$zsh_core"'
eval "$(starship init zsh)"'
add z_lean    "zsh: core + Starship, no RPROMPT"             zsh "$zsh_core"'
eval "$(starship init zsh)"; RPROMPT='
add z_p10k    "zsh: core + Powerlevel10k (instant prompt)"   zsh "$p10k_head$zsh_core$p10k_tail"
add z_omp     "zsh: core + Oh My Posh (default theme)"       zsh "$zsh_core"'
eval "$(oh-my-posh init zsh)"'
add z_omz     "zsh: Oh My Zsh default (robbyrussell, git)"   zsh "$omz"'
ZSH_THEME=robbyrussell plugins=(git)
source $ZSH/oh-my-zsh.sh'
add z_omzp10k "zsh: Oh My Zsh + plugins + Powerlevel10k"     zsh "$p10k_head$omz"'
ZSH_THEME="" plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
source $ZSH/oh-my-zsh.sh'"$p10k_tail"

add b_omg     "bash: oh-my-gitbash lite mode (installed)" bash "OMG_NO_ZSH=1 OMG_HOME='$OMGH'; . '$OMGH/src/core/bashrc'"
add z_omg     "zsh: oh-my-gitbash (installed)"          zsh "OMG_HOME='$OMGH'; source '$OMGH/src/core/zshenv'; source '$OMGH/src/core/zshrc'"
add z_omgfull "zsh: oh-my-gitbash, big-repo mode off"   zsh "OMG_FAST_GIT=0 OMG_HOME='$OMGH'; source '$OMGH/src/core/zshenv'; source '$OMGH/src/core/zshrc'"

all="b_plain b_stock b_star b_lean b_omp b_current z_plain z_core z_star z_lean z_p10k z_omp z_omz z_omzp10k"
CASES=${CASES:-$all}
command -v oh-my-posh >/dev/null 2>&1 || CASES=$(printf '%s\n' $CASES | grep -v omp)
command -v zsh >/dev/null 2>&1 || CASES=$(printf '%s\n' $CASES | grep -v '^z_')

# ---- build each case's HOME --------------------------------------------------------
declare -A home cmd
for c in $CASES; do
  h="$BENCH/case-$c"
  rm -rf "$h" && mkdir -p "$h/.cache" "$h/.config"   # only our own bench dir
  : > "$h/.config/starship.toml"                     # empty = starship defaults
  home[$c]=$h
  case ${shell[$c]} in
    bash)
      printf '%s\n%s\n' "${rc[$c]}" "$bash_mark" > "$h/.bashrc"
      cmd[$c]="bash --noprofile --rcfile $h/.bashrc -i" ;;
    bash-login)
      if [[ ${rc[$c]} == current ]]; then
        for f in .bashrc .bash_profile .inputrc; do [ -f "$REAL_HOME/$f" ] && cp "$REAL_HOME/$f" "$h/"; done
        [ -f "$REAL_HOME/.config/starship.toml" ] && cp "$REAL_HOME/.config/starship.toml" "$h/.config/"
        printf '%s\n' "$bash_mark" >> "$h/.bashrc"
      else
        printf '%s\n' "$bash_mark" > "$h/.bash_profile"   # stock: /etc/profile does the rest
      fi
      cmd[$c]="bash --login -i" ;;
    zsh)
      printf '%s\n%s\n' "${rc[$c]}" "$zsh_mark" > "$h/.zshrc"
      # A zsh outside the Git folder (oh-my-gitbash's) needs its module and function
      # paths pointed at its own tree, like core/zshenv does; OMG_ZMP is set by session().
      printf '%s\n' 'if [[ -n $OMG_ZMP ]]; then' \
        '  module_path=($OMG_ZMP $module_path)' \
        '  fpath=(${fpath//#\/usr\/share\/zsh/${OMG_ZMP%/usr/lib/zsh/*}/usr/share/zsh})' \
        'fi' > "$h/.zshenv"
      cp "$SRC/powerlevel10k/config/p10k-lean.zsh" "$h/.p10k.zsh"
      mkdir -p "$h/omz-custom/plugins"
      cp -r "$SRC/zsh-autosuggestions" "$SRC/zsh-syntax-highlighting" "$h/omz-custom/plugins/"
      cmd[$c]="zsh -i" ;;
  esac
done

# session CASE DIR N: one timed pty session, prints "first ready prompt"
# MSYS=disable_pcon: with Cygwin's pseudo-console layer on, every shell start stalls
# ~1.7 s on a cursor-position query that zpty can't satisfy. Windows Terminal runs
# Git Bash in a real console (no Cygwin pty), so no pcon is the closer match anyway.
session() {
  local h=${home[$1]}
  rm -f "$h/.hist" "$h/.zsh_history"   # same (empty) history for every run
  env -u PS1 -u PROMPT_COMMAND HOME="$h" ZDOTDIR="$h" USERPROFILE="$(cygpath -w "$h")" HISTFILE="$h/.hist" \
      STARSHIP_CONFIG="$h/.config/starship.toml" STARSHIP_CACHE="$h/.cache/starship" \
      _ZO_DATA_DIR="$h/.cache/zoxide" TERM=xterm-256color CHERE_INVOKING=1 MSYS=disable_pcon \
      OMG_ZMP="$ZMP" timeout 60 "$ZSH_BIN" -f -c 'module_path=(${OMG_ZMP:+$OMG_ZMP} $module_path); source "$@"' x         "$here/pty.zsh" "$2" "$3" ${cmd[$1]}
}
col() { awk -v k="$1" '{print $k}' | sort -n | awk '{a[NR]=$1} END {printf "%.0f", (NR%2) ? a[(NR+1)/2] : (a[NR/2]+a[NR/2+1])/2}'; }

hdr="| setup | first paint ms | ready ms | keystroke ms | prompt ms: empty dir |"; sep="|---|---:|---:|---:|---:|"
for r in "${REPOS[@]}"; do
  hdr="$hdr prompt ms: $(basename "$r") ($(git -C "$r" ls-files | wc -l) files) |"; sep="$sep---:|"
done
echo "$hdr"; echo "$sep"
for c in $CASES; do
  session "$c" "$BENCH/empty" 2 >/dev/null              # warm-up: caches, compdump, gitstatusd
  for r in "${REPOS[@]}"; do session "$c" "$r" 2 >/dev/null; done
  e=$(for ((i = 0; i < RUNS; i++)); do session "$c" "$BENCH/empty" "$N"; done)
  line="| ${label[$c]} | $(col 1 <<<"$e") | $(col 2 <<<"$e") | $(col 4 <<<"$e") | $(col 3 <<<"$e") |"
  for r in "${REPOS[@]}"; do
    p=$(for ((i = 0; i < PRUNS; i++)); do session "$c" "$r" "$N"; done)
    line="$line $(col 3 <<<"$p") |"
  done
  echo "$line"
done

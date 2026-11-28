# Benchmark results

Machine: Windows 11 Pro (build 26300), 12 threads, NVMe SSD. Portable Git for Windows 2.56.1 (MSYS runtime 3.6.10, bash 5.3.15), zsh 5.9.2 (MSYS2 package, run from the user's home as oh-my-gitbash installs it), starship 1.27.0, Oh My Posh 33.4.1, Oh My Zsh and Powerlevel10k at their `master` of 2026-11-29. Date: 2026-11-29.

Reproduce: `bench/bench.sh PLUGIN_SRC REPO...` (see its header), or `omg bench` for the common cases on your machine.

## Results

| setup | first paint ms | ready ms | keystroke ms | prompt ms: empty folder | prompt ms: small repo (425 files) | prompt ms: vscode (21,887 files) |
|---|---:|---:|---:|---:|---:|---:|
| bash: plain (`PS1='$ '`) | 176 | 176 | 31 | 31 | 31 | 31 |
| bash: Git for Windows default (`__git_ps1`, login shell) | 278 | 279 | 31 | 91 | 143 | 149 |
| bash: Starship (`starship init bash`) | 472 | 473 | 31 | 84 | 183 | 507 |
| bash: Starship, lean hook (prototype) | 231 | 232 | 31 | 68 | 170 | 457 |
| bash: Oh My Posh (default theme) | 353 | 357 | 31 | 117 | 182 | 463 |
| **bash: oh-my-gitbash lite mode** | 237 | 238 | 31 | 76 | 172 | 110 |
| zsh: plain (empty `.zshrc`) | 66 | 68 | 14 | 1 | 1 | 1 |
| zsh: core (compinit, autosuggestions, syntax highlighting) | 106 | 115 | 26 | 16 | 16 | 16 |
| zsh: core + Starship (`starship init zsh`) | 154 | 201 | 25 | 73 | 141 | 374 |
| zsh: core + Starship, no `RPROMPT` | 165 | 198 | 25 | 49 | 116 | 365 |
| zsh: core + Powerlevel10k (instant prompt) | 69 | 260 | 28 | 44 | 47 | 177 |
| zsh: Oh My Zsh default (robbyrussell, git plugin) | 231 | 259 | 18 | 49 | 52 | 62 |
| zsh: Oh My Zsh + plugins + Powerlevel10k | 67 | 468 | 29 | 60 | 85 | 67 |
| **zsh: oh-my-gitbash** | 117 | 149 | 25 | 47 | 122 | 77 |
| zsh: oh-my-gitbash, big-repo mode off | 116 | 149 | 25 | 46 | 122 | 356 |


Repos: an empty folder, a small repo (425 files) and a shallow clone of `microsoft/vscode` (21,887 files).

## What the columns mean

- **first paint**: from starting the shell until it prints anything. With p10k's instant prompt that's when you *see* a prompt, even though you can't type yet.
- **ready**: until the line editor accepts input: what "the new tab is ready" feels like.
- **keystroke**: from a keypress until it's echoed, averaged over typing `echo hello`. Plugins (syntax highlighting, autosuggestions) do their work here.
- **prompt**: from <kbd>Enter</kbd> on an empty line until the next prompt is drawn and ready. That's all the per-prompt hooks plus the prompt itself. In a repo this includes git status.

## Method

`bench/pty.zsh` starts each shell in a real **pseudo-terminal** (zsh's `zsh/zpty` module), types into it, and waits for a marker the shell prints when its prompt is fully drawn (a `zle-line-init` hook in zsh; the end of `PS1` in bash). Each case runs in its own throwaway HOME, and `USERPROFILE` and `STARSHIP_CONFIG` are pinned too, because starship and Oh My Posh are native Windows programs that look up config via `USERPROFILE`, not `$HOME`. Startup: median of 7 runs after a warm-up. Prompts: median of 3 sessions × 6 prompts per repo.

Why a pty and not `time bash -i -c exit` or piping commands in (my first attempt):
- With stdin a pipe, zsh never draws `RPROMPT` and never starts its line editor, so plugin keystroke cost and starship's second process both vanish from the numbers.
- p10k's gitstatus refuses to start without a terminal (`setopt monitor`), so p10k can't be measured at all.
- `-c exit` measures "time to exit", not "time until the prompt is ready".

Things the harness has to work around (also useful if you script Git Bash yourself):
- **Cygwin's pseudo-console layer** makes every bash start wait ~1.7 s for a reply to a cursor-position query (`ESC[6n`) that a pty driver can't provide. Real terminals answer at once. The benchmark sets `MSYS=disable_pcon`, which is also the closer match to Windows Terminal (which runs Git Bash in a real console).
- `zpty` creates its terminal with **echo off** unless you pass `-e`, and readline copies that, so bash typed "blind" until fixed.
- **Floors:** in this harness bash costs ~31 ms per prompt or key and zsh ~16 ms per key, even with nothing configured: one and two ticks of Windows' 15.6 ms timer in Cygwin's polling. Compare setups by how much they add over `plain`.

Not measured: Oh My Posh on zsh (it takes over `zle-line-init`, so the ready marker never fires: n/a, not slow). The "current setup" case from Phase 0 (a personal `.bashrc` with starship, fzf and zoxide) hung in the vscode repo in one of its own prompt subshells, so it's not in the table.

## Unit costs on this machine

| operation | ms |
|---|---:|
| subshell fork `x=$(:)` | 9.0 |
| fork + exec an MSYS program (`/usr/bin/true`) | 14.6 |
| fork + exec a native program (`git --version`) | 27.6 |
| `starship --version` | 23.9 |
| `git status --porcelain`, 425-file repo | 35.8 |
| `starship prompt`, default config, empty folder | 24.3 |
| `starship prompt`, default config, 425-file repo | 100.4 (git_status 47, directory 28) |
| Git for Windows' `/etc/profile` (login shell) | ~165 |

## Findings

1. **Process count is the whole story.** `starship init bash` runs three starship processes per prompt; the lean hook runs one and starts in half the time (473 → 232 ms ready). In repos the gap shrinks, because one starship's `git status` dominates either way.
2. **zsh is cheaper than bash on Windows.** Plain zsh is ready in 68 ms against bash's 176 ms, and its per-key and per-prompt floor is 1–16 ms against bash's 31 ms. Autosuggestions, syntax highlighting and completion together cost ~50 ms of startup and ~10 ms per key.
3. **`RPROMPT` costs one process per prompt.** Removing it from `starship init zsh` saves ~24 ms on every prompt (73 → 49 ms). Our hook never starts it.
4. **Powerlevel10k is the fastest git prompt in mid-size repos** (47 ms vs our 122 ms in the 425-file repo) thanks to its `gitstatusd` daemon, and its instant prompt paints in ~69 ms. It's still 260 ms until you can type, and 468 ms with Oh My Zsh. Part of our 122 ms is the soft-pills theme's language pill: in a JavaScript repo starship runs `node --version` (~150 ms, in parallel with git).
5. **Oh My Zsh's default theme is cheap per prompt** (robbyrussell only shows the branch and a dirty mark) but adds ~145 ms to startup over core zsh.
6. **Big repos are where full `git status` hurts:** 356–507 ms per prompt in vscode for every starship and Oh My Posh setup. Big-repo mode gets oh-my-gitbash to 77 ms there (zsh) and 110 ms (bash) by showing the branch without status after the first slow prompt, and says so when it switches.
7. **A new Git Bash tab** (login bash, `/etc/profile`, then exec zsh) measures 376 ms until ready, under the 400 ms budget. About 165 ms of that is Git for Windows' own `/etc/profile`.


## Decision: the default stack

**zsh (MSYS2 package, run from the user's home) + core plugins (no framework) + starship through our own one-process hook, with big-repo mode.**

- **No Oh My Zsh.** It adds startup time for features we can load directly, and it isn't needed for the experience people want (autosuggestions, highlighting, completion, history, keys).
- **Starship over Powerlevel10k**, despite p10k's better numbers in big repos: starship themes work in bash *and* zsh (bash "lite mode" gets the same prompt), the project is actively developed, and a theme is one TOML file. Big-repo mode closes most of the gap where it matters: after the first slow prompt in a big repo, prompts there cost a branch lookup instead of `git status`.
- **Our hook, not `starship init`**: one process per prompt instead of three (bash) or two (zsh).
- **Budget** (enforced by `tests/run.sh`): a new Git Bash tab (login bash, then zsh) ready to type in under **400 ms** on this machine. About 165 ms of that is Git's own `/etc/profile`, which runs before any of our code.

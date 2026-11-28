# Benchmark results

Machine: Windows 11 Pro (26300), 12 threads, Git for Windows 2.56.0 (`D:\Programs\Git`, ucrt64), bash 5.3.15, starship 1.27.0.
Date: 2026-11-29. Status: **bash half done; zsh half pending (needs sandbox).**

Method (`bench/bash.sh`, `bench/lib.sh`):
- **Startup:** `bash -i -c exit`, median of 10 runs after one warm-up. Login (`--login`) cases include `/etc/profile`, which is what Windows Terminal and mintty run.
- **Per prompt:** feed 30 × `true` to an interactive shell over a pipe (it still runs hooks and expands PS1), subtract the same shell fed nothing, divide by 30. Median of 5.
- Every case runs in its own throwaway HOME. `USERPROFILE` and `STARSHIP_CONFIG` are pinned too: starship is a native exe and reads `USERPROFILE`, not `$HOME`.
- "repo" = `D:\Projects\AnimatedShorts` (425 files, small). **Large-repo column still to do.**

## bash

| bash setup | startup ms | prompt ms (empty dir) | prompt ms (small repo) |
|---|---:|---:|---:|
| plain bash (`--norc`) | 34 | 0.9 | 1.0 |
| Git for Windows default (`/etc/profile` + `__git_ps1`) | 199 | 49.7 | 89.2 |
| bash + Starship, `starship init bash`, default config | 258 | 99.7 | 174.7 |
| bash + Starship, **lean hook** (`bench/starship-lean.bash`) | 113 | 32.8 | 109.8 |
| current setup on this machine (starship + fzf + zoxide, login) | 585 | 126.2 | 216.8 |

Oh My Posh: not installed, not measured yet.

## Unit costs on this machine

| operation | ms |
|---|---:|
| subshell fork `x=$(:)` | 9.0 |
| fork + exec an MSYS exe (`/usr/bin/true`) | 14.6 |
| fork + exec a native exe (`git --version`) | 27.6 |
| fork + exec `starship --version` | 23.9 |
| `git status --porcelain` (small repo) | 35.8 |
| `starship prompt`, default config, empty dir | 24.3 |
| `starship prompt`, default config, small repo | 100.4 (git_status 47, directory 28) |

## Why it's slow

- **Process count is the cost, not the work.** Cygwin/MSYS emulates `fork()` on Windows, so every `$(...)` costs ~9 ms and every exe costs ~15–28 ms before it does anything.
- **`starship init bash` starts three starship processes per prompt** (`starship time` in PS0, `starship time` in precmd, `starship prompt`), plus a `$(jobs -p)` subshell. That's ~70 ms of overhead before any module runs. Bash 5 has `$EPOCHREALTIME`, so the timing calls aren't needed: the lean hook keeps it to one process per prompt and is ~3× faster in an empty dir.
- **`__git_ps1` forks git several times per prompt** in a repo, which is why the stock prompt doubles from 50 to 89 ms there.
- **Startup is dominated by `/etc/profile` (~165 ms) and `eval "$(tool init)"` (~25–40 ms each).** The current setup evals starship, fzf and zoxide on every start. Caching those init scripts to files (regenerate when the exe changes) removes those forks.

## zsh

Pending: plain zsh, zsh + Starship, zsh + Powerlevel10k (instant prompt), zsh with and without Oh My Zsh.

# Contributing

Thanks for helping. A few rules keep this tool safe to run on other people's machines.

## Ground rules

- **Never overwrite a user's file.** All changes to dotfiles go through `omg_block_set` (marked blocks) and all writes through `omg_write`, which backs up, honours `--dry-run`, and skips unchanged files. Windows Terminal settings are only edited through `lib/wt.pl`.
- **Every change must be undoable.** If you add a file or setting, `omg uninstall` must remove it, and the uninstall test must still give byte-identical files.
- **No new dependencies.** Scripts may use what ships with Git for Windows (bash, coreutils, sed, awk, perl, curl, git, tar) and Windows itself (`tar.exe`, `reg.exe`). Anything else needs an issue first.
- **Measure speed changes.** Startup and prompt time are the point of this project. Run the benchmark before and after (see below), and include the numbers in your PR.

## Layout

```
install.sh        bootstrap: downloads the repo (or uses a checkout), runs `omg install`
bin/omg           the CLI
core/             what users' shells actually run (zshrc, zshenv, bashrc, inputrc)
lib/              installer pieces: detect, backup, zsh-install, tools, font, theme, mintty, wt
themes/<name>/    starship.toml, wt-scheme.json, minttyrc, theme.conf
bench/            pty-based benchmark (bench.sh drives shells through bench/pty.zsh)
tests/            end-to-end tests against a sandbox
```

## Running the tests

The tests install into a fake HOME (with a space in its name) and refuse to run inside a real home folder. Run them from a Git Bash whose Git you're willing to test against, ideally a **Portable Git** copy, so a bug can't touch your real install:

```bash
OMG_TEST_DIR=/d/tmp/omg-test tests/run.sh            # all tests
OMG_TEST_DIR=/d/tmp/omg-test ONLY=install tests/run.sh
```

Optional, for offline or repeatable runs: `OMG_ZSH_PKG=<path to the pinned zsh .pkg.tar.zst>`, `OMG_PLUGIN_SRC=<folder with clones of the plugins>`.

To get a Git Bash running a Portable Git with a clean PATH, start its `usr\bin\bash.exe` from PowerShell with `PATH` set to that Git's `usr\bin` and `ucrt64\bin` (or `mingw64\bin`) plus `C:\Windows\System32`. Starting it from another Git Bash makes MSYS translate PATH back to the *other* Git.

## Benchmarking

```bash
omg bench                 # quick: common setups vs yours
bench/bench.sh PLUGIN_SRC [REPO...]   # full: see the header of bench/bench.sh
```

How it measures, and why a pseudo-terminal: see [bench/RESULTS.md](bench/RESULTS.md).

## Adding a theme

1. Copy `themes/minimal` to `themes/<name>`.
2. Edit `starship.toml`. Keep `command_timeout`/`scan_timeout`, and only list modules you show in `format` (unlisted modules don't run; that's free speed). Don't use `right_format`: our prompt hook doesn't draw a right prompt (it would cost a second starship process on every prompt).
3. `wt-scheme.json`: its `"name"` must be unique; start it with `oh-my-gitbash `.
4. `theme.conf`: `description=`, `nerd_font=yes|no`, `swatch=` (hex colours shown by `omg theme list`).
5. Check it loads: `STARSHIP_CONFIG=themes/<name>/starship.toml starship prompt` should print no warnings (the tests do this for every theme).
6. Screenshot: `scripts/record.sh` (see its header for what it needs) writes `themes/<name>/screenshot.gif` from real output; add it to the Themes section of README.md.

## Bumping pinned versions

zsh, plugins, starship and the font are pinned by hash in `lib/zsh-install.sh`, `lib/tools.sh` and `lib/font.sh`. For zsh, also verify the new package's MSYS2 signature (`gpg --verify` against the MSYS2 keyring) before updating the hash.

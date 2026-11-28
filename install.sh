#!/usr/bin/env bash
# install.sh: zsh + themes for Git Bash, in one command.
#
#   curl -fsSL https://raw.githubusercontent.com/akadeepesh/oh-my-gitbash/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- --dry-run          # see every change first
#   curl -fsSL .../install.sh | bash -s -- --shell bash --theme minimal
#
# Options (passed to `omg install`): --shell zsh|bash  --theme NAME  --no-font  --no-wt
#                                    --dry-run  --yes
# What it touches, and how to undo it: see README.md, "Is this safe?".
#
# The whole script is one function called on the last line, so a partial download
# (curl cut off mid-way) runs nothing.

main() {
  set -u
  local repo=${OMG_REPO:-https://github.com/akadeepesh/oh-my-gitbash}
  local ref=${OMG_REF:-main}
  local home=${OMG_HOME:-$HOME/.oh-my-gitbash}

  case "$(uname -s)" in
    MINGW*|MSYS*) ;;
    *) echo "oh-my-gitbash is for Git Bash on Windows (this is $(uname -s))." >&2; return 1 ;;
  esac
  [ -n "${BASH_VERSINFO:-}" ] && [ "${BASH_VERSINFO[0]}" -ge 5 ] ||
    { echo "Needs bash 5 or newer (Git for Windows 2.30+). Please update Git for Windows." >&2; return 1; }

  # Running from a checkout? Use it as is.
  local here='' tmp=''
  if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/bin/omg" ]; then
    here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  fi

  if [ -z "$here" ]; then
    tmp=$(mktemp -d) || return 1
    echo "==> Downloading oh-my-gitbash ($ref) from $repo"
    if ! curl -fsSL "$repo/archive/$ref.tar.gz" | tar -xzf - -C "$tmp" --strip-components=1; then
      echo "Download failed." >&2; rm -rf "$tmp"; return 1
    fi
    here=$tmp
  fi

  OMG_HOME=$home "$here/bin/omg" install "$@"
  local rc=$?
  [ -n "$tmp" ] && rm -rf "$tmp"     # our download; the install copied what it needs
  # remember where updates come from
  if [ $rc = 0 ] && [ -f "$home/config" ] && ! grep -q '^source=' "$home/config"; then
    printf 'source=%s\n' "$repo" >>"$home/config"
  fi
  return $rc
}

main "$@"

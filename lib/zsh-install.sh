# lib/zsh-install.sh: install zsh from the official MSYS2 package. No admin needed.
#
# Where it goes: $OMG_HOME/zsh/usr/{bin,lib,share}, not into the Git folder.
# Why that works: zsh.exe is an MSYS program. Started from Git Bash, Windows finds Git's
# msys-2.0.dll on PATH and zsh runs on Git's runtime, with Git's / as its /. The only
# things that point at /usr are zsh's module_path and fpath, which core/zshenv points
# at our folder instead. A Git for Windows update can't delete it, and uninstall is
# removing one folder.
#
# Verification: the package file is pinned by sha256 (below). MSYS2 also signs packages;
# the hash pins the exact signed file we verified with MSYS2's key when we bumped it.

OMG_ZSH_PKG_NAME=zsh-5.9.2-1-x86_64.pkg.tar.zst
OMG_ZSH_PKG_URL=https://repo.msys2.org/msys/x86_64/$OMG_ZSH_PKG_NAME
OMG_ZSH_PKG_SHA256=9a134200a152d90a0f1820d6aa74c3369d8539c068b523852549d74b16739fa8
OMG_ZSH_DIR=$OMG_HOME/zsh

# omg_unzstd_tar ARCHIVE DEST [MEMBERS...]: extract a .tar.zst (Git ships no zstd).
# Windows 10 (1803+) and 11 have bsdtar at System32\tar.exe; recent builds include zstd.
omg_unzstd_tar() {
  local a=$1 d=$2; shift 2
  local wtar
  wtar="$(posix "${WINDIR:-C:/Windows}")/System32/tar.exe"
  if [ -x "$wtar" ] && "$wtar" --version 2>/dev/null | grep -q zstd; then
    "$wtar" -xf "$(cygpath -w "$a")" -C "$(cygpath -w "$d")" "$@" && return 0
  fi
  if command -v zstd >/dev/null 2>&1; then
    zstd -dc "$a" | tar -xf - -C "$d" "$@" && return 0
  fi
  local py
  for py in python3 python py; do
    command -v $py >/dev/null 2>&1 || continue
    $py -I -c 'import sys
try:
    from compression import zstd; data = zstd.decompress(open(sys.argv[1], "rb").read())
except ImportError:
    import zstandard; data = zstandard.ZstdDecompressor().decompressobj().decompress(open(sys.argv[1], "rb").read())
sys.stdout.buffer.write(data)' "$a" 2>/dev/null | tar -xf - -C "$d" "$@" && return 0
  done
  err "can't unpack $a: need Windows' tar.exe with zstd (Windows 11), zstd, or Python 3.14+"
  return 1
}

# omg_zsh_ok [ZSH]: does this zsh start and load its modules?
omg_zsh_ok() {
  local z=${1:-$OMG_ZSH_DIR/usr/bin/zsh.exe}
  [ -x "$z" ] || return 1
  # path passed as an argument, not pasted into the script: HOME may contain spaces
  "$z" -fc 'module_path=("$1/usr/lib/zsh/$ZSH_VERSION" $module_path)
    zmodload zsh/zle zsh/datetime zsh/complist zsh/parameter' zsh "$OMG_ZSH_DIR" </dev/null >/dev/null 2>&1
}

omg_zsh_install() {
  if omg_zsh_ok; then ok "zsh already installed ($("$OMG_ZSH_DIR/usr/bin/zsh.exe" --version | cut -d' ' -f1-2))"; return 0; fi
  info "Installing zsh (MSYS2 package, ~2.3 MB download, ~9 MB on disk) into $OMG_ZSH_DIR"
  local pkg=${OMG_ZSH_PKG:+$(posix "$OMG_ZSH_PKG")}; pkg=${pkg:-$OMG_HOME/cache/$OMG_ZSH_PKG_NAME}
  if [ -n "${OMG_ZSH_PKG:-}" ]; then
    [ "$(sha256 "$pkg")" = "$OMG_ZSH_PKG_SHA256" ] || die "OMG_ZSH_PKG=$pkg doesn't match the pinned sha256"
  elif [ ! -f "$pkg" ] || [ "$(sha256 "$pkg")" != "$OMG_ZSH_PKG_SHA256" ]; then
    omg_download "$OMG_ZSH_PKG_URL" "$pkg" "$OMG_ZSH_PKG_SHA256" || die "zsh download failed"
  fi
  if dry; then say "    would unpack $OMG_ZSH_PKG_NAME into $OMG_ZSH_DIR"; return 0; fi
  local tmp="$OMG_ZSH_DIR.new"
  rm -rf "$tmp" && mkdir -p "$tmp"          # our own staging dir
  omg_unzstd_tar "$pkg" "$tmp" usr || { rm -rf "$tmp"; die "couldn't unpack zsh"; }
  rm -rf "$OMG_ZSH_DIR" && mv "$tmp" "$OMG_ZSH_DIR"
  omg_zsh_ok || die "zsh unpacked but doesn't run on this Git's MSYS runtime ($OMG_MSYS_RUNTIME)"
  ok "zsh $("$OMG_ZSH_DIR/usr/bin/zsh.exe" --version | cut -d' ' -f2) installed"
}

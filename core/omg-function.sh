# core/omg-function.sh: `omg` as a shell function (bash and zsh), so that
# `omg theme preview NAME` can change the *current* shell, which a script can't.
omg() {
  if [ "${1-}" = theme ] && [ "${2-}" = preview ]; then
    local d="$OMG_SRC/themes/${3-}"
    if [ -z "${3-}" ] || [ ! -f "$d/starship.toml" ]; then
      command omg theme list; return 1
    fi
    export STARSHIP_CONFIG="$d/starship.toml"
    printf 'Previewing %s in this shell only. Keep it: omg theme set %s\n' "$3" "$3"
    return 0
  fi
  command omg "$@"
}

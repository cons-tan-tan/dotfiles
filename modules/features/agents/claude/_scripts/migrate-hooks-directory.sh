set -euo pipefail

: "${CLAUDE_HOME:?}"
: "${DOTFILES_DIR:?}"

legacy_hooks="$CLAUDE_HOME/hooks"

if [[ ! -L $legacy_hooks ]]; then
  exit 0
fi

normalized_target="$(realpath -m "$legacy_hooks")"
normalized_legacy_target="$(realpath -m "$DOTFILES_DIR/claude/hooks")"
old_generation_hooks=
generation_link="${OLD_GEN_PATH:-}/home-files/.claude/hooks"
if [[ -n ${OLD_GEN_PATH:-} && (-e $generation_link || -L $generation_link) ]]; then
  old_generation_hooks="$(realpath -m "$generation_link")"
fi

if [[ $normalized_target == "$normalized_legacy_target" ]] ||
  [[ -n $old_generation_hooks && $normalized_target == "$old_generation_hooks" ]]; then
  rm -- "$legacy_hooks"
fi

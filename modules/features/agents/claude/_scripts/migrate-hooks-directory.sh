set -euo pipefail
# Keep NUL-delimited paths in this shell and propagate realpath failures.
shopt -s lastpipe

: "${CLAUDE_HOME:?}"
: "${DOTFILES_DIR:?}"

legacy_hooks="$CLAUDE_HOME/hooks"

if [[ ! -L $legacy_hooks ]]; then
  exit 0
fi

realpath -mz -- "$legacy_hooks" | IFS= read -r -d '' normalized_target
realpath -mz -- "$DOTFILES_DIR/claude/hooks" | IFS= read -r -d '' normalized_legacy_target
old_generation_hooks=
generation_link="${OLD_GEN_PATH:-}/home-files/.claude/hooks"
if [[ -n ${OLD_GEN_PATH:-} && (-e $generation_link || -L $generation_link) ]]; then
  realpath -mz -- "$generation_link" | IFS= read -r -d '' old_generation_hooks
fi

if [[ $normalized_target == "$normalized_legacy_target" ]] ||
  [[ -n $old_generation_hooks && $normalized_target == "$old_generation_hooks" ]]; then
  rm -- "$legacy_hooks"
fi

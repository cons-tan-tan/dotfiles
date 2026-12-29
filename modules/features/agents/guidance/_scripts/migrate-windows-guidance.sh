set -euo pipefail

# Windows used to get a separate CLAUDE.md. Its content now lives in rules/AGENTS.md.
[[ -n ${OLD_GEN_PATH:-} ]] || exit 0
previous="$OLD_GEN_PATH/home-files/.claude/CLAUDE.md"
claude_dir="${WINDOWS_HOME:?}/.claude"
legacy="$claude_dir/CLAUDE.md"
backup="$legacy.hm-backup"

if [[ -f $previous && ! -L $WINDOWS_HOME && ! -L $claude_dir &&
  ! -L $legacy && -f $legacy && ! -e $backup && ! -L $backup ]] &&
  cmp -s -- "$previous" "$legacy"; then
  mv -nT -- "$legacy" "$backup"
fi

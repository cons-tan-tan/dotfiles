export PATH="$NODE_BIN:$PATH"

claude_args=(--effort xhigh)
if [ "${HERDR_ENV:-}" = "1" ]; then
  claude_args+=(--plugin-dir "$HERDR_PLUGIN")
fi

exec -a "$0" "$CLAUDE_BASE" "${claude_args[@]}" "$@"

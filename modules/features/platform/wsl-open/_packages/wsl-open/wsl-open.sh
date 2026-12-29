: "${WSL_OPEN_REALPATH_BIN:?WSL_OPEN_REALPATH_BIN must be set}"
: "${WSL_OPEN_WSLPATH_BIN:?WSL_OPEN_WSLPATH_BIN must be set}"
: "${WSL_OPEN_HANDLER_BIN:?WSL_OPEN_HANDLER_BIN must be set}"

if [[ $# -ne 1 ]]; then
  echo "Usage: wsl-open URL_OR_PATH" >&2
  exit 1
fi

if [[ ! -x $WSL_OPEN_HANDLER_BIN ]]; then
  echo "wsl-open: cannot execute Windows handler: $WSL_OPEN_HANDLER_BIN" >&2
  exit 1
fi

capture_target() {
  local result
  # A final dot keeps command substitution from stripping newlines in the path.
  result=$("$@" && printf .)
  result=${result%.}
  target=${result%$'\n'}
}

target=$1
case "$target" in
*://* | mailto:*) ;;
*)
  capture_target "$WSL_OPEN_REALPATH_BIN" -- "$target"
  capture_target "$WSL_OPEN_WSLPATH_BIN" -w "$target"
  ;;
esac

exec "$WSL_OPEN_HANDLER_BIN" url.dll,FileProtocolHandler "$target"

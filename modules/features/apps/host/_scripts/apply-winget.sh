#!/usr/bin/env bash
set -euo pipefail

: "${APPLY_WINGET_WINDOWS_HOMEDIR:?APPLY_WINGET_WINDOWS_HOMEDIR must be set}"

WIN_CONFIG="${APPLY_WINGET_WINDOWS_HOMEDIR}/.config/dev.winget"
if [ ! -f "$WIN_CONFIG" ]; then
  echo "apply-winget: $WIN_CONFIG not found. Run 'nix run .#switch' first." >&2
  exit 1
fi

if ! WINGET_BIN=$(command -v winget.exe); then
  echo "apply-winget: winget.exe not found in PATH. Ensure WSL interop is enabled." >&2
  exit 1
fi

if ! WIN_CONFIG_PATH=$(wslpath -w "$WIN_CONFIG"); then
  echo "apply-winget: failed to convert $WIN_CONFIG to a Windows path" >&2
  exit 1
fi
if [ -z "$WIN_CONFIG_PATH" ]; then
  echo "apply-winget: wslpath returned an empty Windows path for $WIN_CONFIG" >&2
  exit 1
fi

exec "$WINGET_BIN" configure \
  --accept-configuration-agreements \
  -f "$WIN_CONFIG_PATH" "$@"

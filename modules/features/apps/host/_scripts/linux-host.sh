#!/usr/bin/env bash
set -euo pipefail

: "${HOST_ACTION:?}"

# WSL_DISTRO_NAME can be absent in non-login sessions.
if [[ -n ${WSL_DISTRO_NAME:-} || -d ${WSL_RUNTIME_DIR:-/run/WSL} ]]; then
  if [[ -e ${NIXOS_MARKER_PATH:-/etc/NIXOS} ]]; then
    exec nh os "$HOST_ACTION" ".#${NIXOS_TARGET:?}" "$@"
  fi

  target=${HM_TARGET_WSL:?}
  # Only the plain bootstrap switch installs the distro's system timers.
  # Passing nh flags (including --dry and --help) must not change them.
  if [[ $HOST_ACTION == switch && $# == 0 ]]; then
    echo "Installing system-level Nix cleanup timer"
    sudo "${NH_CLEANUP_SYSTEMD_INSTALLER:?}"
  fi
else
  target=${HM_TARGET_LINUX:?}
fi

exec nh home "$HOST_ACTION" ".#$target" "$@"

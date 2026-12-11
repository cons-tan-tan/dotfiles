usage='Usage: wsl-compact [--apply]
Show the current WSL distribution and VHDX size.
--apply stops this distribution and compacts its disk in a separate Windows window.'
case "$#:${1:-}" in
0:) mode=Preview ;;
1:--apply) mode=Launch ;;
1:--help | 1:-h)
  echo "$usage"
  exit 0
  ;;
*)
  echo "$usage" >&2
  exit 2
  ;;
esac

# Resolve the actual root even in sessions without WSL_DISTRO_NAME.
root=$(wslpath -w /)
if [[ $root =~ ^\\\\(wsl\.localhost|wsl\$)\\([^\\]+)\\?$ ]]; then
  distro=${BASH_REMATCH[2]}
else
  echo "wsl-compact: could not identify the WSL distribution from $root" >&2
  exit 1
fi

windows_script=$(wslpath -w "${script:?Windows companion script path required}")
exec pwsh.exe -NoLogo -NoProfile -File "$windows_script" -Distribution "$distro" -Mode "$mode"

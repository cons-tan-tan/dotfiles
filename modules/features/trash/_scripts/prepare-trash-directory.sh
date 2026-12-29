set -euo pipefail

: "${TRASH_DIRECTORY:?}"

directories=("$TRASH_DIRECTORY" "$TRASH_DIRECTORY/files" "$TRASH_DIRECTORY/info")
for directory in "${directories[@]}"; do
  if [[ -L $directory || (-e $directory && ! -d $directory) ]]; then
    printf 'prepare-trash-directory: refusing symlink or non-directory at %s\n' "$directory" >&2
    exit 1
  fi
done

umask 077
mkdir -p -- "${directories[@]}"
# GNU chmod needs the extra zero to clear inherited setgid on directories.
chmod -- 00700 "${directories[@]}"

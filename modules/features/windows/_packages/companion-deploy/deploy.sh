set -euo pipefail
# Keep the deployment and its cleanup traps in this shell while checking jq failures.
shopt -s lastpipe

manifest=${1:?usage: windows-companion-deploy MANIFEST}
root_prefix=${WINDOWS_COMPANION_DEPLOY_ROOT_PREFIX:?missing deployment root prefix}
mv_bin=${WINDOWS_COMPANION_DEPLOY_MV_BIN:?missing mv executable}
rsync_bin=${WINDOWS_COMPANION_DEPLOY_RSYNC_BIN:?missing rsync executable}
jq -se --raw-output0 'select(length == 1) | .[0].root | strings' "$manifest" |
  IFS= read -r -d '' root
username=${root#"$root_prefix"/}

if [[ $root == "$username" || -z $username || $username == */* || $username == . || $username == .. ]]; then
  echo "windows-companion-deploy: Windows home must be one user below $root_prefix: $root" >&2
  exit 1
fi

validate_root() {
  if [[ ! -d $root || -L $root || $(realpath -e -- "$root") != "$root" ]]; then
    echo "windows-companion-deploy: unsafe or missing Windows home: $root" >&2
    return 1
  fi
}

validate_relative() {
  local value=$1
  if [[ -z $value || $value == /* || $value == */ || $value == *//* || "/$value/" == *"/./"* || "/$value/" == *"/../"* || $value == *$'\n'* || $value == *$'\t'* ]]; then
    echo "windows-companion-deploy: unsafe relative path: $value" >&2
    return 1
  fi
}

remove_tree() {
  local path=$1
  if [[ -e $path ]]; then
    chmod -R u+w -- "$path" 2>/dev/null || true
    rm -rf -- "$path"
  fi
}

cleanup_active_stage() {
  local status=$?
  local restored=1
  trap - EXIT HUP INT TERM

  if [[ -n $rollback_target ]]; then
    if [[ -z $backup ]]; then
      remove_tree "$rollback_target"
    elif [[ -d $backup/original ]]; then
      if ! chmod -R u+w -- "$rollback_target" || ! "$rsync_bin" -ac --delete -- "$backup/original/" "$rollback_target/"; then
        echo "windows-companion-deploy: rollback failed; recovery snapshot kept at $backup/original" >&2
        restored=0
        status=1
      fi
    fi
  fi
  remove_tree "$stage"
  if ((restored)); then
    remove_tree "$backup"
  fi
  exit "$status"
}

arm_stage_cleanup() {
  backup=
  rollback_target=
  trap cleanup_active_stage EXIT
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 143' TERM
}

disarm_stage_cleanup() {
  trap - EXIT HUP INT TERM
}

ensure_directory() {
  local relative=$1
  local current=$root
  local component
  local -a components
  validate_relative "$relative"
  IFS=/ read -r -a components <<<"$relative"
  for component in "${components[@]}"; do
    if [[ -z $component || $component == . || $component == .. ]]; then
      echo "windows-companion-deploy: unsafe path component: $relative" >&2
      return 1
    fi
    current="$current/$component"
    if [[ -L $current ]]; then
      echo "windows-companion-deploy: destination traverses a symlink: $current" >&2
      return 1
    elif [[ -d $current ]]; then
      continue
    elif [[ -e $current ]]; then
      echo "windows-companion-deploy: destination component is not a directory: $current" >&2
      return 1
    fi
    mkdir -- "$current"
  done
}

ensure_parent() {
  local relative=$1
  validate_relative "$relative"
  if [[ $relative == */* ]]; then
    ensure_directory "${relative%/*}"
  fi
}

validate_file_destination() {
  local target=$1
  ensure_parent "${target#"$root"/}"
  if [[ -L $target || -d $target ]]; then
    echo "windows-companion-deploy: unsafe file destination: $target" >&2
    return 1
  fi
}

validate_tree_destination() {
  local target=$1
  ensure_parent "${target#"$root"/}"
  if [[ -L $target || (-e $target && ! -d $target) ]]; then
    echo "windows-companion-deploy: unsafe tree destination: $target" >&2
    return 1
  fi
}

validate_root
jq --raw-output0 '.directories[] | strings' "$manifest" |
  while IFS= read -r -d '' relative; do
    ensure_directory "$relative"
  done

# Check every destination before publishing the first file.
jq --raw-output0 '.files[] | .destination // ""' "$manifest" |
  while IFS= read -r -d '' destination; do
    validate_file_destination "$root/$destination"
  done

validate_root
jq --raw-output0 '.files[] | (.source // ""), (.destination // ""), (.mode // "0644")' "$manifest" |
  while IFS= read -r -d '' source; do
    IFS= read -r -d '' destination
    IFS= read -r -d '' mode
    target="$root/$destination"
    validate_file_destination "$target"
    stage=$(mktemp "${target%/*}/.deploy-file.XXXXXX")
    arm_stage_cleanup
    if ! install -m "$mode" -- "$source" "$stage"; then
      exit 1
    fi
    # Windows may deny replacement of an open file even when it is unchanged.
    metadata_format='%f %u %g %h'
    if [[ ! -L $target && -f $target ]] &&
      target_metadata=$(stat -c "$metadata_format" -- "$target" 2>/dev/null) &&
      stage_metadata=$(stat -c "$metadata_format" -- "$stage" 2>/dev/null) &&
      [[ $target_metadata == "$stage_metadata" ]] &&
      cmp -s -- "$stage" "$target"; then
      rm -f -- "$stage"
    else
      "$mv_bin" -f -T -- "$stage" "$target"
    fi
    disarm_stage_cleanup
  done

jq -c '.trees[]' "$manifest" | while IFS= read -r tree; do
  jq --raw-output0 '
    (.source // ""), (.destination // ""), ((.excludes // [])[] | "--exclude=" + .)
  ' <<<"$tree" | {
    IFS= read -r -d '' source
    IFS= read -r -d '' destination
    mapfile -d '' -t excludes
  }
  : "${source:?missing tree source}"
  target="$root/$destination"
  validate_tree_destination "$target"
  tree_options=(-aL --chmod=u+w --delete --delete-excluded "${excludes[@]}")
  if [[ -d $target ]]; then
    # Compare the staged view, including dereferenced links and writable modes.
    if ! changes=$("$rsync_bin" --dry-run --checksum --itemize-changes --out-format=%i \
      "${tree_options[@]}" -- "$source/" "$target/"); then
      exit 1
    fi
    [[ -n $changes ]] || continue
    validate_root
    validate_tree_destination "$target"
  fi
  staging_prefix="${target%/*}/.${target##*/}"
  stage=$(mktemp -d "$staging_prefix.new.XXXXXX")
  arm_stage_cleanup
  if ! "$rsync_bin" "${tree_options[@]}" -- "$source/" "$stage/"; then
    exit 1
  fi
  if [[ -e $target ]]; then
    backup=$(mktemp -d "$staging_prefix.backup.XXXXXX")
    mkdir -- "$backup/original"
    if ! "$rsync_bin" -a --delete -- "$target/" "$backup/original/"; then
      exit 1
    fi
  else
    mkdir -- "$target"
  fi
  rollback_target=$target

  # DrvFS rejects renameat2 flags, so publish complete files with ordinary
  # same-directory renames and restore the snapshot on failure or signals.
  # --delay-updates would exclude .~tmp~ from both publication and rollback.
  if ! chmod -R u+w -- "$target" || ! "$rsync_bin" -aLc --chmod=u+w --delete-delay -- "$stage/" "$target/"; then
    exit 1
  fi
  rollback_target=
  remove_tree "$stage"
  remove_tree "$backup"
  disarm_stage_cleanup
done

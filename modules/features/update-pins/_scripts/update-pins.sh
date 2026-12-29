#!/usr/bin/env bash

set -euo pipefail
# Keep mapfile in this shell so pipefail also catches jq and Git errors.
shopt -s lastpipe

usage() {
  cat <<'EOF'
Usage: update-pins [--check] [--list] [TARGET ...]

Run package-owned passthru.updateScript commands. With no TARGET, all managed
packages are updated. Commands run in a disposable clone, and their combined
diff is applied only after every target succeeds. --check reports that diff
without changing the original worktree.
EOF
}

list_targets() {
  jq -r 'to_entries[] | "\(.key)\t\(.value.description)"' \
    "$UPDATE_PINS_REGISTRY"
}

check=false
list=false
targets=()
for argument in "$@"; do
  case "$argument" in
  --check) check=true ;;
  --list) list=true ;;
  -h | --help)
    usage
    exit 0
    ;;
  --*)
    printf 'update-pins: unknown option: %s\n' "$argument" >&2
    usage >&2
    exit 2
    ;;
  *) targets+=("$argument") ;;
  esac
done

if $list; then
  list_targets
  exit 0
fi

if ((${#targets[@]} == 0)); then
  jq --raw-output0 'keys[]' "$UPDATE_PINS_REGISTRY" | mapfile -d '' -t targets
else
  # Validate all requested targets before an updater can have side effects.
  for target in "${targets[@]}"; do
    if ! jq -e --arg target "$target" 'has($target)' \
      "$UPDATE_PINS_REGISTRY" >/dev/null; then
      printf 'update-pins: unknown target: %s\n' "$target" >&2
      exit 2
    fi
  done
fi

worktree_status() {
  git -C "$1" status --porcelain --untracked-files=normal
}

repo_root=$(git rev-parse --show-toplevel)
repo_status=$(worktree_status "$repo_root")
if [[ -n $repo_status ]]; then
  printf 'update-pins: updating requires a clean worktree\n' >&2
  exit 2
fi
revision=$(git -C "$repo_root" rev-parse --verify HEAD)
branch=$(git -C "$repo_root" branch --show-current)

work_dir=$(mktemp -d "${TMPDIR:-/tmp}/update-pins.XXXXXX")
trap 'rm -rf -- "$work_dir"' EXIT
patch_file=$(realpath -m -- "$work_dir/update.patch")

(
  # Git hooks can export paths belonging to the caller's worktree.
  git rev-parse --local-env-vars | mapfile -t git_vars
  unset "${git_vars[@]}"
  # Git ignores --depth when it uses the local copy optimization.
  git -c advice.detachedHead=false clone --quiet --no-local --depth=1 --no-tags \
    --revision="$revision" "$repo_root" "$work_dir/repo"
  cd "$work_dir/repo"
  for target in "${targets[@]}"; do
    jq -e --raw-output0 --arg target "$target" '.[$target].command[]' \
      "$UPDATE_PINS_REGISTRY" | mapfile -d '' -t update_command
    printf 'update-pins: updating %s\n' "$target"
    "${update_command[@]}"
  done

  git ls-files --others --exclude-standard | mapfile -t untracked
  if ((${#untracked[@]} > 0)); then
    printf 'update-pins: update scripts created unsupported untracked files:\n' >&2
    printf '  %s\n' "${untracked[@]}" >&2
    exit 1
  fi

  # GIT_DIFF_OPTS takes precedence over --unified on the command line.
  GIT_DIFF_OPTS=--unified=3 git diff --binary --default-prefix \
    --no-color --no-ext-diff --no-textconv "$revision" -- >"$patch_file"

  if $check && [[ -s $patch_file ]]; then
    clone_status=$(worktree_status .)
    printf 'update-pins: managed pins are out of date\n%s\n' "$clone_status" >&2
    cat "$patch_file" >&2
    exit 1
  fi
)

if [[ ! -s $patch_file ]]; then
  exit 0
fi

current_revision=$(git -C "$repo_root" rev-parse --verify HEAD)
current_branch=$(git -C "$repo_root" branch --show-current)
if [[ $current_revision != "$revision" || $current_branch != "$branch" ]]; then
  printf 'update-pins: checkout changed during update, refusing to apply patch\n' >&2
  exit 1
fi

git -C "$repo_root" apply "$patch_file"

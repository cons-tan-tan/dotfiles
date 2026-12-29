#!/usr/bin/env bats

setup() {
  [[ "$OSTYPE" == linux* ]] || skip "requires Linux process and mount information"
  local repo_root=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
  script="$repo_root/modules/features/development/cache-gc/_scripts/dev-cache-gc.py"
  test_home="$BATS_TEST_TMPDIR/user"
  npm_tmp="$test_home/.npm/_cacache/tmp"
  alternate="$test_home/.cache/npm/_cacache/tmp"
  export UV_CACHE_DIR="$BATS_TEST_TMPDIR/uv"
  mkdir -p "$npm_tmp" "$alternate"
}

prune() {
  HOME="$test_home" uv run --no-project --no-config --no-cache --offline \
    --python "$(command -v python3)" "$script" "$@"
}

age() {
  touch -h -d '31 days ago' -- "$@"
}

@test "previews and reclaims whole expired entries from both caches, preserving fresh descendants and package content" {
  local old="$npm_tmp/git-clone old" mixed="$npm_tmp/mixed" content="$npm_tmp/../content-v2"
  mkdir -p "$old" "$mixed" "$content"
  touch "$old/artifact" "$mixed/fresh" "$mixed/old" "$alternate/temp" "$content/keep"
  ln -s "$content" "$old/link"
  age "$old/artifact" "$old/link" "$old" "$mixed/old" "$mixed" "$alternate/temp" "$content/keep"

  run prune --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Would remove $old"* && "$output" == *"Would remove $alternate/temp"* ]]
  [[ "$output" != *"Would remove $mixed"* ]]
  [[ -f "$old/artifact" && -f "$alternate/temp" ]]

  run prune
  [ "$status" -eq 0 ]
  [[ ! -e "$old" && ! -e "$alternate/temp" ]]
  [[ -f "$mixed/old" && -f "$mixed/fresh" && -f "$content/keep" ]]
  run prune
  [ "$status" -eq 0 ]
  [[ "$output" != *"Removed "* ]]
}

@test "retains an entire open or working directory while collecting unrelated entries" {
  local work="$npm_tmp/work" held="$alternate/held" idle="$alternate/idle"
  mkdir "$work" "$held"
  touch "$work/keep" "$held/open" "$held/sibling" "$idle"
  age "$work/keep" "$work" "$held/open" "$held/sibling" "$held" "$idle"
  exec {held_fd}<"$held/open"
  pushd "$work" >/dev/null
  run prune
  popd >/dev/null
  exec {held_fd}<&-
  [ "$status" -eq 0 ]
  [[ -f "$work/keep" && -f "$held/sibling" && ! -e "$idle" ]]
  run prune
  [ "$status" -eq 0 ]
  [[ ! -e "$work" && ! -e "$held" ]]
}

@test "skips redirected roots, top-level symlinks and missing caches" {
  local outside="$BATS_TEST_TMPDIR/outside"
  mkdir -p "$outside/_cacache/tmp"
  touch "$outside/_cacache/tmp/keep"
  age "$outside/_cacache/tmp/keep"
  mv "$test_home/.npm" "$test_home/original"
  ln -s "$outside" "$test_home/.npm"
  ln -s "$outside" "$alternate/link"
  age "$alternate/link"
  run prune
  [ "$status" -eq 0 ]
  [[ -f "$outside/_cacache/tmp/keep" && -L "$alternate/link" ]]
  test_home="$BATS_TEST_TMPDIR/missing"
  run prune
  [ "$status" -eq 0 ]
  [ ! -e "$test_home" ]
}

@test "leaves entries intact when process inspection fails" {
  touch "$npm_tmp/old"
  mkdir -p "$UV_CACHE_DIR/obsolete-bucket"
  age "$npm_tmp/old"
  mkdir "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nexit 2\n' >"$BATS_TEST_TMPDIR/bin/lsfd"
  chmod +x "$BATS_TEST_TMPDIR/bin/lsfd"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  run prune
  [ "$status" -ne 0 ]
  [[ "$output" == *'lsfd'* ]]
  [ -f "$npm_tmp/old" ]
  [ ! -e "$UV_CACHE_DIR/obsolete-bucket" ]
}

@test "skips a busy uv cache, preserves it on preview and prunes it once free" {
  local obsolete="$UV_CACHE_DIR/obsolete-bucket"
  mkdir -p "$obsolete"
  touch "$npm_tmp/old"
  age "$npm_tmp/old"
  exec {lock_fd}>"$UV_CACHE_DIR/.lock"
  flock --shared "$lock_fd"
  export UV_LOCK_TIMEOUT=2
  run prune
  [ "$status" -eq 0 ]
  [[ "$output" == *"Skipping busy uv cache"* ]]
  [[ -d "$obsolete" && ! -e "$npm_tmp/old" ]]
  exec {lock_fd}>&-

  run prune --dry-run
  [[ "$status" -eq 0 && -d "$obsolete" ]]
  run prune
  [[ "$status" -eq 0 && ! -e "$obsolete" ]]
}

@test "reports uv errors other than contention" {
  touch "$UV_CACHE_DIR"
  run prune
  [ "$status" -ne 0 ]
  [[ "$output" == *"error:"* && "$output" == *"$UV_CACHE_DIR"* ]]
  [[ "$output" != *"Skipping busy uv cache"* ]]
}

@test "skips a mounted cache root and a tree containing a mount" {
  mkdir -p "$alternate/old/mounted"
  touch "$npm_tmp/old" "$alternate/old/sibling"
  age "$npm_tmp/old" "$alternate/old/mounted" "$alternate/old/sibling" "$alternate/old"
  mkdir "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/findmnt" <<'STUB'
#!/bin/sh
printf '{"filesystems":[{"target":"%s"},{"target":"%s"}]}\n' "$MOUNTED_ROOT" "$MOUNTED_CHILD"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/findmnt"
  export MOUNTED_ROOT="$test_home/.npm" MOUNTED_CHILD="$alternate/old/mounted"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
  run prune
  [ "$status" -eq 0 ]
  [[ -f "$npm_tmp/old" && -f "$alternate/old/sibling" ]]
}

prepare_recheck() {
  mkdir "$npm_tmp/race"
  touch "$npm_tmp/race/original"
  age "$npm_tmp/race/original" "$npm_tmp/race"
  mkdir "$BATS_TEST_TMPDIR/bin"
  REAL_LSFD=$(command -v lsfd)
  export REAL_LSFD CACHE_ROOT="$npm_tmp"
  cat >"$BATS_TEST_TMPDIR/bin/lsfd" <<'STUB'
#!/bin/sh
set -e
for staged in .npm-gc-*/race; do
  if [ -d "$staged" ]; then
    case ${RECREATE:-} in
      root)
        mv "$CACHE_ROOT" "$CACHE_ROOT-moved"
        mkdir "$CACHE_ROOT"
        printf 'replacement' >"$CACHE_ROOT/race"
        ;;
      entry) printf 'replacement' >race ;;
    esac
    touch "$staged/recent"
  fi
done
exec "$REAL_LSFD" "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/lsfd"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "rechecks activity after the rename and preserves a replacement at the original name" {
  prepare_recheck
  run prune
  [ "$status" -eq 0 ]
  [[ -f "$npm_tmp/race/original" && -f "$npm_tmp/race/recent" ]]

  age "$npm_tmp/race/recent" "$npm_tmp/race"
  export RECREATE=entry
  run prune
  [ "$status" -ne 0 ]
  [[ "$output" == *"Could not clean $npm_tmp"* ]]
  printf 'replacement' | cmp - "$npm_tmp/race"
  local retained=("$npm_tmp"/.npm-gc-*/race)
  [[ -f "${retained[0]}/original" && -f "${retained[0]}/recent" ]]
}

@test "restores an active entry under a renamed cache root and leaves the replacement intact" {
  prepare_recheck
  export RECREATE=root
  run prune

  [ "$status" -eq 0 ]
  local moved="$npm_tmp-moved"
  [[ -f "$moved/race/original" && -f "$moved/race/recent" ]]
  printf 'replacement' | cmp - "$npm_tmp/race"
  run compgen -G "$moved/.npm-gc-*"
  [ "$status" -eq 1 ]
}

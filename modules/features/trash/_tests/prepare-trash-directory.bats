#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"
SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/trash/_scripts/prepare-trash-directory.sh"

setup() {
  TRASH_DIRECTORY="$BATS_TEST_TMPDIR/Trash"
}

assert_conflict() {
  run env TRASH_DIRECTORY="$TRASH_DIRECTORY" bash "$SCRIPT"
  [ "$status" -eq 1 ]
  [ "$output" = "prepare-trash-directory: refusing symlink or non-directory at $1" ]
}

assert_link_rejected() {
  local target="$BATS_TEST_TMPDIR/shared"
  mkdir -m 0755 "$target"
  printf 'keep\n' >"$target/item"
  ln -s "$target" "$1"

  assert_conflict "$1"
  [[ -L "$1" && "$1" -ef "$target" ]]
  [ "$(file_mode "$target")" = 755 ]
  printf 'keep\n' | cmp - "$target/item"
}

assert_private_directories() {
  local trash=$1
  run env TRASH_DIRECTORY="$trash" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [ -d "$trash/files" ]
  [ -d "$trash/info" ]
  [ "$(file_mode "$trash")" = 700 ]
  [ "$(file_mode "$trash/files")" = 700 ]
  [ "$(file_mode "$trash/info")" = 700 ]
}

@test "creates the Freedesktop trash directories with private permissions" {
  assert_private_directories "$TRASH_DIRECTORY"
}

@test "clears inherited setgid on trash directories while preserving the parent mode" {
  local parent="$BATS_TEST_TMPDIR/data"
  mkdir "$parent"
  if ! chmod 02700 "$parent" || [[ ! -g $parent ]]; then
    skip "the test environment does not allow setgid on directories"
  fi

  assert_private_directories "$parent/Trash"
  [ "$(file_mode "$parent")" = 2700 ]
}

@test "is idempotent and preserves existing trash entries" {
  mkdir -p "$TRASH_DIRECTORY/files" "$TRASH_DIRECTORY/info"
  printf 'payload\n' >"$TRASH_DIRECTORY/files/item"
  printf 'metadata\n' >"$TRASH_DIRECTORY/info/item.trashinfo"

  run env TRASH_DIRECTORY="$TRASH_DIRECTORY" bash "$SCRIPT"

  [ "$status" -eq 0 ]
  [ "$(cat "$TRASH_DIRECTORY/files/item")" = payload ]
  [ "$(cat "$TRASH_DIRECTORY/info/item.trashinfo")" = metadata ]
}

@test "rejects a linked trash root without creating directories in the target" {
  assert_link_rejected "$TRASH_DIRECTORY"
  [[ ! -e "$TRASH_DIRECTORY/files" && ! -e "$TRASH_DIRECTORY/info" ]]
}

@test "rejects a symlink at Trash/files without creating Trash/info" {
  mkdir -m 0755 "$TRASH_DIRECTORY"
  assert_link_rejected "$TRASH_DIRECTORY/files"
  [ ! -e "$TRASH_DIRECTORY/info" ]
  [ "$(file_mode "$TRASH_DIRECTORY")" = 755 ]
}

@test "rejects a symlink at Trash/info without creating Trash/files" {
  mkdir -m 0755 "$TRASH_DIRECTORY"
  assert_link_rejected "$TRASH_DIRECTORY/info"
  [ ! -e "$TRASH_DIRECTORY/files" ]
  [ "$(file_mode "$TRASH_DIRECTORY")" = 755 ]
}

@test "preserves a dangling info link without creating files" {
  mkdir "$TRASH_DIRECTORY"
  ln -s "$BATS_TEST_TMPDIR/missing" "$TRASH_DIRECTORY/info"
  assert_conflict "$TRASH_DIRECTORY/info"
  [[ -L "$TRASH_DIRECTORY/info" && ! -e "$BATS_TEST_TMPDIR/missing" ]]
  [ ! -e "$TRASH_DIRECTORY/files" ]
}

@test "preserves an existing info file without creating files" {
  mkdir "$TRASH_DIRECTORY"
  printf 'user data\n' >"$TRASH_DIRECTORY/info"
  chmod 0644 "$TRASH_DIRECTORY/info"
  assert_conflict "$TRASH_DIRECTORY/info"
  [ "$(file_mode "$TRASH_DIRECTORY/info")" = 644 ]
  printf 'user data\n' | cmp - "$TRASH_DIRECTORY/info"
  [ ! -e "$TRASH_DIRECTORY/files" ]
}

@test "fails closed when the trash directory is not provided" {
  run env -u TRASH_DIRECTORY bash "$SCRIPT"

  [ "$status" -ne 0 ]
}

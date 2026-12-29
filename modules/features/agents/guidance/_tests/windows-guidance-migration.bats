#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/agents/guidance/_scripts/migrate-windows-guidance.sh"

setup() {
  export WINDOWS_HOME="$BATS_TEST_TMPDIR/Windows User"
  export OLD_GEN_PATH="$BATS_TEST_TMPDIR/previous"
  previous="$OLD_GEN_PATH/home-files/.claude/CLAUDE.md"
  legacy="$WINDOWS_HOME/.claude/CLAUDE.md"
  backup="$legacy.hm-backup"
  mkdir -p "${previous%/*}" "${legacy%/*}"
  printf 'managed guidance\n' >"$BATS_TEST_TMPDIR/global.md"
  ln -s "$BATS_TEST_TMPDIR/global.md" "$previous"
  cp "$previous" "$legacy"
}

@test "retires only the matching Windows copy and leaves its backup intact on repeat" {
  for _ in 1 2; do
    bash "$SCRIPT"
    [[ ! -e $legacy && ! -L $legacy ]]
    cmp "$previous" "$backup"
  done
}

@test "keeps the Windows copy without a previous generation or managed file" {
  OLD_GEN_PATH="" bash "$SCRIPT"
  cmp "$previous" "$legacy"
  mv "$previous" "$previous.old"
  bash "$SCRIPT"
  cmp "$previous.old" "$legacy"
  [ ! -e "$backup" ]
}

@test "preserves user edits including a trailing newline" {
  printf '\n' >>"$legacy"
  bash "$SCRIPT"
  printf 'managed guidance\n\n' | cmp - "$legacy"
  [ ! -e "$backup" ]
}

@test "preserves both the Windows copy and an existing backup" {
  printf 'earlier backup\n' >"$backup"
  bash "$SCRIPT"
  cmp "$previous" "$legacy"
  printf 'earlier backup\n' | cmp - "$backup"
}

@test "preserves a dangling backup link" {
  ln -s "$BATS_TEST_TMPDIR/missing" "$backup"
  bash "$SCRIPT"
  cmp "$previous" "$legacy"
  [[ -L $backup && ! -e $backup ]]
}

@test "does not open a named pipe at the Windows guidance path" {
  mv "$legacy" "$legacy.old"
  mkfifo "$legacy"
  timeout 5 bash "$SCRIPT"
  [ -p "$legacy" ]
  [ ! -e "$backup" ]
}

assert_link_preserved() {
  local path=$1
  mv "$path" "$path.real"
  ln -s "$path.real" "$path"
  bash "$SCRIPT"
  [[ -L $path && $path -ef $path.real ]]
  cmp "$previous" "$legacy"
  [ ! -e "$backup" ]
}

@test "does not migrate through a linked Windows home" {
  assert_link_preserved "$WINDOWS_HOME"
}

@test "does not migrate through a linked .claude directory" {
  assert_link_preserved "$WINDOWS_HOME/.claude"
}

@test "preserves a linked Windows CLAUDE.md even when its target matches" {
  assert_link_preserved "$legacy"
}

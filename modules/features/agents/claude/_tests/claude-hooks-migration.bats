#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/agents/claude/_scripts/migrate-hooks-directory.sh"

setup() {
  CLAUDE_HOME="$BATS_TEST_TMPDIR/home/.claude"
  DOTFILES_DIR="$BATS_TEST_TMPDIR/dotfiles"
  mkdir -p "$CLAUDE_HOME" "$DOTFILES_DIR/claude/hooks"
}

run_migration() {
  run env \
    CLAUDE_HOME="$CLAUDE_HOME" \
    DOTFILES_DIR="$DOTFILES_DIR" \
    OLD_GEN_PATH="${OLD_GEN_PATH:-}" \
    bash "$SCRIPT"
}

@test "removes an absolute link to the legacy repository hooks directory" {
  ln -s "$DOTFILES_DIR/claude/hooks" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ ! -L "$CLAUDE_HOME/hooks" ]
}

@test "removes a relative link to the legacy repository hooks directory" {
  local relative_target
  relative_target="$(realpath --relative-to="$CLAUDE_HOME" "$DOTFILES_DIR/claude/hooks")"
  ln -s "$relative_target" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ ! -L "$CLAUDE_HOME/hooks" ]
}

@test "preserves a user link targeting the repository hooks path plus a newline" {
  local target="$DOTFILES_DIR/claude/hooks"$'\n'
  ln -s "$target" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ -L "$CLAUDE_HOME/hooks" ]
  readlink -z -- "$CLAUDE_HOME/hooks" | cmp - <(printf '%s\0' "$target")
}

@test "removes a dangling link inherited from the old Home Manager generation" {
  OLD_GEN_PATH="$BATS_TEST_TMPDIR/old-generation"
  mkdir -p "$OLD_GEN_PATH/home-files/.claude"
  ln -s "$BATS_TEST_TMPDIR/removed-store-hooks" "$OLD_GEN_PATH/home-files/.claude/hooks"
  ln -s "$OLD_GEN_PATH/home-files/.claude/hooks" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ ! -L "$CLAUDE_HOME/hooks" ]
}

@test "preserves a user link when only the old generation target ends in a newline" {
  local target="$BATS_TEST_TMPDIR/custom-hooks"
  OLD_GEN_PATH="$BATS_TEST_TMPDIR/old-generation"
  mkdir -p "$OLD_GEN_PATH/home-files/.claude"
  ln -s "$target"$'\n' "$OLD_GEN_PATH/home-files/.claude/hooks"
  ln -s "$target" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ -L "$CLAUDE_HOME/hooks" ]
  readlink -z -- "$CLAUDE_HOME/hooks" | cmp - <(printf '%s\0' "$target")
}

@test "preserves a dangling link when the old generation has no hooks entry" {
  OLD_GEN_PATH="$BATS_TEST_TMPDIR/old-generation"
  ln -s "$OLD_GEN_PATH/home-files/.claude/hooks" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ -L "$CLAUDE_HOME/hooks" ]
}

@test "preserves an unrelated hooks link" {
  mkdir -p "$BATS_TEST_TMPDIR/custom-hooks"
  ln -s "$BATS_TEST_TMPDIR/custom-hooks" "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ -L "$CLAUDE_HOME/hooks" ]
}

@test "preserves a real hooks directory" {
  mkdir "$CLAUDE_HOME/hooks"

  run_migration

  [ "$status" -eq 0 ]
  [ -d "$CLAUDE_HOME/hooks" ]
}

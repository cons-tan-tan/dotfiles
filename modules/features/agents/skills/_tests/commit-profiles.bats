#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  check_nix_fixture COMMIT_PROFILE_TEST_SELECTOR
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig" GIT_CONFIG_NOSYSTEM=1
  unset GHQ_ROOT GIT_DIR GIT_WORK_TREE
  GHQ_TEST_ROOT="$BATS_TEST_TMPDIR/ghq root"
  git config --global ghq.root "$GHQ_TEST_ROOT"
  TARGET="$GHQ_TEST_ROOT/github.com/team/project"
  OTHER="$GHQ_TEST_ROOT/github.com/another/project"
  mkdir -p "$TARGET/src" "$OTHER"
  SELECTOR=${COMMIT_PROFILE_TEST_SELECTOR:-$BATS_TEST_TMPDIR/selector}
  if [[ -z ${COMMIT_PROFILE_TEST_SELECTOR:-} ]]; then
    export COMMIT_PROFILE_TEST_SOURCE="$DOTFILES_TEST_REPO_ROOT/modules/features/agents/skills/_packages/commit-profiles/select-profile.sh"
    write_bash_stub "$SELECTOR" <<'SH'
set -euo pipefail
PROFILE_SCOPES=(github.com/team)
source "$COMMIT_PROFILE_TEST_SOURCE"
SH
  fi
}

@test "matches a scope, its checkout and subdirectories" {
  for directory in "$GHQ_TEST_ROOT/github.com/team" "$TARGET" "$TARGET/src"; do
    run "$SELECTOR" --cwd "$directory"
    [ "$status" -eq 0 ]
    [ "$output" = fine-grained ]
  done
}

@test "keeps unrelated hosts, prefix lookalikes and non-ghq paths standard" {
  for directory in "$OTHER" "$GHQ_TEST_ROOT/github.com/team-extra/project" "$GHQ_TEST_ROOT/gitlab.com/team/project" "$BATS_TEST_TMPDIR/github.com/team/project"; do
    mkdir -p "$directory"
    run "$SELECTOR" --cwd "$directory"
    [ "$status" -eq 0 ]
    [ "$output" = standard ]
  done
}

@test "resolves directory symlinks and multiple ghq roots" {
  ln -s "$TARGET" "$BATS_TEST_TMPDIR/linked"
  run "$SELECTOR" --cwd "$BATS_TEST_TMPDIR/linked/src"
  [ "$status" -eq 0 ]
  [ "$output" = fine-grained ]

  git config --global --add ghq.root "$BATS_TEST_TMPDIR/second root"
  mkdir -p "$BATS_TEST_TMPDIR/second root/github.com/team/repo"
  run "$SELECTOR" --cwd "$BATS_TEST_TMPDIR/second root/github.com/team/repo"
  [ "$status" -eq 0 ]
  [ "$output" = fine-grained ]
}

@test "inherits the main checkout scope in an external linked worktree" {
  git -C "$TARGET" init -q
  git -C "$TARGET" -c user.name=Test -c user.email=test@example.com commit -qm initial --allow-empty
  git -C "$TARGET" worktree add -qb test "$BATS_TEST_TMPDIR/external worktree"
  mkdir -p "$BATS_TEST_TMPDIR/external worktree/src"
  run "$SELECTOR" --cwd "$BATS_TEST_TMPDIR/external worktree/src"
  [ "$status" -eq 0 ]
  [ "$output" = fine-grained ]
}

@test "resolves relative directories from the invocation directory, ignoring CDPATH" {
  cd "$TARGET"
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere/src"
  export CDPATH="$BATS_TEST_TMPDIR/elsewhere"
  run "$SELECTOR" --cwd src
  [ "$status" -eq 0 ]
  [ "$output" = fine-grained ]
}

@test "reports missing and invalid directory arguments" {
  run "$SELECTOR" --cwd
  [ "$status" -eq 2 ]
  [[ $output == *'expected --cwd DIRECTORY'* ]]
  run "$SELECTOR" --cwd "$BATS_TEST_TMPDIR/missing"
  [ "$status" -ne 0 ]
  [[ $output == *missing* ]]
}

@test "parallel selection leaves configuration unchanged" {
  cp "$GIT_CONFIG_GLOBAL" "$BATS_TEST_TMPDIR/config.before"
  "$SELECTOR" --cwd "$TARGET" > "$BATS_TEST_TMPDIR/target.result" &
  target_pid=$!
  "$SELECTOR" --cwd "$OTHER" > "$BATS_TEST_TMPDIR/other.result" &
  other_pid=$!
  wait "$target_pid"
  wait "$other_pid"
  [ "$(cat "$BATS_TEST_TMPDIR/target.result")" = fine-grained ]
  [ "$(cat "$BATS_TEST_TMPDIR/other.result")" = standard ]
  cmp "$GIT_CONFIG_GLOBAL" "$BATS_TEST_TMPDIR/config.before"
}

@test "Codex SessionStart uses the reported cwd and sends only its grouping policy" {
  require_nix_fixture CODEX_COMMIT_CONTEXT_TEST_HOOK "Codex commit context"
  cd "$OTHER"
  run "$CODEX_COMMIT_CONTEXT_TEST_HOOK" <<<"$(jq -cn --arg cwd "$TARGET/src" \
    '{hook_event_name:"SessionStart", cwd:$cwd, source:"startup"}')"
  [ "$status" -eq 0 ]
  jq -e '.hookSpecificOutput |
    .hookEventName == "SessionStart" and
    (.additionalContext | contains("prefer more commits") and
      (contains("smallest independently revertible units") or contains("git status") | not))' <<<"$output"

  cd "$TARGET"
  run "$CODEX_COMMIT_CONTEXT_TEST_HOOK" <<<"$(jq -cn --arg cwd "$OTHER" \
    '{hook_event_name:"SessionStart", cwd:$cwd, source:"resume"}')"
  [ "$status" -eq 0 ]
  jq -e '.hookSpecificOutput.additionalContext |
    contains("smallest independently revertible units") and
    (contains("prefer more commits") or contains("git status") | not)' <<<"$output"
}

@test "Codex commit context rejects missing cwd and unrelated events without guessing a policy" {
  require_nix_fixture CODEX_COMMIT_CONTEXT_TEST_HOOK "Codex commit context"
  for input in '{"hook_event_name":"SessionStart"}' '{"hook_event_name":"UserPromptSubmit","cwd":"/"}'; do
    run "$CODEX_COMMIT_CONTEXT_TEST_HOOK" <<<"$input"
    [ "$status" -ne 0 ]
    [ -z "$output" ]
  done
}

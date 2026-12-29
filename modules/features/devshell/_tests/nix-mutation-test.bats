#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture NIX_MUTATION_TEST_BIN "Nix mutation test runner"
  TEST_ROOT=$BATS_TEST_TMPDIR/repo
  mkdir -p "$TEST_ROOT"
}

write_target() {
  printf '%s\n' "$1" >"$TEST_ROOT/target.nix"
}

run_mutation_test() {
  run "$NIX_MUTATION_TEST_BIN" --root "$TEST_ROOT" "$@" target.nix
}

@test "help exposes the command contract" {
  run "$NIX_MUTATION_TEST_BIN" --help

  [ "$status" -eq 0 ]
  [[ "$output" == *"Test command environment:"* ]]
  [[ "$output" == *"Source annotations:"* ]]
  [[ "$output" == *"Exit status:"* ]]
  [[ "$output" == *"0  Every executed valid mutant was killed, --list completed, or help was shown"* ]]
  [[ "$output" == *"2  Invalid arguments or input, a failing or timed-out baseline, or a runner error"* ]]
}

@test "candidate listing uses the lossless Nix syntax tree" {
  write_target '{ value = true; text = "true"; # true
  }'

  run_mutation_test --list --operator boolean

  [ "$status" -eq 0 ]
  jq -se 'length == 1 and (.[0] |
    .mutation == "boolean-true" and .operator == "boolean" and .replacement == "false" and
    (.id | test("^[0-9a-f]{16}$")) and (.sourceHash | test("^[0-9a-f]{64}$"))
  )' <<<"$output"
}

@test "the mutant limit applies in file and source order" {
  write_target 'true && false'
  printf '%s\n' false >"$TEST_ROOT/first.nix"

  run "$NIX_MUTATION_TEST_BIN" --root "$TEST_ROOT" --list --max-mutants 3 target.nix first.nix

  [ "$status" -eq 0 ]
  jq -se 'map([.file, .mutation]) == [
    ["first.nix", "boolean-false"],
    ["target.nix", "boolean-true"],
    ["target.nix", "logical-and"]
  ]' <<<"$output"
}

@test "reports unreadable sources in request order before sorting mutants" {
  # Nix accepts non-UTF-8 bytes in comments, but rnix needs a UTF-8 source.
  printf '# \377\ntrue\n' >"$TEST_ROOT/z.nix"
  cp "$TEST_ROOT/z.nix" "$TEST_ROOT/a.nix"

  run "$NIX_MUTATION_TEST_BIN" --root "$TEST_ROOT" --list z.nix a.nix

  [ "$status" -eq 2 ]
  [[ "$output" == *"could not read "*"/z.nix:"* ]]
}

@test "an inline marker suppresses a known equivalent mutant" {
  write_target '{ ignored = true; # nix-mutation-test: ignore
    observed = false;
  }'

  run_mutation_test --list --operator boolean

  [ "$status" -eq 0 ]
  jq -se 'map(.mutation) == ["boolean-false"]' <<<"$output"
}

@test "a behavioral assertion kills a boolean mutant without changing the source" {
  write_target true

  run_mutation_test \
    --operator boolean \
    --test-command '[[ ( $NIX_MUTATION_ID == baseline && $NIX_MUTATION_KIND == baseline && -z $NIX_MUTATION_TARGET ) || ( $NIX_MUTATION_ID =~ ^[0-9a-f]{16}$ && $NIX_MUTATION_KIND == boolean-true && $NIX_MUTATION_TARGET == target.nix ) ]] && [[ $(nix-instantiate --store dummy:// --eval --strict --json target.nix) == true ]]'

  [ "$status" -eq 0 ]
  [[ "$output" == *"MUTANT 1/1 killed boolean-true target.nix:1:1"* ]]
  [[ "$output" == *"SUMMARY total=1 killed=1 survived=0 invalid=0 timeout=0"* ]]
  [ "$(<"$TEST_ROOT/target.nix")" = true ]
}

@test "a parse-only assertion reports a surviving mutant" {
  write_target true

  run_mutation_test \
    --operator boolean \
    --test-command 'nix-instantiate --store dummy:// --parse target.nix >/dev/null'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived boolean-true target.nix:1:1"* ]]
  [[ "$output" == *"SUMMARY total=1 killed=0 survived=1 invalid=0 timeout=0"* ]]
}

@test "baseline and mutant can stage changes without modifying a linked worktree" {
  local primary="$BATS_TEST_TMPDIR/primary" git_dir
  init_test_repo "$primary"
  printf 'null\n' >"$primary/target.nix"
  git -C "$primary" add target.nix
  git -C "$primary" -c user.email=test@example.invalid -c user.name=test commit --quiet -m initial
  git -C "$primary" worktree add --quiet --detach "$TEST_ROOT" HEAD
  write_target 0
  git -C "$TEST_ROOT" add target.nix
  write_target true
  git_dir=$(git -C "$TEST_ROOT" rev-parse --absolute-git-dir)

  GIT_DIR="$git_dir" GIT_INDEX_FILE="$git_dir/index" GIT_WORK_TREE="$TEST_ROOT" run_mutation_test \
    --operator boolean \
    --test-command '
      set -e
      [[ $(git show :target.nix) == 0 ]]
      expected=true
      if [[ $NIX_MUTATION_ID != baseline ]]; then expected=false; fi
      [[ $(<target.nix) == "$expected" ]]
      git add target.nix
      [[ $(git show :target.nix) == "$expected" ]]'

  [ "$status" -eq 1 ]
  [[ "$output" == *"SUMMARY total=1 killed=0 survived=1 invalid=0 timeout=0"* ]]
  [ "$(git -C "$TEST_ROOT" show :target.nix)" = 0 ]
  [ "$(<"$TEST_ROOT/target.nix")" = true ]
}

@test "a plain root stays outside Git when the temporary directory is in another checkout" {
  local outer="$BATS_TEST_TMPDIR/outer"
  init_test_repo "$outer"
  write_target true

  TMPDIR="$outer" run_mutation_test \
    --operator boolean \
    --test-command '! git rev-parse --is-inside-work-tree'

  [ "$status" -eq 1 ]
  [[ "$output" == *"SUMMARY total=1 killed=0 survived=1 invalid=0 timeout=0"* ]]

  local invalid_tmpdir="$outer/tmp:space"
  mkdir "$invalid_tmpdir"
  TMPDIR="$invalid_tmpdir" run_mutation_test \
    --operator boolean \
    --test-command 'touch "$TMPDIR/started"'

  [ "$status" -eq 2 ]
  [[ "$output" == *"cannot represent temporary directory in GIT_CEILING_DIRECTORIES"* ]]
  [ ! -e "$invalid_tmpdir/started" ]
}

@test "reset restores equal-size mutations even when their timestamps match the source" {
  write_target '(1 == 1) && (2 == 2)'

  run_mutation_test \
    --operator equality \
    --test-command "touch -r '$TEST_ROOT/target.nix' target.nix; [[ \$(nix-instantiate --store dummy:// --eval --strict --json target.nix) == true ]]"

  [ "$status" -eq 0 ]
  [[ "$output" == *"SUMMARY total=2 killed=2 survived=0 invalid=0 timeout=0"* ]]
  [ "$(<"$TEST_ROOT/target.nix")" = '(1 == 1) && (2 == 2)' ]
}

@test "reset and cleanup handle a nonempty read-only directory" {
  write_target true
  local vendor=$TEST_ROOT/vendor
  local runner_tmp=$BATS_TEST_TMPDIR/runner
  mkdir "$runner_tmp" "$vendor"
  printf '%s\n' keep >"$vendor/data"
  chmod 444 "$vendor/data"
  chmod 555 "$vendor"

  TMPDIR="$runner_tmp" run_mutation_test \
    --operator boolean \
    --test-command '[[ $(<vendor/data) == keep && ( $NIX_MUTATION_ID == baseline || $(<target.nix) == false ) ]]'

  local vendor_mode
  vendor_mode=$(file_mode "$vendor")
  chmod u+w "$vendor"
  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived boolean-true target.nix:1:1"* ]]
  [ "$vendor_mode" = 555 ]
  [ "$(file_mode "$vendor/data")" = 444 ]
  printf '%s\n' keep | cmp - "$vendor/data"
  printf '%s\n' true | cmp - "$TEST_ROOT/target.nix"
  rmdir "$runner_tmp"
}

@test "reset breaks a baseline hard link before mutating the target" {
  write_target true
  export TMPDIR="$BATS_TEST_TMPDIR"
  export TEST_ROOT

  run_mutation_test \
    --operator boolean \
    --test-command '
      if [[ $NIX_MUTATION_ID == baseline ]]; then
        ln -f "$TEST_ROOT/target.nix" target.nix
      else
        [[ $(<target.nix) == false ]]
      fi'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived boolean-true target.nix:1:1"* ]]
  [ "$(<"$TEST_ROOT/target.nix")" = true ]
}

@test "reset replaces a symlinked workspace without syncing into its destination" {
  write_target true
  export TMPDIR="$BATS_TEST_TMPDIR"
  export OUTSIDE="$BATS_TEST_TMPDIR/outside"
  mkdir "$OUTSIDE"
  printf '%s\n' keep >"$OUTSIDE/sentinel"

  run_mutation_test \
    --operator boolean \
    --test-command '
      if [[ $NIX_MUTATION_ID == baseline ]]; then
        work=$PWD
        cd .. && mv "$work" "$work.previous" && ln -s "$OUTSIDE" "$work"
      else
        [[ $(<target.nix) == false ]]
      fi'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived boolean-true target.nix:1:1"* ]]
  [ "$(<"$OUTSIDE/sentinel")" = keep ]
  [ ! -e "$OUTSIDE/target.nix" ]
}

@test "logical and equality operators are listed independently" {
  write_target '(true && false) == false'

  run_mutation_test --list --operator logical
  [ "$status" -eq 0 ]
  jq -se 'map(.mutation) == ["logical-and"]' <<<"$output"

  run_mutation_test --list --operator equality
  [ "$status" -eq 0 ]
  jq -se 'map(.mutation) == ["equality-equal"]' <<<"$output"
}

@test "logical mutation replaces only the operator token" {
  write_target '(true  &&
    false)'

  run_mutation_test \
    --operator logical \
    --test-command '[[ $NIX_MUTATION_ID == baseline || ( $(sed -n 1p target.nix) == "(true  ||" && $(sed -n 2p target.nix) == "    false)" ) ]]'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived logical-and target.nix:1:8 \"&&\" -> \"||\""* ]]
}

@test "a failing baseline aborts before executing mutants" {
  write_target true

  run_mutation_test --test-command false

  [ "$status" -eq 2 ]
  [[ "$output" == *"baseline test failed with status 1"* ]]
  [[ "$output" != *"MUTANT"* ]]
}

@test "a timed out mutant is reported separately" {
  write_target true

  run_mutation_test \
    --operator boolean \
    --timeout 1 \
    --test-command '[[ $NIX_MUTATION_ID == baseline ]] || sleep 2'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 timeout boolean-true target.nix:1:1"* ]]
  [[ "$output" == *"SUMMARY total=1 killed=0 survived=0 invalid=0 timeout=1"* ]]
}

@test "a timed out process that ignores TERM is killed" {
  write_target true

  run timeout --kill-after=1 5 \
    "$NIX_MUTATION_TEST_BIN" \
    --root "$TEST_ROOT" \
    --operator boolean \
    --timeout 1 \
    --test-command '[[ $NIX_MUTATION_ID == baseline ]] || { trap "" TERM; while :; do :; done; }' \
    target.nix

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 timeout boolean-true target.nix:1:1"* ]]
}

@test "a command exit status 124 is a killed mutant, not a timeout" {
  write_target true

  run_mutation_test \
    --operator boolean \
    --timeout 2 \
    --test-command '[[ $NIX_MUTATION_ID == baseline ]] || exit 124'

  [ "$status" -eq 0 ]
  [[ "$output" == *"MUTANT 1/1 killed boolean-true target.nix:1:1"* ]]
  [[ "$output" == *"SUMMARY total=1 killed=1 survived=0 invalid=0 timeout=0"* ]]
}

@test "duplicate target spellings run each mutant once" {
  write_target true

  run "$NIX_MUTATION_TEST_BIN" \
    --root "$TEST_ROOT" \
    --list \
    target.nix \
    ./target.nix

  [ "$status" -eq 0 ]
  jq -se 'length == 1' <<<"$output"
}

@test "an unrepresentable timeout is rejected without panicking" {
  write_target true
  local marker=$BATS_TEST_TMPDIR/command-started

  run_mutation_test \
    --timeout 18446744073709551615 \
    --test-command "touch '$marker'; while :; do :; done"

  [ "$status" -eq 2 ]
  [[ "$output" == *"test command timeout is too large"* ]]
  [[ "$output" != *"panicked"* ]]
  [ ! -e "$marker" ]
}

@test "background descendants are cleaned after a command exits" {
  write_target true
  local pid_file=$BATS_TEST_TMPDIR/background-pid

  run_mutation_test \
    --operator boolean \
    --test-command "[[ \$NIX_MUTATION_ID == baseline ]] || { sleep 30 & echo \$! > '$pid_file'; }"

  [ "$status" -eq 1 ]
  local background_pid
  background_pid=$(<"$pid_file")
  if kill -0 "$background_pid" 2>/dev/null; then
    kill -KILL "$background_pid" 2>/dev/null || true
    false
  fi
}

@test "large command output is discarded without changing its status" {
  write_target true

  run_mutation_test \
    --operator boolean \
    --test-command 'yes output | head -c 2097152'

  [ "$status" -eq 1 ]
  [[ "$output" == *"MUTANT 1/1 survived boolean-true target.nix:1:1"* ]]
}

@test "targets outside the declared root are rejected" {
  printf 'true\n' >"$BATS_TEST_TMPDIR/outside.nix"

  run "$NIX_MUTATION_TEST_BIN" \
    --root "$TEST_ROOT" \
    --list \
    "$BATS_TEST_TMPDIR/outside.nix"

  [ "$status" -eq 2 ]
  [[ "$output" == *"target is outside root"* ]]
}

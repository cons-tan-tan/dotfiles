#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

@test "Nix skill preserves upstream instructions and requires explicit Codex invocation" {
  require_nix_fixture HERDR_SKILL_TEST_PACKAGE "Herdr skill"

  cmp "$HERDR_SKILL_TEST_SOURCE/SKILL.md" "$HERDR_SKILL_TEST_PACKAGE/SKILL.md"
  run yq -e '.policy.allow_implicit_invocation == false' \
    "$HERDR_SKILL_TEST_PACKAGE/agents/openai.yaml"

  [ "$status" -eq 0 ]
  [ "$output" = "true" ]
}

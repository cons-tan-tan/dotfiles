{
  ciCheck,
  lib,
  pkgs,
  repoRoot,
}:
let
  workflowFiles = (import ./workflows.nix { inherit lib; }).discover (
    repoRoot + "/.github/workflows"
  );
in
{
  name = "workflow-policy-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ ./workflow-policy.bats ];
  sourceFiles = map (name: repoRoot + "/${name}") workflowFiles ++ [
    (repoRoot + "/.github/actions/setup-hestia/action.yaml")
    (repoRoot + "/modules/features/nix/settings/_interface/caches.json")
    (repoRoot + "/modules/flake/_data/systems/default.nix")
  ];
  nativeBuildInputs = [
    pkgs.jq
    pkgs.yq-go
  ];
}

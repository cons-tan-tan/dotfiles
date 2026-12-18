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
  testFiles = [ "modules/features/ci/_tests/workflow-policy.bats" ];
  sourceFiles = workflowFiles ++ [
    ".github/actions/setup-hestia/action.yaml"
    "modules/features/nix/settings/_interface/caches.json"
    "modules/flake/_data/systems/default.nix"
  ];
  initializeGit = false;
  platformPredicate = _platform: true;
  nativeBuildInputs = [
    pkgs.jq
    pkgs.yq-go
  ];
  environment = { };
  requiredEnvironment = [ ];
}

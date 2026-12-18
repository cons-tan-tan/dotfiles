{ ciCheck, pkgs }:
{
  name = "ci-process-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ "modules/features/ci/_tests/ci-process.bats" ];
  sourceFiles = [
    "modules/features/checks/_interface/bats/test-helper.bash"
    "modules/features/ci/_scripts/optimize_hestia_matrix.py"
    "modules/features/ci/_scripts/run_hestia_build.py"
    "modules/features/ci/_scripts/validate_hestia_matrix.py"
    "modules/features/ci/_scripts/verify_binary_substituters.sh"
  ];
  initializeGit = false;
  platformPredicate = _platform: true;
  nativeBuildInputs = [
    pkgs.gitMinimal
    pkgs.jq
    pkgs.python3
    pkgs.yq-go
  ];
  environment = { };
  requiredEnvironment = [ ];
}

{
  ciCheck,
  pkgs,
  repoRoot,
}:
{
  name = "ci-process-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ ../ci-process.bats ];
  sourceFiles = [
    (repoRoot + "/modules/features/checks/_interface/bats/test-helper.bash")
    ../../_scripts/hestia_matrix.py
    ../../_scripts/optimize_hestia_matrix.py
    ../../_scripts/run_hestia_build.py
    ../../_scripts/verify_binary_substituters.sh
  ];
  nativeBuildInputs = [
    pkgs.jq
    pkgs.python3
  ];
}

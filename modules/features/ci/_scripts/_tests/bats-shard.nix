{
  ciCheck,
  pkgs,
  repoRoot,
}:
{
  name = "gha-diag-update-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ ./update-gha-diag.bats ];
  sourceFiles = [
    (repoRoot + "/modules/features/checks/_interface/bats/test-helper.bash")
    ../extract-gha-diag-experimental-features.mjs
    ../generate-gha-diag-node-licenses.mjs
    ../update-gha-diag.sh
  ];
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.gitMinimal
    pkgs.gnugrep
    pkgs.gnutar
    pkgs.gzip
    pkgs.jq
    pkgs.nodejs_24
  ];
}

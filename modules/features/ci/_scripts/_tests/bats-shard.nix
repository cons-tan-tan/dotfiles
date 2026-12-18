{ ciCheck, pkgs }:
{
  name = "gha-diag-update-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ "modules/features/ci/_scripts/_tests/update-gha-diag.bats" ];
  sourceFiles = [
    "modules/features/checks/_interface/bats/test-helper.bash"
    "modules/features/ci/_scripts/extract-gha-diag-experimental-features.mjs"
    "modules/features/ci/_scripts/generate-gha-diag-node-licenses.mjs"
    "modules/features/ci/_scripts/update-gha-diag.nix"
    "modules/features/ci/_scripts/update-gha-diag.sh"
  ];
  initializeGit = false;
  platformPredicate = _platform: true;
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.gnugrep
    pkgs.gnutar
    pkgs.gzip
    pkgs.jq
    pkgs.nodejs_24
    pkgs.openssl
  ];
  environment = { };
  requiredEnvironment = [ ];
}

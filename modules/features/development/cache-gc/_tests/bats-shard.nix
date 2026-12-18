{ ciCheck, pkgs }:
{
  name = "dev-cache-gc-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ "modules/features/development/cache-gc/_tests/dev-cache-gc.bats" ];
  sourceFiles = [ "modules/features/development/cache-gc/_scripts/dev-cache-gc.py" ];
  initializeGit = false;
  platformPredicate = platform: platform.isLinux;
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.procps
    pkgs.python3
    pkgs.util-linux
    pkgs.uv
  ];
  environment = { };
  requiredEnvironment = [ ];
}

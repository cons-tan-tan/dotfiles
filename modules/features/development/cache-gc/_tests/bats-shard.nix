{ ciCheck, pkgs }:
{
  name = "dev-cache-gc-tests";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ ./dev-cache-gc.bats ];
  sourceFiles = [ ../_scripts/dev-cache-gc.py ];
  enabled = pkgs.stdenv.hostPlatform.isLinux;
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.procps
    pkgs.python3
    pkgs.util-linux
    pkgs.uv
  ];
}

{ ciCheck, ... }:
{
  name = "dev-cache-gc-tests";
  fixture = "devCacheGc";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  testFiles = [ "modules/features/development/cache-gc/_tests/dev-cache-gc.bats" ];
  sourceFiles = [ "modules/features/development/cache-gc/_scripts/dev-cache-gc.py" ];
  initializeGit = false;
  platformPredicate = platform: platform.isLinux;
}

{
  ciCheck,
  mkProject,
  pkgs,
}:
mkProject {
  name = "oo7-dpapi-bridge";
  root = ../_packages/oo7-dpapi-bridge;
  package = pkgs.dotfilesPackages.oo7-dpapi-bridge;
  subject = "oo7DpapiBridge";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  platformPredicate = platform: platform.isLinux;
}

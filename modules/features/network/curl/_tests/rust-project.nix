{ ciCheck, pkgs }:
let
  package = pkgs.callPackage ../_packages/safe-fetch { };
  checkPackage = pkgs.linkFarm "safe-fetch-rust" {
    inherit (package) core;
    inherit (pkgs.dotfilesPackages) curl-fetch;
  };
in
{
  name = "safe-fetch";
  manifest = "modules/features/network/curl/_packages/safe-fetch/Cargo.toml";
  ciTargets = ciCheck.targets.both "rust-and-bats";
  platformPredicate = _platform: true;
  advisoryOnly = false;
  lock = {
    owner = "safe-fetch";
    path = "modules/features/network/curl/_packages/safe-fetch/Cargo.lock";
    ignoredAdvisories = [ ];
  };
  buildVariants = [
    {
      checkName = "safe-fetch-rust";
      package = checkPackage;
    }
  ];
  clippyVariants = [
    {
      checkName = "safe-fetch";
      package = package.core;
      clippyFlags = [
        "--all-targets"
        "--all-features"
      ];
    }
  ];
}

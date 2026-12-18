{ ciCheck, pkgs }:
let
  package = pkgs.dotfilesPackages.wsl-dpapi;
  nativeTests = package.tests;
in
{
  name = "wsl-dpapi";
  manifest = "modules/features/security/dpapi/_packages/wsl-dpapi/Cargo.toml";
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  platformPredicate = platform: platform.isLinux;
  advisoryOnly = false;
  lock = {
    owner = "wsl-dpapi";
    path = "modules/features/security/dpapi/_packages/wsl-dpapi/Cargo.lock";
    ignoredAdvisories = [ ];
  };
  buildVariants = [
    {
      checkName = "wsl-dpapi-windows-rust";
      inherit package;
    }
    {
      checkName = "wsl-dpapi-native-tests-rust";
      package = nativeTests;
    }
  ];
  clippyVariants = [
    {
      checkName = "wsl-dpapi-native-tests";
      package = nativeTests;
      clippyFlags = [ "--all-targets" ];
    }
  ];
}

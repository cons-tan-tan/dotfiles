{
  ciCheck,
  mkProject,
  pkgs,
}:
let
  windows = pkgs.dotfilesPackages.wsl-dpapi;
in
mkProject {
  name = "wsl-dpapi";
  root = ../_packages/wsl-dpapi;
  ciTargets = ciCheck.targets.linux "rust-and-bats";
  enabled = pkgs.stdenv.hostPlatform.isLinux;
  checkPrefix = "wsl-dpapi-native-tests";
  package = windows.tests;
  clippyFlags = [ "--all-targets" ];
  extraBuilds = [
    {
      checkName = "wsl-dpapi-windows-rust";
      package = windows;
    }
  ];
}

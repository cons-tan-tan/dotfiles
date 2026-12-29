{
  hostPlatform,
  lib,
  pkgs,
}:
lib.optionalAttrs hostPlatform.isLinux {
  wsl-open = pkgs.callPackage ../wsl-open/_packages/wsl-open { };
}
// lib.optionalAttrs hostPlatform.isDarwin {
  sleepctl = pkgs.callPackage ../darwin/sleepctl/_packages/sleepctl { };
}

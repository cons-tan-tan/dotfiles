{
  hostPlatform,
  lib,
  pkgs,
}:
lib.optionalAttrs hostPlatform.isLinux {
  oo7-dpapi-bridge = pkgs.callPackage ../oo7/_packages/oo7-dpapi-bridge { };
  wsl-dpapi = pkgs.callPackage ../dpapi/_packages/wsl-dpapi { };
  wsl-set-ssh-auth-sock = pkgs.callPackage ../gpg/_packages/wsl-set-ssh-auth-sock { };
}

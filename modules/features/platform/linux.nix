{ config, ... }:
{
  flake.modules.homeManager.platform-linux = {
    key = __curPos.file + "#homeManager.platform-linux";
    imports = [
      config.flake.modules.homeManager.platform-context
      config.flake.modules.homeManager.nix-lifecycle
    ];
  };
}

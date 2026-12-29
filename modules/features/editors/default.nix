{ config, ... }:
{
  flake.modules.homeManager.editors-default = {
    key = __curPos.file + "#homeManager.editors-default";
    imports = [
      config.flake.modules.homeManager.editors-neovim
      config.flake.modules.homeManager.editors-zed
    ];
  };
}

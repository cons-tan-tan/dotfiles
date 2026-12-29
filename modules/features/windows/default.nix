{ config, ... }:
{
  flake.modules.homeManager.windows-default = {
    key = __curPos.file + "#homeManager.windows-default";
    imports = [
      config.flake.modules.homeManager.windows-base
      config.flake.modules.homeManager.windows-powershell
      config.flake.modules.homeManager.cli-tools-winget
    ];
  };
}

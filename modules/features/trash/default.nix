{ config, ... }:
{
  flake.modules.homeManager.trash-systemd = {
    key = __curPos.file + "#homeManager.trash-systemd";
    imports = [
      config.flake.modules.homeManager.trash
    ];
  };

  flake.modules.homeManager.trash-darwin = {
    key = __curPos.file + "#homeManager.trash-darwin";
    imports = [
      config.flake.modules.homeManager.trash
    ];
  };
}

{ config, ... }:
{
  flake.modules.homeManager.terminal-default = {
    key = __curPos.file + "#homeManager.terminal-default";
    imports = [
      config.flake.modules.homeManager.terminal-fastfetch
      config.flake.modules.homeManager.terminal-yazi
    ];
  };
}

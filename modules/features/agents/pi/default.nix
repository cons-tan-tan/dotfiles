{ config, ... }:
{
  flake.modules.homeManager.agent-pi = {
    key = __curPos.file + "#homeManager.agent-pi";
    imports = [
      config.flake.modules.homeManager.agents-base
      config.flake.modules.homeManager.agent-herdr
    ];
  };
}

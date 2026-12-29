{
  flake.modules.homeManager.agent-ccusage =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.agent-ccusage";

      home.packages = [ pkgs.ccusage ];
    };
}

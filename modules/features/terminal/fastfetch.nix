{
  flake.modules.homeManager.terminal-fastfetch =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.terminal-fastfetch";

      home.packages = [ pkgs.fastfetch ];
    };
}

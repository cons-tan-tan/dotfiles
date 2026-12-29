{
  flake.modules.homeManager.terminal-yazi =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.terminal-yazi";

      home.packages = [ pkgs.yazi ];
    };
}

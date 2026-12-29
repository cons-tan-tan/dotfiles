{
  flake.modules.homeManager.development-watchexec =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-watchexec";

      home.packages = [ pkgs.watchexec ];
    };
}

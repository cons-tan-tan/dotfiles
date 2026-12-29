{
  flake.modules.homeManager.development-go =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-go";

      home.packages = [ pkgs.go ];
    };
}

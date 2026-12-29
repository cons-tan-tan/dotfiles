{
  flake.modules.homeManager.development-rust =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-rust";

      home.packages = [ pkgs.rustup ];
    };
}

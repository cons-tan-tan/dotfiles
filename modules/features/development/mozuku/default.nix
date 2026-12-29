{
  flake.modules.homeManager.development-mozuku =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-mozuku";

      home.packages = [ pkgs.mozuku-lsp ];
    };
}

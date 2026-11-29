{
  flake.modules.homeManager.development-mozuku =
    { pkgs, ... }:
    {
      key = "modules/features/development/mozuku/default.nix#homeManager.development-mozuku";

      home.packages = [ pkgs.mozuku-lsp ];
    };
}

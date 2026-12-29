{
  flake.modules.homeManager.editors-neovim =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.editors-neovim";

      home.packages = [ pkgs.neovim ];
    };
}

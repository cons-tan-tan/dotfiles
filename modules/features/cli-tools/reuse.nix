{
  flake.modules.homeManager.cli-tools = {
    key = __curPos.file + "#homeManager.cli-tools";
    dotfiles.cliTools = [
      {
        id = "reuse";
        nix = {
          route = "home-packages";
          nixpkgsAttr = "reuse";
        };
      }
    ];
  };
}

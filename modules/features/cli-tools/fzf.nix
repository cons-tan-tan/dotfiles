{
  flake.modules.homeManager.cli-tools = {
    key = __curPos.file + "#homeManager.cli-tools";
    dotfiles.cliTools = [
      {
        id = "fzf";
        nix = {
          route = "home-packages";
          nixpkgsAttr = "fzf";
        };
        winget = {
          packageId = "junegunn.fzf";
          description = "fzf";
        };
      }
    ];
  };
}

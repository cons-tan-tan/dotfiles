{
  flake.modules.homeManager.shell-zoxide = {
    key = __curPos.file + "#homeManager.shell-zoxide";
    imports = [
      { programs.zoxide.enable = true; }
    ];
    dotfiles.cliTools = [
      {
        id = "zoxide";
        nix.route = "programs";
        winget = {
          packageId = "ajeetdsouza.zoxide";
          description = "zoxide";
        };
      }
    ];
  };
}

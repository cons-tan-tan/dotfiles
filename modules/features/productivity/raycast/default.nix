{ ... }:
{
  flake.modules.homeManager.productivity-raycast = {
    key = __curPos.file + "#homeManager.productivity-raycast";
    imports = [
      ({ pkgs, ... }: {
        home.packages = [ pkgs.raycast ];
      })
    ];
    dotfiles.unfreePackages = [ "raycast" ];
  };
}

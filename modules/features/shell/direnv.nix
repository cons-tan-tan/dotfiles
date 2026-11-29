{ inputs, ... }:
{
  flake.modules.homeManager.shell-direnv = {
    key = "modules/features/shell/direnv.nix#homeManager.shell-direnv";
    imports = [ inputs.direnv-instant.homeModules.direnv-instant ];

    programs = {
      direnv = {
        enable = true;
        nix-direnv.enable = true;
        stdlib = builtins.readFile ./_scripts/direnvrc.sh;
      };
      direnv-instant.enable = true;
    };
  };
}

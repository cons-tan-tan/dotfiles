{ inputs, ... }:
{
  flake.modules.homeManager.agent-difit = {
    key = "modules/features/agents/difit/default.nix#homeManager.agent-difit";
    imports = [
      ({ pkgs, ... }: {
        home.packages = [ pkgs.dotfilesPackages.difit ];
      })
    ];
    dotfiles.agentSkillContributions = [
      {
        name = "difit";
        provenance = "external";
        definition = {
          root = "${inputs.difit-src}/skills/difit";
          customization.disableAutomaticInvocation = true;
        };
      }
      {
        name = "difit-review";
        provenance = "external";
        definition = {
          root = "${inputs.difit-src}/skills/difit-review";
          customization.disableAutomaticInvocation = true;
        };
      }
    ];
  };
}

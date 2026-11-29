{ inputs, ... }:
{
  flake.modules.homeManager.agent-bee = {
    key = "modules/features/agents/bee/default.nix#homeManager.agent-bee";
    imports = [
      ({ pkgs, ... }: {
        home.packages = [ pkgs.dotfilesPackages.bee ];
      })
    ];
    dotfiles.agentSkillContributions =
      map
        (name: {
          inherit name;
          provenance = "external";
          definition.root = "${inputs.bee-src}/skills/${name}";
        })
        [
          "using-bee"
          "backlog-notation"
        ];
  };
}

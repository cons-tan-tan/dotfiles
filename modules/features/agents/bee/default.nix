{ inputs, ... }:
{
  flake.modules.homeManager.agent-bee = {
    key = __curPos.file + "#homeManager.agent-bee";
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
